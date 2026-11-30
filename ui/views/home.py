import streamlit as st

import auth
import db
import widgets

SHORTCUTS = [("Flights and Seats", "Find flights, flight details, schedule board, seat map"),
             ("Reservations", "Book a seat, manage or cancel a booking"),
             ("Flight Operations", "Live board, change status, trips, manifest"),
             ("Crew", "Staffing worklist, assign crew, rosters, directory"),
             ("Analytics", "Monthly summary, network, revenue, performance")]


def render():
    st.title("Home")
    st.write(f"Welcome, **{auth.current_user()}**.")

    # row 20: v_flight_status_board = trips around "now" with route, status and crew check
    ok, board = widgets.attempt(db.query, "SELECT * FROM v_flight_status_board")
    if ok:
        a, b, c, d = st.columns(4)
        a.metric("Trips around now", len(board))
        b.metric("Delayed", sum(1 for r in board if r["status"] == "Delayed"))
        c.metric("Cancelled", sum(1 for r in board if r["status"] == "Cancelled"))
        d.metric("Crew incomplete", sum(1 for r in board if not r["crew_complete"]))

    st.subheader("Go to")
    for column, (page, text) in zip(st.columns(len(SHORTCUTS)), SHORTCUTS):
        column.button(page, key=f"home_{page}", on_click=widgets.open_tab, args=(page,))
        column.caption(text)

    st.subheader("Departure board")
    if ok:
        widgets.show_table(board, "No trips around now.")

