"""New booking, step by step: passenger -> flight -> seat -> price and payment -> reserve.

Rows: 32 search passengers, 24 create passenger, 7 search_flights_on_date, 8 seat_map,
36 fare quote, 25 reserve_seat (the last three through member2_api.py).
"""
import streamlit as st

import db
import member2_api
import queries
import widgets
from constants import PAYMENT_METHODS

TITLE = "New booking"


def _passenger_step():
    text = st.text_input("1. Find the passenger (name, e-mail, phone or ID)", key="nb_search")
    if not text.strip():
        st.info("Type part of a name, e-mail or phone, or a passenger ID.")
        return None
    ok, found = widgets.attempt(queries.search_passengers, text)
    if not ok:
        return None
    if not found:
        st.warning("No passenger found. You can add a new one below.")
        return None
    by_id = {p["passenger_id"]: p for p in found}
    return st.selectbox("Passenger", list(by_id), key="nb_passenger",
                        format_func=lambda i: f"{by_id[i]['name']} ({by_id[i]['email']}) - ID {i}")


def _new_passenger_form():
    with st.expander("Passenger not found? Add a new passenger"):
        with st.form("nb_new_passenger"):
            name = st.text_input("Name")
            email = st.text_input("E-mail")
            phone = st.text_input("Phone (optional)")
            submitted = st.form_submit_button("Add passenger")
        if submitted:
            if not name.strip() or not email.strip():
                st.error("Name and e-mail are required.")
                return
            ok, new_id = widgets.attempt(member2_api.create_passenger, name.strip(), email.strip(), phone.strip())
            if ok:
                widgets.flash("success", f"Passenger added with ID {new_id}. Search for them in step 1.")
                st.rerun()


def render():
    widgets.show_flash()
    passenger_id = _passenger_step()
    _new_passenger_form()
    if passenger_id is None:
        return

    st.write("2. Choose the flight")
    origin, destination = widgets.pick_airports("nb")
    day = st.date_input("Travel date", key="nb_day")
    ok, flights = widgets.attempt(db.query, "SELECT * FROM search_flights_on_date(%(a)s, %(b)s, %(d)s::date)",
                                  {"a": origin, "b": destination, "d": day})
    if not ok:
        return
    if not flights:
        st.warning("No flights on that day between those airports.")
        return
    widgets.show_table(flights)
    by_number = {f["flight_number"]: f for f in flights}
    flight = st.selectbox("Flight", list(by_number), key="nb_flight",
                          format_func=lambda n: f"{n} - {by_number[n]['status']}, {by_number[n]['open_seats']} open seats")
    trip = by_number[flight]

    ok, seats = widgets.attempt(queries.trip_seats, flight, day)
    if not ok:
        return
    free = {s["seat_id"]: s for s in seats if not s["taken"]}
    if not free:
        st.warning("This flight is full.")
        return

    st.write("3. Choose the seat")
    widgets.show_seat_grid(seats)
    seat_id = st.selectbox("Seat", list(free), key="nb_seat",
                           format_func=lambda i: f"{free[i]['seat_number']} ({free[i]['class']})")

    st.write("4. Price and payment")
    ok, quote = widgets.attempt(member2_api.quote_fare, trip["trip_id"], seat_id)
    if not ok:
        return
    st.metric("Fare", f"{quote['fare']:.2f}")
    st.caption("The fare comes from the trip in the database. It cannot be typed in.")
    method = st.selectbox("Payment method", PAYMENT_METHODS, key="nb_method")

    if st.button("Book this seat", key="nb_book"):
        ok, booking_id = widgets.attempt(member2_api.reserve, passenger_id, trip["trip_id"], seat_id, method)
        if ok:
            widgets.flash("success", f"Booked seat {free[seat_id]['seat_number']} on {flight}. Booking number {booking_id}.")
            st.rerun()
