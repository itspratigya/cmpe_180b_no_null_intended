"""Row 11: network reports - v_busiest_routes and v_airport_connectivity."""
import db
import widgets
import streamlit as st

TITLE = "Network"


def render():
    st.subheader("Busiest routes")
    ok, rows = widgets.attempt(db.query, "SELECT * FROM v_busiest_routes ORDER BY daily_flights DESC")
    if ok:
        widgets.show_table(rows)
    st.subheader("Airport connectivity")
    ok, rows = widgets.attempt(db.query, "SELECT * FROM v_airport_connectivity ORDER BY daily_departures DESC")
    if ok:
        widgets.show_table(rows)
