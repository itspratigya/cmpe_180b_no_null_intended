"""Page: Reservations. New booking (rows 32, 24, 7, 8, 36, 25) and Manage booking (rows 32-35, 28, 29, 27, 26, 37)."""
import widgets
from . import new_booking, manage_booking

TITLE = "Reservations"
TABS = [new_booking, manage_booking]


def render():
    widgets.render_page(TITLE, TABS)
