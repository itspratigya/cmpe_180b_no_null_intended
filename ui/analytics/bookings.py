"""Row 48: cancellation and refund rate by month."""
import streamlit as st

import db
import widgets

TITLE = "Bookings"


def render():
    ok, frame = widgets.attempt(db.query_df, """
        SELECT date_trunc('month', b.booking_date)::date AS month,
               COUNT(DISTINCT b.booking_id) AS bookings,
               COUNT(DISTINCT b.booking_id) FILTER (WHERE b.status = 'CANCELLED') AS cancelled,
               ROUND(100.0 * COUNT(DISTINCT b.booking_id) FILTER (WHERE b.status = 'CANCELLED')
                     / COUNT(DISTINCT b.booking_id), 1) AS cancel_pct,
               COALESCE(SUM(p.amount) FILTER (WHERE p.status = 'REFUNDED'), 0) AS refunded
        FROM bookings b
        LEFT JOIN payments p ON p.booking_id = b.booking_id
        GROUP BY 1 ORDER BY 1 DESC
    """)
    if not ok:
        return
    widgets.show_table(frame, "No bookings yet.")
    if not frame.empty:
        st.subheader("Cancellation rate (%)")
        st.line_chart(frame.sort_values("month").set_index("month")["cancel_pct"].astype(float))
