"""Rows 46 and 47: revenue by seat class and by airline for a date range."""
from datetime import date, timedelta

import streamlit as st

import db
import widgets

TITLE = "Revenue"


def render():
    c1, c2 = st.columns(2)
    first_day = c1.date_input("From", value=date.today() - timedelta(days=30), key="rv_d1")
    last_day = c2.date_input("To", value=date.today() + timedelta(days=30), key="rv_d2")
    params = {"d1": first_day, "d2": last_day}

    st.subheader("By seat class")
    ok, by_class = widgets.attempt(db.query_df, """
        SELECT s.class, COUNT(*) AS tickets, SUM(tk.fare) AS revenue, ROUND(AVG(tk.fare), 2) AS avg_fare
        FROM tickets tk
        JOIN seats s ON s.seat_id = tk.seat_id
        JOIN flight_trip_details t ON t.trip_id = tk.trip_id
        WHERE tk.status = 'ACTIVE' AND t.trip_date BETWEEN %(d1)s AND %(d2)s
        GROUP BY s.class ORDER BY revenue DESC
    """, params)
    if ok:
        widgets.show_table(by_class, "No tickets in this period.")
        if not by_class.empty:
            st.bar_chart(by_class.set_index("class")["revenue"].astype(float))

    st.subheader("By airline")
    ok, by_airline = widgets.attempt(db.query_df, """
        SELECT al.name AS airline, COUNT(*) AS trips, SUM(l.seats_sold) AS seats_sold,
               ROUND(AVG(l.load_factor_pct), 1) AS avg_load_factor_pct, SUM(l.ticket_revenue) AS revenue
        FROM v_trip_load l
        JOIN airlines al ON al.airline_id = l.airline_id
        WHERE l.trip_date BETWEEN %(d1)s AND %(d2)s
        GROUP BY al.name ORDER BY revenue DESC
    """, params)
    if ok:
        widgets.show_table(by_airline, "No trips in this period.")
        if not by_airline.empty:
            st.bar_chart(by_airline.set_index("airline")["revenue"].astype(float))
