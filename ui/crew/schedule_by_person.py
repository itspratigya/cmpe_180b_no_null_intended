"""Row 18: crew_schedule(crew_id, from, to) - one person's trips. Person found with the directory search (row 39)."""
from datetime import date, datetime, time, timedelta

import streamlit as st

import db
import queries
import widgets

TITLE = "Schedule by person"


def render():
    text = st.text_input("Search crew by name or ID", key="sp_search")
    if not text.strip():
        st.info("Type part of a name, or a crew ID.")
        return
    ok, found = widgets.attempt(queries.search_crew, text)
    if not ok:
        return
    if not found:
        st.warning("No crew member found.")
        return
    by_id = {c["crew_id"]: c for c in found}
    crew_id = st.selectbox("Crew member", list(by_id), key="sp_person",
                           format_func=lambda i: f"{by_id[i]['name']} - {by_id[i]['role']} (ID {i}, {by_id[i]['status']})")
    widgets.show_table([by_id[crew_id]])

    c1, c2 = st.columns(2)
    first_day = c1.date_input("From", value=date.today(), key="sp_d1")
    last_day = c2.date_input("To", value=date.today() + timedelta(days=14), key="sp_d2")
    # crew_schedule takes timestamps and "to" is exclusive: send the start of the day AFTER the last day
    start = datetime.combine(first_day, time.min).astimezone()
    end = datetime.combine(last_day + timedelta(days=1), time.min).astimezone()
    ok, schedule = widgets.attempt(db.query_df,
                                   "SELECT * FROM crew_schedule(%(c)s, %(d1)s::timestamptz, %(d2)s::timestamptz)",
                                   {"c": crew_id, "d1": start, "d2": end})
    if ok:
        widgets.show_table(schedule, "Nothing scheduled in this period.")
