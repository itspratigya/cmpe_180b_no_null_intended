"""One flight in detail.
Row 1 v_flight_details, row 3 route_points, row 6 aircraft_seat_config, row 4 flight_timeline (needs a date)."""
import streamlit as st

import db
import queries
import widgets

TITLE = "Flight detail"


def render():
    flight = st.selectbox("Flight number", queries.flight_numbers(), key="fd_flight")
    if not flight:
        return
    ok, rows = widgets.attempt(db.query, "SELECT * FROM v_flight_details WHERE flight_number = %(f)s", {"f": flight})
    if not ok:
        return
    if not rows:
        st.warning("No flight with that number.")
        return
    detail = rows[0]
    widgets.show_table(rows)

    # route_id and aircraft_id come from the view (or from the flights table if the view hides them)
    ids = detail
    if "route_id" not in detail or "aircraft_id" not in detail:
        ok, found = widgets.attempt(db.query, "SELECT route_id, aircraft_id FROM flights WHERE flight_number = %(f)s",
                                    {"f": flight})
        if not ok:
            return
        ids = found[0]

    st.subheader("Route and stops")
    widgets.show_route_points(ids["route_id"])

    st.subheader("Cabin layout")
    ok, cabin = widgets.attempt(db.query, "SELECT * FROM aircraft_seat_config(%(a)s)", {"a": ids["aircraft_id"]})
    if ok:
        widgets.show_table(cabin, "No seat configuration.")

    st.subheader("Times at every stop")
    day = st.date_input("Date", key="fd_day")
    ok, timeline = widgets.attempt(db.query, "SELECT * FROM flight_timeline(%(f)s, %(d)s::date)", {"f": flight, "d": day})
    if ok:
        widgets.show_table(timeline)
