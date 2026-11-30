"""Row 45: on-time performance by airline. 'On time' = departed within N minutes of the plan."""
from datetime import date, timedelta

import streamlit as st

import db
import widgets

TITLE = "Performance"


def render():
    c1, c2, c3 = st.columns(3)
    first_day = c1.date_input("From", value=date.today() - timedelta(days=30), key="pf_d1")
    last_day = c2.date_input("To", value=date.today(), key="pf_d2")
    grace = c3.number_input("On time = within (minutes)", min_value=0, max_value=120, value=15, step=5, key="pf_grace")
    ok, frame = widgets.attempt(db.query_df, """
        SELECT al.name AS airline, COUNT(*) AS departed_trips,
               ROUND(AVG(EXTRACT(EPOCH FROM (t.actual_departure_time - t.planned_departure)) / 60)::numeric, 1) AS avg_delay_min,
               ROUND(100.0 * COUNT(*) FILTER (WHERE t.actual_departure_time <= t.planned_departure + make_interval(mins => %(g)s))
                     / COUNT(*), 1) AS on_time_pct
        FROM flight_trip_details t
        JOIN flights f ON f.flight_number = t.flight_number
        JOIN airlines al ON al.airline_id = f.airline_id
        WHERE t.actual_departure_time IS NOT NULL AND t.trip_date BETWEEN %(d1)s AND %(d2)s
        GROUP BY al.name ORDER BY on_time_pct DESC
    """, {"d1": first_day, "d2": last_day, "g": int(grace)})
    if ok:
        widgets.show_table(frame, "No departed trips in this period.")
        if not frame.empty:
            st.bar_chart(frame.set_index("airline")["on_time_pct"].astype(float))
