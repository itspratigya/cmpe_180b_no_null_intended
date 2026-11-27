# Airport Operations UI (Streamlit)

A small Python web app on top of the airport PostgreSQL database (schema in `schema.sql`).
Login -> six pages in the sidebar. **Users created: currently, all created users can open every page.**
The Log out button is in the sidebar on every page.

## Run it 
```
cd ui
python -m venv .venv
.venv\Scripts\activate
python -m pip install -r requirements.txt
pip install -r requirements.txt
cp .env.example .env     # set DB_* and the app users
streamlit run app.py
```

You can add a user: `python make_user.py`, paste the printed `name:hash` into `APP_USERS` (comma-separated).

## Pages and sections (each section = one file)
| Page (folder) | Sections | Database objects used |
|---|---|---|
| Home (`views/home.py`) | metrics, shortcuts, departure board | `v_flight_status_board`, `departures_board` |
| Flights and Seats (`flights/`) | Find a flight, Flight detail, Schedule board, Seat map | `search_flights`, `route_points`, `search_flights_on_date`, `seat_availability`, `v_flight_details`, `aircraft_seat_config`, `flight_timeline`, `departures_board`, `seat_map`, `seat_map_grid` |
| Reservations (`reservations/`) | New booking, Manage booking | `search_flights_on_date`, `seat_map`, `reserve_seat`, `v_passenger_itinerary`, `change_ticket_seat`, `cancel_booking`, plain queries on `passengers`, `bookings`, `tickets`, `payments` |
| Flight Operations (`flight_ops/`) | Live board, Update status, Trips, Manifest | `v_flight_status_board`, `update_flight_status`, `flight_trip_details`, `departure_on_date`|
| Crew (`crew/`) | Staffing worklist, Assign / remove, Roster by trip, Schedule by person, Crew directory | `v_trip_staffing`, `trip_roster`, `available_crew`, `assign_crew`, `unassign_crew`, `crew_schedule`, `crew` |
| Analytics (`analytics/`) | Monthly summary, Network, Revenue, Performance, Bookings, Crew utilization | `mv_monthly_route_revenue`, `v_trip_load`, `v_busiest_routes`, `v_airport_connectivity` + plain queries |


## Notes and assumptions
- Fare comes from `flight_trip_details.base_fare` (one flat fare for every class) and is passed to `reserve_seat`.
- Cancelling a single ticket (row 37) is a plain UPDATE with no refund.


## Code map
```
app.py              login gate, sidebar (user, pages, logout)
auth.py, config.py  hashed-password check; settings
db.py               the ONLY file that talks to PostgreSQL
queries.py          SQL shared by several screens
widgets.py          shared screen pieces (tables, trip picker, open_tab shortcut)
member2_api.py      calls to Member 2's functions
<page>/__init__.py  TITLE + TABS list; <page>/<tab>.py has TITLE and render()
tests/              stand-in streamlit/psycopg + test database built from schema.sql
```

## Add a section or a page
- New section: copy any file in a page folder, set `TITLE`, write `render()`, add it to `TABS` in that folder's `__init__.py`.
- New page: copy a page folder, then add it to `PAGES` in `app.py`.

## Tests
```
PGHOST=... PGUSER=... bash tests/build_test_db.sh airport_real
PGDATABASE=airport_real python3 tests/run_tests.py
```
The tests use stand-in `streamlit`/`psycopg` modules (tests/fakes), so they check logic and SQL, not the real look.
