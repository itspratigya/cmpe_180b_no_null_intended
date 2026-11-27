"""Assign and remove crew on a trip.

Rows: 21 v_trip_staffing (what is missing), 17 trip_roster, 19 available_crew(trip, duty),
15 assign_crew(trip, crew, duty), 16 unassign_crew(trip, crew).
The database enforces the rules (no overlapping flights, right airline, right role...); we show its message.
"""
import streamlit as st

import constants
import db
import widgets

TITLE = "Assign / remove"


def render():
    widgets.show_flash()
    trip = widgets.pick_trip("ca")
    if trip is None:
        return
    trip_id = trip["trip_id"]
    widgets.show_trip_summary(trip)

    st.subheader("Crew needed")
    ok, staffing = widgets.attempt(db.query, "SELECT * FROM v_trip_staffing WHERE trip_id = %(t)s", {"t": trip_id})
    if ok and staffing:
        s = staffing[0]
        rows = [{"duty": "Captain", "needed": s["need_captain"], "assigned": s["have_captain"]},
                {"duty": "First Officer", "needed": s["need_first_officer"], "assigned": s["have_first_officer"]},
                {"duty": "Purser", "needed": s["need_purser"], "assigned": s["have_purser"]},
                {"duty": "Cabin Crew", "needed": s["need_cabin_crew"], "assigned": s["have_cabin_crew"]}]
        widgets.show_table(rows)
        if s["crew_complete"]:
            st.success("This trip has a complete crew.")

    st.subheader("Current crew")
    ok, roster = widgets.attempt(db.query, "SELECT * FROM trip_roster(%(t)s)", {"t": trip_id})
    if ok:
        widgets.show_table(roster, "No crew assigned yet.")

    st.subheader("Assign someone")
    duty = st.selectbox("Duty", constants.DUTIES, key="ca_duty")
    ok, available = widgets.attempt(db.query, "SELECT * FROM available_crew(%(t)s, %(d)s) LIMIT 100",
                                    {"t": trip_id, "d": duty})
    if ok and not available:
        st.info("Nobody is available for this duty at that time.")
    elif ok:
        by_id = {c["crew_id"]: c for c in available}
        crew_id = st.selectbox("Available crew member", list(by_id), key="ca_person",
                               format_func=lambda i: f"{by_id[i]['name']} (ID {i})")
        if st.button("Assign", key="ca_assign"):
            ok, _ = widgets.attempt(db.query, "SELECT * FROM assign_crew(%(t)s, %(c)s, %(d)s)",
                                    {"t": trip_id, "c": crew_id, "d": duty})
            if ok:
                widgets.flash("success", f"{by_id[crew_id]['name']} assigned as {duty}.")
                st.rerun()

    st.subheader("Remove someone")
    if roster:
        assigned = {r["crew_id"]: r for r in roster}
        remove_id = st.selectbox("Crew member", list(assigned), key="ca_remove",
                                 format_func=lambda i: f"{assigned[i]['name']} ({assigned[i]['duty']})")
        sure = st.checkbox("Yes, remove this person from the trip", key="ca_sure")
        if st.button("Remove from trip", key="ca_unassign", disabled=not sure):
            ok, _ = widgets.attempt(db.query, "SELECT * FROM unassign_crew(%(t)s, %(c)s)", {"t": trip_id, "c": remove_id})
            if ok:
                widgets.flash("success", f"{assigned[remove_id]['name']} removed from the trip.")
                st.rerun()
    else:
        st.info("Nobody to remove.")
