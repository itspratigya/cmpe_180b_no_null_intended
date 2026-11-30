"""Monthly summary dashboard: row 23 (mv_monthly_route_revenue) and, merged in, row 22 (v_trip_load):
the table of every trip of the chosen month."""
from datetime import date

import pandas as pd
import streamlit as st

import db
import widgets

TITLE = "Monthly summary"


def render():
    if st.button("Refresh data", key="ms_refresh"):
        ok, _ = widgets.attempt(db.execute, "REFRESH MATERIALIZED VIEW mv_monthly_route_revenue")
        if ok:
            widgets.flash("success", "Monthly data refreshed.")
            st.rerun()
    widgets.show_flash()

    ok, frame = widgets.attempt(db.query_df, """
        SELECT m.month, m.route_id, r.departure_airport_code || ' to ' || r.arrival_airport_code AS route,
               m.trips, m.seats_sold, m.seats_offered, m.load_factor_pct, m.revenue
        FROM mv_monthly_route_revenue m JOIN routes r ON r.route_id = m.route_id
        ORDER BY m.month, route
    """)
    if not ok:
        return
    if frame.empty:
        st.info("No monthly data yet. Try 'Refresh data'.")
        return
    for col in ("trips", "seats_sold", "seats_offered", "load_factor_pct", "revenue"):
        frame[col] = frame[col].astype(float)
    frame["month"] = pd.to_datetime(frame["month"])
    frame["label"] = frame["month"].dt.strftime("%Y-%m")

    months = sorted(frame["label"].unique())
    month = st.selectbox("Month", months, index=len(months) - 1, key="ms_month")
    current = frame[frame["label"] == month]

    sold, offered = current["seats_sold"].sum(), current["seats_offered"].sum()
    a, b, c, d = st.columns(4)
    a.metric("Revenue", f"{current['revenue'].sum():,.2f}")
    b.metric("Trips", int(current["trips"].sum()))
    c.metric("Seats sold", int(sold))
    d.metric("Load factor", f"{(100 * sold / offered if offered else 0):.1f}%")

    st.subheader("Revenue by month")
    st.bar_chart(frame.groupby("label")["revenue"].sum())
    st.subheader("Load factor by month")
    by_month = frame.groupby("label")[["seats_sold", "seats_offered"]].sum()
    st.line_chart(100 * by_month["seats_sold"] / by_month["seats_offered"].where(by_month["seats_offered"] > 0))
    st.subheader(f"Top routes in {month}")
    widgets.show_table(current.sort_values("revenue", ascending=False).head(10)
                       .assign(month=month)[["month", "route", "trips", "seats_sold", "load_factor_pct", "revenue"]])

    _trips_of_month(month, current)


def _trips_of_month(month, current):
    """Row 22: one line per trip (seats, seats sold, load factor, revenue) for the chosen month."""
    st.subheader(f"Trips in {month}")
    year, mon = int(month[:4]), int(month[5:])
    start = date(year, mon, 1)
    end = date(year + (mon == 12), mon % 12 + 1, 1)                  # first day of the next month
    routes = {int(r.route_id): r.route for r in current.itertuples()}
    route_id = st.selectbox("Route (optional)", [None] + sorted(routes), key="ms_route",
                            format_func=lambda i: "All routes" if i is None else routes[i])
    sql = """
        SELECT l.*, a.name AS airline, r.departure_airport_code AS origin, r.arrival_airport_code AS destination
        FROM v_trip_load l
        JOIN flights f  ON f.flight_number = l.flight_number
        JOIN airlines a ON a.airline_id = f.airline_id
        JOIN routes r   ON r.route_id = f.route_id
        WHERE l.trip_date >= %(start)s AND l.trip_date < %(end)s
    """
    params = {"start": start, "end": end}
    if route_id is not None:
        sql += " AND f.route_id = %(route)s"
        params["route"] = route_id
    sql += " ORDER BY l.trip_date, l.flight_number LIMIT 1000"
    ok, trips = widgets.attempt(db.query_df, sql, params)
    if not ok:
        return
    st.caption("Includes trips that have not flown yet; the summary above counts only flights already flown.")
    widgets.show_table(trips, "No trips in this month.")
    if not trips.empty:
        st.download_button("Download CSV", trips.to_csv(index=False), f"trips_{month}.csv", "text/csv")
