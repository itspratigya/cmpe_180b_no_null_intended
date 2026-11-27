"""Entry point:  streamlit run app.py

Login gate -> sidebar navigation (one entry per page) -> the chosen page. Everyone who can log in sees every page.
To add a page: make a package like flights/ (TITLE, TABS, render) and add it to PAGES below.
"""
import streamlit as st

st.set_page_config(page_title="Airport Operations", layout="wide")

import analytics
import auth
import crew
import db
import flight_ops
import flights
import reservations
from views import home, login

PAGES = {                      # the order here is the order in the sidebar
    "Home": home,
    flights.TITLE: flights,
    reservations.TITLE: reservations,
    flight_ops.TITLE: flight_ops,
    crew.TITLE: crew,
    analytics.TITLE: analytics,
}


def main():
    if auth.current_user() is None:
        login.render()
        return

    problem = db.check_connection()
    st.session_state.setdefault("page", "Home")
    with st.sidebar:
        st.write(f"Signed in as **{auth.current_user()}**")
        st.radio("Go to", list(PAGES), key="page")
        if st.button("Log out", key="logout"):
            auth.logout()
            st.rerun()
    if problem:
        st.error(f"Cannot reach the database: {problem}")
        return
    PAGES[st.session_state["page"]].render()


main()
