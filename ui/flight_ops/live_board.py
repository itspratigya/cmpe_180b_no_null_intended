"""Row 20: v_flight_status_board = trips around "now" with route, status and crew check."""
import streamlit as st

import constants
import db
import queries
import widgets

TITLE = "Live board"


def render():
    ok, board = widgets.attempt(db.query, "SELECT * FROM v_flight_status_board")
    if not ok:
        return
    c1, c2 = st.columns(2)
    statuses = c1.multiselect("Status (empty = all)", constants.FLIGHT_STATUSES, key="lb_status")
    airport = c2.selectbox("Airport (empty = all)", ["Any"] + [a["airport_code"] for a in queries.airports()], key="lb_airport")
    if statuses:
        board = [r for r in board if r["status"] in statuses]
    if airport != "Any":
        board = [r for r in board if airport in str(r["route"])]       # route looks like 'SJC -> JFK'
    a, b, c = st.columns(3)
    a.metric("Trips", len(board))
    b.metric("Crew incomplete", sum(1 for r in board if not r["crew_complete"]))
    c.metric("Delayed", sum(1 for r in board if r["status"] == "Delayed"))
    widgets.show_table(board, "No trips around now.")
