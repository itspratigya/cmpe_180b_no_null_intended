"""Row 17: trip_roster(trip_id) - who is on a trip."""
import db
import widgets

TITLE = "Roster by trip"


def render():
    trip = widgets.pick_trip("cr")
    if trip is None:
        return
    widgets.show_trip_summary(trip)
    ok, roster = widgets.attempt(db.query, "SELECT * FROM trip_roster(%(t)s)", {"t": trip["trip_id"]})
    if ok:
        widgets.show_table(roster, "No crew assigned to this trip yet.")
