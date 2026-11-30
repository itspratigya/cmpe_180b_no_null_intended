"""Trips: search (row 31) and open new trips for booking (rows 42 and 43, admin).

Rows 42/43 use departure_on_date (row 12) and v_flight_details.flight_time (row 1) to work out the times.
"""
from datetime import date, timedelta

import streamlit as st

import constants
import db
import queries
import widgets

TITLE = "Trips"


def render():
    widgets.show_flash()
    _search()
    _create()


def _search():
    c1, c2, c3, c4 = st.columns(4)
    first_day = c1.date_input("From", value=date.today(), key="tr_d1")
    last_day = c2.date_input("To", value=date.today() + timedelta(days=7), key="tr_d2")
    status = c3.selectbox("Status", ["Any"] + constants.FLIGHT_STATUSES, key="tr_status")
    airport = c4.selectbox("Airport", ["Any"] + [a["airport_code"] for a in queries.airports()], key="tr_airport")

    sql = """
        SELECT t.trip_id, t.flight_number, r.departure_airport_code AS origin, r.arrival_airport_code AS destination,
               t.trip_date, t.planned_departure, t.status, t.base_fare
        FROM flight_trip_details t
        JOIN flights f ON f.flight_number = t.flight_number
        JOIN routes r ON r.route_id = f.route_id
        WHERE t.trip_date BETWEEN %(d1)s AND %(d2)s
    """
    params = {"d1": first_day, "d2": last_day}
    if status != "Any":                                  # add a condition only when a value was chosen
        sql += " AND t.status = %(status)s"
        params["status"] = status
    if airport != "Any":
        sql += " AND (r.departure_airport_code = %(ap)s OR r.arrival_airport_code = %(ap)s)"
        params["ap"] = airport
    sql += " ORDER BY t.planned_departure LIMIT 200"
    ok, rows = widgets.attempt(db.query, sql, params)
    if ok:
        st.caption("Showing at most 200 trips.")
        widgets.show_table(rows, "No trips match these filters.")


def _create():
    with st.expander("Open trips for booking (admin)"):
        st.caption("Creates trips from the daily schedule. Trips that already exist are skipped.")
        scope = st.radio("For", ["One flight", "All flights"], horizontal=True, key="tr_scope")
        flight = st.selectbox("Flight number", queries.flight_numbers(), key="tr_flight") if scope == "One flight" else None
        c1, c2, c3 = st.columns(3)
        first_day = c1.date_input("First date", value=date.today() + timedelta(days=30), key="tr_new_d1")
        last_day = c2.date_input("Last date", value=date.today() + timedelta(days=30), key="tr_new_d2")
        fare = c3.number_input("Base fare", min_value=1.0, value=199.0, step=1.0, key="tr_fare")
        if st.button("Create trips", key="tr_create"):
            if last_day < first_day:
                st.error("The last date is before the first date.")
                return
            sql = """
                INSERT INTO flight_trip_details (flight_number, aircraft_id, trip_date, planned_departure, planned_arrival, base_fare)
                SELECT f.flight_number, f.aircraft_id, d::date,
                       departure_on_date(f.flight_number, d::date),
                       departure_on_date(f.flight_number, d::date) + v.flight_time,
                       %(fare)s::numeric
                FROM flights f
                JOIN v_flight_details v ON v.flight_number = f.flight_number
                CROSS JOIN generate_series(%(d1)s::date, %(d2)s::date, interval '1 day') AS d
            """
            params = {"fare": fare, "d1": first_day, "d2": last_day}
            if flight:
                sql += " WHERE f.flight_number = %(flight)s"
                params["flight"] = flight
            sql += " ON CONFLICT (flight_number, trip_date) DO NOTHING RETURNING trip_id, flight_number, trip_date"
            ok, created = widgets.attempt(db.query, sql, params)
            if ok:
                widgets.flash("success", f"{len(created)} trip(s) created.")
                st.rerun()
