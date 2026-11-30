"""Manage a booking (one screen for what used to be rows 28 and 29).

Find a booking by its number, or through a passenger. Then, for the booking:
  tickets (35), payments (29), change a seat (27), cancel one ticket (37), cancel the whole booking (26).
For a passenger: details + edit (33), itinerary (28), and their bookings.
"""
import streamlit as st

import db
import member2_api
import queries
import widgets

TITLE = "Manage booking"


def render():
    widgets.show_flash()
    mode = st.radio("Find by", ["Booking number", "Passenger"], horizontal=True, key="mb_mode")
    if mode == "Booking number":
        booking_id = st.number_input("Booking number", min_value=0, step=1, value=0, key="mb_booking")
        if booking_id == 0:
            st.info("Enter a booking number.")
            return
        _booking_panel(int(booking_id))
    else:
        _by_passenger()


# ---- by passenger -----------------------------------------------------------------------------------
def _by_passenger():
    text = st.text_input("Search by name, e-mail, phone or passenger ID", key="mb_text")
    if not text.strip():
        st.info("Type part of a name, e-mail or phone, or a passenger ID.")
        return
    ok, found = widgets.attempt(queries.search_passengers, text)
    if not ok:
        return
    if not found:
        st.warning("No passenger found.")
        return
    by_id = {p["passenger_id"]: p for p in found}
    pid = st.selectbox("Passenger", list(by_id), key="mb_passenger",
                       format_func=lambda i: f"{by_id[i]['name']} ({by_id[i]['email']}) - ID {i}")
    person = by_id[pid]

    st.subheader("Passenger")
    widgets.show_table([person])
    _edit_form(person)

    st.subheader("Itinerary")
    ok, itinerary = widgets.attempt(db.query_df, "SELECT * FROM v_passenger_itinerary WHERE passenger_id = %(p)s", {"p": pid})
    if ok:
        widgets.show_table(itinerary, "This passenger has no tickets.")

    ok, bookings = widgets.attempt(db.query, "SELECT booking_id, booking_date, status FROM bookings "
                                             "WHERE passenger_id = %(p)s ORDER BY booking_id DESC", {"p": pid})
    if not ok or not bookings:
        return
    by_booking = {b["booking_id"]: b for b in bookings}
    booking_id = st.selectbox("Open a booking", list(by_booking), key="mb_pick_booking",
                              format_func=lambda i: f"Booking {i} ({by_booking[i]['status']})")
    _booking_panel(booking_id)


def _edit_form(person):
    with st.expander("Edit passenger details"):
        pid = person["passenger_id"]
        with st.form(f"mb_edit_{pid}"):
            name = st.text_input("Name", value=person["name"], key=f"mb_name_{pid}")
            email = st.text_input("E-mail", value=person["email"], key=f"mb_email_{pid}")
            phone = st.text_input("Phone", value=person["phone"] or "", key=f"mb_phone_{pid}")
            saved = st.form_submit_button("Save changes")
        if saved:
            if not name.strip() or not email.strip():
                st.error("Name and e-mail are required.")
                return
            ok, _ = widgets.attempt(member2_api.update_passenger, pid, name.strip(), email.strip(), phone.strip())
            if ok:
                widgets.flash("success", "Passenger details saved.")
                st.rerun()


# ---- one booking ---------------------------------------------------------------------------------------
def _booking_panel(booking_id):
    st.subheader(f"Booking {booking_id}")
    ok, info = widgets.attempt(db.query, """
        SELECT b.booking_id, b.status AS booking_status, b.booking_date,
               p.passenger_id, p.name, p.email, p.phone
        FROM bookings b JOIN passengers p ON p.passenger_id = b.passenger_id
        WHERE b.booking_id = %(b)s
    """, {"b": booking_id})
    if not ok:
        return
    if not info:
        st.warning("No booking with that number.")
        return
    widgets.show_table(info)

    ok, tickets = widgets.attempt(db.query, """
        SELECT tk.ticket_id, tk.status, t.trip_id, t.flight_number, t.trip_date, t.planned_departure,
               tk.seat_id, s.seat_number, s.class, tk.fare
        FROM tickets tk
        JOIN flight_trip_details t ON t.trip_id = tk.trip_id
        JOIN seats s ON s.seat_id = tk.seat_id
        WHERE tk.booking_id = %(b)s ORDER BY tk.ticket_id
    """, {"b": booking_id})
    if not ok:
        return
    st.write("Tickets")
    widgets.show_table(tickets)

    st.write("Payments")
    ok, payments = widgets.attempt(db.query_df, "SELECT * FROM payments WHERE booking_id = %(b)s", {"b": booking_id})
    if ok:
        widgets.show_table(payments, "No payments for this booking.")

    active = {t["ticket_id"]: t for t in tickets if t["status"] == "ACTIVE"}
    _change_seat(active)
    _cancel_ticket(booking_id, active)
    _cancel_booking(booking_id, info[0]["booking_status"])


def _change_seat(active):
    st.write("Change a seat")
    if not active:
        st.info("This booking has no active tickets.")
        return
    ticket_id = st.selectbox("Ticket", list(active), key="mb_ticket",
                             format_func=lambda i: f"Ticket {i}: {active[i]['flight_number']} seat {active[i]['seat_number']}")
    ticket = active[ticket_id]
    ok, seats = widgets.attempt(queries.trip_seats, ticket["flight_number"], ticket["trip_date"])
    if not ok:
        return
    free = {s["seat_id"]: s for s in seats if not s["taken"]}
    if not free:
        st.warning("No free seats on this trip.")
        return
    new_seat = st.selectbox("New seat", list(free), key="mb_newseat",
                            format_func=lambda i: f"{free[i]['seat_number']} ({free[i]['class']})")
    if st.button("Change seat", key="mb_change"):
        ok, _ = widgets.attempt(member2_api.change_seat, ticket_id, new_seat)
        if ok:
            widgets.flash("success", f"Ticket {ticket_id} moved to seat {free[new_seat]['seat_number']}.")
            st.rerun()


def _cancel_ticket(booking_id, active):
    st.write("Cancel one ticket")
    if not active:
        return
    ticket_id = st.selectbox("Ticket to cancel", list(active), key="mb_cancel_ticket",
                             format_func=lambda i: f"Ticket {i}: {active[i]['flight_number']} seat {active[i]['seat_number']}")
    st.caption("This cancels only that ticket. No refund is made for a single ticket yet (rule to be agreed).")
    sure = st.checkbox("Yes, cancel this ticket", key="mb_sure_ticket")
    if st.button("Cancel ticket", key="mb_do_cancel_ticket", disabled=not sure):
        ok, _ = widgets.attempt(member2_api.cancel_ticket, ticket_id, booking_id)
        if ok:
            widgets.flash("success", f"Ticket {ticket_id} cancelled.")
            st.rerun()


def _cancel_booking(booking_id, booking_status):
    st.write("Cancel the whole booking")
    if booking_status == "CANCELLED":
        st.info("This booking is already cancelled.")
        return
    sure = st.checkbox("Yes, cancel this whole booking (payments are refunded)", key="mb_sure")
    if st.button("Cancel booking", key="mb_cancel", disabled=not sure):
        ok, _ = widgets.attempt(member2_api.cancel_booking, booking_id)
        if ok:
            widgets.flash("success", f"Booking {booking_id} cancelled.")
            st.rerun()
