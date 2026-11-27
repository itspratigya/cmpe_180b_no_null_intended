"""Seat map of a trip. Row 10 seat_availability, row 8 seat_map (picture), row 9 seat_map_grid (text)."""
import streamlit as st

import db
import queries
import widgets

TITLE = "Seat map"


def render():
    flight, day = widgets.pick_flight_date("sm", "Trip date")

    ok, summary = widgets.attempt(db.query, "SELECT * FROM seat_availability(%(f)s, %(d)s::date)", {"f": flight, "d": day})
    if not ok:
        return
    if not summary:
        st.warning("There is no trip for that flight on that date. Try another date.")
        return
    st.subheader("Availability by class")
    widgets.show_table(summary)

    ok, seats = widgets.attempt(queries.trip_seats, flight, day)
    if not ok:
        return
    st.subheader("Seat map")
    widgets.show_seat_grid(seats)

    with st.expander("Text version (x = taken)"):
        ok, rows = widgets.attempt(db.query, "SELECT * FROM seat_map_grid(%(f)s, %(d)s::date)", {"f": flight, "d": day})
        if ok:
            widgets.show_table(rows)
