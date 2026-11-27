"""Page: Flight Operations. Rows 20 (live board), 14 (status), 31/42/43 (trips), 38 (manifest)."""
import widgets
from . import live_board, update_status, trips, manifest

TITLE = "Flight Operations"
TABS = [live_board, update_status, trips, manifest]


def render():
    widgets.render_page(TITLE, TABS)
