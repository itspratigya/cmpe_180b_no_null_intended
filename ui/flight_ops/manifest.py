"""Row 38: passenger manifest of a trip. The same list (with e-mail and phone) is the list of
affected passengers before a trip is cancelled or delayed."""
import streamlit as st

import db
import widgets

TITLE = "Manifest"


def render():
    trip = widgets.pick_trip("mf")
    if trip is None:
        return
    widgets.show_trip_summary(trip)
    ok, frame = widgets.attempt(db.query_df, """
        SELECT s.seat_number, s.class, p.passenger_id, p.name, p.email, p.phone, tk.ticket_id, tk.booking_id
        FROM tickets tk
        JOIN passengers p ON p.passenger_id = tk.passenger_id
        JOIN seats s ON s.seat_id = tk.seat_id
        WHERE tk.trip_id = %(t)s AND tk.status = 'ACTIVE'
        ORDER BY substring(s.seat_number FROM '^[0-9]+')::int, s.seat_number
    """, {"t": trip["trip_id"]})
    if not ok:
        return
    st.metric("Passengers", len(frame))
    widgets.show_table(frame, "Nobody is booked on this trip.")
    if not frame.empty:
        st.download_button("Download CSV", frame.to_csv(index=False), f"manifest_{trip['flight_number']}_{trip['trip_date']}.csv", "text/csv")
