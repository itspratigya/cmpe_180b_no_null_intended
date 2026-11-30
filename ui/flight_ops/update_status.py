"""Row 14: update_flight_status(trip_id, new_status, event_time).

The database decides which changes are legal (for example Boarding needs a complete crew and
Arrived is final). We show its answer. The trip comes from flight number + date (row 30).
"""
from datetime import datetime

import streamlit as st

import constants
import db
import widgets

TITLE = "Update status"
NEEDS_TIME = ("Departed", "Arrived")


def render():
    widgets.show_flash()
    trip = widgets.pick_trip("su")
    if trip is None:
        return
    widgets.show_trip_summary(trip)

    options = [s for s in constants.STATUS_TARGETS if s != trip["status"]]
    new_status = st.selectbox("New status", options, key="su_status")

    event_time = datetime.now().astimezone()
    if new_status in NEEDS_TIME:
        c1, c2 = st.columns(2)
        day = c1.date_input("Date it happened", value=event_time.date(), key="su_day")
        hour = c2.time_input("Time it happened", value=event_time.time().replace(microsecond=0), key="su_time")
        event_time = datetime.combine(day, hour).astimezone()    # local time -> timestamp with time zone

    confirmed = True
    if new_status == "Cancelled":
        confirmed = st.checkbox("Yes, cancel this trip", key="su_sure")

    if st.button("Update status", key="su_go", disabled=not confirmed):
        ok, row = widgets.attempt(
            db.query, "SELECT * FROM update_flight_status(%(t)s, %(s)s, %(when)s::timestamptz)",
            {"t": trip["trip_id"], "s": new_status, "when": event_time},
        )
        if ok:
            widgets.flash("success", f"{trip['flight_number']} is now {row[0]['status']}.")
            st.rerun()
