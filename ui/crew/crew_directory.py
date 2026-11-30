"""Rows 39 and 41: find crew (with filters) and change a person's status (Active / On Leave / Retired)."""
from datetime import datetime, timedelta

import streamlit as st

import constants
import db
import queries
import widgets

TITLE = "Crew directory"


def render():
    widgets.show_flash()
    text = st.text_input("Search by name or crew ID (empty = everyone)", key="cd_search")
    c1, c2, c3 = st.columns(3)
    airlines = {a["airline_id"]: a["name"] for a in queries.airlines()}
    airline = c1.selectbox("Airline", [None] + list(airlines), format_func=lambda i: "Any" if i is None else airlines[i], key="cd_airline")
    role = c2.selectbox("Role", ["Any"] + constants.CREW_ROLES, key="cd_role")
    status = c3.selectbox("Status", ["Any"] + constants.CREW_STATUSES, key="cd_status")

    ok, found = widgets.attempt(queries.search_crew, text, airline,
                                None if role == "Any" else role, None if status == "Any" else status)
    if not ok:
        return
    widgets.show_table(found, "No crew match these filters.")
    if not found:
        return

    by_id = {c["crew_id"]: c for c in found}
    crew_id = st.selectbox("Crew member", list(by_id), key="cd_person",
                           format_func=lambda i: f"{by_id[i]['name']} - {by_id[i]['role']} ({by_id[i]['status']})")
    person = by_id[crew_id]

    # show the person's future trips first (row 18 from now on): useful before putting someone on leave
    now = datetime.now().astimezone()
    ok, future = widgets.attempt(db.query, "SELECT * FROM crew_schedule(%(c)s, %(a)s::timestamptz, %(b)s::timestamptz)",
                                 {"c": crew_id, "a": now, "b": now + timedelta(days=365)})
    if ok and future:
        st.warning(f"{person['name']} is on {len(future)} future trip(s). Changing the status does not remove them.")
        widgets.show_table(future)
    new_status = st.selectbox("New status", constants.CREW_STATUSES, key="cd_new_status")
    if st.button("Change status", key="cd_change"):
        ok, row = widgets.attempt(db.query, "UPDATE crew SET status = %(s)s WHERE crew_id = %(c)s "
                                            "RETURNING crew_id, name, status", {"s": new_status, "c": crew_id})
        if ok:
            widgets.flash("success", f"{row[0]['name']} is now {row[0]['status']}.")
            st.rerun()
