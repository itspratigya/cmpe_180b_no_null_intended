"""Page: Crew. Rows 40/21 (worklist), 19/15/16 (assign), 17 (roster), 18 (schedule), 39/41 (directory)."""
import widgets
from . import staffing_worklist, assign_remove, roster_by_trip, schedule_by_person, crew_directory

TITLE = "Crew"
TABS = [staffing_worklist, assign_remove, roster_by_trip, schedule_by_person, crew_directory]


def render():
    widgets.render_page(TITLE, TABS)
