"""Page: Analytics. Rows 23 + 22 (monthly summary and its trips), 11 (network), 45-49 (extra reports)."""
import widgets
from . import monthly_summary, network, revenue, performance, bookings, crew_utilization

TITLE = "Analytics"
TABS = [monthly_summary, network, revenue, performance, bookings, crew_utilization]


def render():
    widgets.render_page(TITLE, TABS)
