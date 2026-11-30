"""Row 5: departures_board(airport, date). The SCHEDULE for any date (the live board is on Flight Operations)."""
import streamlit as st

import db
import queries
import widgets

TITLE = "Schedule board"


def render():
    labels = queries.airport_labels()
    c1, c2 = st.columns(2)
    airport = c1.selectbox("Airport", list(labels), format_func=labels.get, key="sb_airport")
    day = c2.date_input("Date", key="sb_day")
    ok, rows = widgets.attempt(db.query, "SELECT * FROM departures_board(%(a)s, %(d)s::date)", {"a": airport, "d": day})
    if ok:
        widgets.show_table(rows, "No departures from this airport.")
