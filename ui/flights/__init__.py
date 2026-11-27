"""Page: Flights and Seats (read-only lookups). Rows 1-10 of the mapping sheet.

Each section is one file with TITLE and render(). To add a section: copy a file, edit it,
import it here and add it to TABS.
"""
import widgets
from . import find_flight, flight_detail, schedule_board, seat_map

TITLE = "Flights and Seats"
TABS = [find_flight, flight_detail, schedule_board, seat_map]


def render():
    widgets.render_page(TITLE, TABS)
