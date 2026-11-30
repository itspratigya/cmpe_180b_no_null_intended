"""Row 40 (built on row 21, v_trip_staffing): trips in the next N days that still need crew."""
from datetime import date

import streamlit as st

import db
import widgets

TITLE = "Staffing worklist"


def render():
    days = st.number_input("Look ahead (days)", min_value=1, max_value=60, value=7, step=1, key="sw_days")
    ok, rows = widgets.attempt(db.query, """
        SELECT s.trip_id, s.flight_number, t.trip_date, s.planned_departure, s.status,
               GREATEST(s.need_captain - s.have_captain, 0)             AS missing_captain,
               GREATEST(s.need_first_officer - s.have_first_officer, 0) AS missing_first_officer,
               GREATEST(s.need_purser - s.have_purser, 0)               AS missing_purser,
               GREATEST(s.need_cabin_crew - s.have_cabin_crew, 0)       AS missing_cabin_crew
        FROM v_trip_staffing s
        JOIN flight_trip_details t ON t.trip_id = s.trip_id
        WHERE NOT s.crew_complete
          AND s.status NOT IN ('Cancelled', 'Arrived')
          AND s.planned_departure BETWEEN now() AND now() + make_interval(days => %(days)s)
        ORDER BY s.planned_departure
        LIMIT 200
    """, {"days": int(days)})
    if not ok:
        return
    st.metric("Trips that need crew", len(rows))
    widgets.show_table(rows, "Every trip in this period has a complete crew.")
    if not rows:
        return

    by_id = {r["trip_id"]: r for r in rows}
    trip_id = st.selectbox("Open a trip", list(by_id), key="sw_trip",
                           format_func=lambda i: f"{by_id[i]['flight_number']}  {by_id[i]['planned_departure']}")
    trip = by_id[trip_id]
    day = trip["trip_date"]
    if isinstance(day, str):
        day = date.fromisoformat(day)
    st.button("Assign crew to this trip", key="sw_open", on_click=widgets.open_tab,
              args=("Crew", "Assign / remove"),
              kwargs={"ca_flight": trip["flight_number"], "ca_date": day})
