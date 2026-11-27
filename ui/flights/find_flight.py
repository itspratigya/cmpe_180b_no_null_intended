"""Find a flight between two airports.
No date  -> row 2  search_flights(from, to)                       (the schedule)
Date     -> row 7  search_flights_on_date(from, to, date[, class]) (with seats left), then row 10 seat_availability
"""
import streamlit as st

import db
import widgets
from constants import SEAT_CLASSES

TITLE = "Find a flight"


def render():
    origin, destination = widgets.pick_airports("ff")
    with_date = st.checkbox("Pick a travel date (shows trips and seats left)", value=True, key="ff_with_date")
    if not with_date:
        _schedule(origin, destination)
    else:
        _on_date(origin, destination)


def _schedule(origin, destination):
    ok, flights = widgets.attempt(db.query, "SELECT * FROM search_flights(%(a)s, %(b)s)", {"a": origin, "b": destination})
    if not ok:
        return
    widgets.show_table(flights, "No flights between those airports.")
    if flights:
        by_number = {f["flight_number"]: f for f in flights}
        chosen = st.selectbox("Show the route of", list(by_number), key="ff_route_of")
        widgets.show_route_points(by_number[chosen]["route_id"])


def _on_date(origin, destination):
    c1, c2 = st.columns(2)
    day = c1.date_input("Travel date", key="ff_day")
    seat_class = c2.selectbox("Class", ["Any"] + SEAT_CLASSES, key="ff_class")

    # the class argument is optional: leave it out to count every class
    if seat_class == "Any":
        sql = "SELECT * FROM search_flights_on_date(%(a)s, %(b)s, %(d)s::date)"
        params = {"a": origin, "b": destination, "d": day}
    else:
        sql = "SELECT * FROM search_flights_on_date(%(a)s, %(b)s, %(d)s::date, %(c)s)"
        params = {"a": origin, "b": destination, "d": day, "c": seat_class}
    ok, flights = widgets.attempt(db.query, sql, params)
    if not ok:
        return
    widgets.show_table(flights, "No flights on that day between those airports.")
    if not flights:
        return

    st.subheader("Seats by class")
    by_number = {f["flight_number"]: f for f in flights}
    flight = st.selectbox("Choose a flight", list(by_number), key="ff_flight",
                          format_func=lambda n: f"{n}  ({by_number[n]['open_seats']} open seats)")
    ok, classes = widgets.attempt(db.query, "SELECT * FROM seat_availability(%(f)s, %(d)s::date)", {"f": flight, "d": day})
    if ok:
        widgets.show_table(classes)
