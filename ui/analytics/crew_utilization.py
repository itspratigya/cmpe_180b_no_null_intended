"""Row 49: crew utilization - trips and flight hours per active crew member in a period."""
from datetime import date, timedelta

import streamlit as st

import db
import widgets

TITLE = "Crew utilization"


def render():
    c1, c2, c3 = st.columns(3)
    first_day = c1.date_input("From", value=date.today() - timedelta(days=30), key="cu_d1")
    last_day = c2.date_input("To", value=date.today() + timedelta(days=30), key="cu_d2")
    order = c3.selectbox("Show", ["Busiest first", "Least busy first"], key="cu_order")
    direction = "DESC" if order == "Busiest first" else "ASC"
    ok, frame = widgets.attempt(db.query_df, f"""
        SELECT c.crew_id, c.name, c.role, COUNT(t.trip_id) AS trips,
               ROUND(COALESCE(SUM(EXTRACT(EPOCH FROM (t.planned_arrival - t.planned_departure)) / 3600), 0)::numeric, 1) AS flight_hours
        FROM crew c
        LEFT JOIN flight_crew fc ON fc.crew_id = c.crew_id
        LEFT JOIN flight_trip_details t ON t.trip_id = fc.trip_id
             AND t.trip_date BETWEEN %(d1)s AND %(d2)s AND t.status <> 'Cancelled'
        WHERE c.status = 'Active'
        GROUP BY c.crew_id, c.name, c.role
        ORDER BY flight_hours {direction}, c.name
        LIMIT 50
    """, {"d1": first_day, "d2": last_day})
    if ok:
        widgets.show_table(frame, "No active crew.")
