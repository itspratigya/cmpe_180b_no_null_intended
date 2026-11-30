"""Small screen pieces used by many tabs."""
from datetime import date

import pandas as pd
import streamlit as st

import db
import queries


# ---- pages and tabs ----------------------------------------------------------------------------
def render_page(title, tabs):
    """Draws a page: title, a row of section buttons, and the chosen section.

    tabs is a list of modules that each have TITLE and render(). Only the chosen one runs,
    so a page with many sections stays fast.
    """
    st.title(title)
    names = [tab.TITLE for tab in tabs]
    choice = st.radio("Section", names, horizontal=True, key=f"tab_{title}", label_visibility="collapsed")
    st.divider()
    try:
        tabs[names.index(choice)].render()
    except db.DatabaseError as error:
        st.error(error.message)


def open_tab(page, tab=None, **state):
    """Button callback: jump to another page (and tab) and pre-fill some widgets (keys given as keyword arguments)."""
    st.session_state["page"] = page
    if tab:
        st.session_state[f"tab_{page}"] = tab
    st.session_state.update(state)


# ---- tables and messages -------------------------------------------------------------------------
def show_table(data, empty_message="No rows found."):
    """Show a list of dicts or a DataFrame as a table, or a friendly message if it is empty."""
    frame = data if isinstance(data, pd.DataFrame) else pd.DataFrame(data)
    if frame.empty:
        st.info(empty_message)
    else:
        st.dataframe(frame, hide_index=True)


def attempt(function, *args, **kwargs):
    """Run a database action. On a database error show it and return (False, None)."""
    try:
        return True, function(*args, **kwargs)
    except db.DatabaseError as error:
        st.error(error.message)
        return False, None


def flash(kind, message):
    """Remember a message for the next screen refresh (kind: success / info / warning / error)."""
    st.session_state["flash"] = (kind, message)


def show_flash():
    item = st.session_state.pop("flash", None)
    if item:
        getattr(st, item[0])(item[1])


# ---- pickers -----------------------------------------------------------------------------------------
def pick_airports(key):
    """Two airport dropdowns side by side. Returns (from_code, to_code)."""
    labels = queries.airport_labels()
    codes = list(labels)
    left, right = st.columns(2)
    origin = left.selectbox("From airport", codes, format_func=labels.get, key=f"{key}_from")
    destination = right.selectbox("To airport", codes, index=min(1, len(codes) - 1),
                                  format_func=labels.get, key=f"{key}_to")
    return origin, destination


def pick_flight_date(key, label="Date"):
    """A flight dropdown + a date picker (for lookups that take flight_number and date)."""
    left, right = st.columns(2)
    flight = left.selectbox("Flight number", queries.flight_numbers(), key=f"{key}_flight")
    day = right.date_input(label, value=date.today(), key=f"{key}_date")
    return flight, day


def pick_trip(key):
    """Flight number + date -> the trip (row 30). Returns the trip as a dict, or None if there is none."""
    flight, day = pick_flight_date(key, "Trip date")
    trip = queries.find_trip(flight, day) if flight else None
    if trip is None:
        st.warning("There is no trip for that flight on that date. Try another date.")
    return trip


def show_trip_summary(trip):
    a, b, c, d = st.columns(4)
    a.metric("Flight", trip["flight_number"])
    b.metric("Route", f"{trip['origin']} to {trip['destination']}")
    c.metric("Status", trip["status"])
    d.metric("Base fare", f"{trip['base_fare']:.2f}")
    st.caption(f"{trip['airline']} - {trip['aircraft']} ({trip['total_seats']} seats) - "
               f"departs {trip['planned_departure']}")


# ---- shared displays ----------------------------------------------------------------------------------
FREE, TAKEN = "🟩", "🟥"


def show_seat_grid(seats):
    """Picture of the cabin from queries.trip_seats(): green = free, red = taken."""
    st.caption(f"{FREE} free    {TAKEN} taken")
    grid, row_class = {}, {}
    for seat in seats:
        grid.setdefault(seat["seat_row"], {})[seat["seat_letter"]] = TAKEN if seat["taken"] else FREE
        row_class[seat["seat_row"]] = seat["class"]
    letters = sorted({letter for cells in grid.values() for letter in cells})
    rows = [{"Row": row, "Class": row_class[row], **{l: grid[row].get(l, "") for l in letters}} for row in sorted(grid)]
    show_table(pd.DataFrame(rows))


def show_route_points(route_id):
    """Row 3: the airports of a route, in order."""
    ok, rows = attempt(db.query, "SELECT * FROM route_points(%(r)s)", {"r": route_id})
    if ok:
        show_table(rows, "No route information.")
