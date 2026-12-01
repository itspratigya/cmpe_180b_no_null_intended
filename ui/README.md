# UI (Streamlit)

A small web app on top of the airline PostgreSQL database. Log in, then use six pages from the sidebar. All logged-in users can open every page. The **Log out** button is in the sidebar on every page.

Set up the database first (see `../database/README.md`).

## Run it

Windows (Command Prompt), from the `ui` folder:

```
python -m venv .venv
.venv\Scripts\activate
python -m pip install -r requirements.txt
cp .env.example .env     # set DB passwords in the .env file
streamlit run app.py
```

Edit `.env`: set the `DB_*` values and the app users. Use a database user as created in the roles file and **not** the root user, `postgres`. Always start Streamlit from the `ui` folder inside the activated environment, because the light theme and hidden Deploy button come from `.streamlit/config.toml`.

To add a UI user, run `python make_user.py` and paste the printed `name:hash` into `APP_USERS` (comma-separated).

If `pip` fails on Windows with an error about `websockets.exe`, you are installing into the system Python; use the virtual environment above.

## Pages and sections

Each section is one file in its page folder.

| Page (folder) | Sections | Database objects used |
|---|---|---|
| Home (`views/home.py`) | metrics, shortcuts, departure board | `v_flight_status_board`, `departures_board` |
| Flights and Seats (`flights/`) | Find a flight, Flight detail, Schedule board, Seat map | `search_flights`, `route_points`, `search_flights_on_date`, `seat_availability`, `v_flight_details`, `aircraft_seat_config`, `flight_timeline`, `departures_board`, `seat_map`, `seat_map_grid` |
| Reservations (`reservations/`) | New booking, Manage booking | `search_flights_on_date`, `seat_map`, `reserve_seat`, `v_passenger_itinerary`, `change_ticket_seat`, `cancel_booking`, plain queries on `passengers`, `bookings`, `tickets`, `payments` |
| Flight Operations (`flight_ops/`) | Live board, Update status, Trips, Manifest | `v_flight_status_board`, `update_flight_status`, `flight_trip_details`, `departure_on_date` |
| Crew (`crew/`) | Staffing worklist, Assign / remove, Roster by trip, Schedule by person, Crew directory | `v_trip_staffing`, `trip_roster`, `available_crew`, `assign_crew`, `unassign_crew`, `crew_schedule`, `crew` |
| Analytics (`analytics/`) | Monthly summary, Network, Revenue, Performance, Bookings, Crew utilization | `mv_monthly_route_revenue`, `v_trip_load`, `v_busiest_routes`, `v_airport_connectivity` + plain queries |

## Notes and assumptions

- The fare for a reservation comes from `flight_trip_details.base_fare` (one flat fare for every class) and is passed to `reserve_seat`; it is never typed by the user.
- Cancelling a single ticket is a plain update with no refund. Cancelling a whole booking uses `cancel_booking`, which refunds.
- The monthly summary needs `mv_monthly_route_revenue` to be refreshed (the Refresh button on that page does this).

## Code map

```
app.py              login gate, sidebar (user, pages, logout)
auth.py, config.py  hashed-password check; settings
db.py               the ONLY file that talks to PostgreSQL
queries.py          SQL shared by several screens
widgets.py          shared screen pieces (tables, trip picker, open_tab shortcut)
member2_api.py      calls to the booking functions (reserve, cancel, change seat)
<page>/__init__.py  TITLE + TABS list; <page>/<tab>.py has TITLE and render()
.streamlit/         theme and toolbar settings
tests/              stand-in streamlit/psycopg + a test database for the UI tests
```

## Add a section or a page

- New section: copy any file in a page folder, set `TITLE`, write `render()`, add it to `TABS` in that folder's `__init__.py`.
- New page: copy a page folder, then add it to `PAGES` in `app.py`.

## UI tests

```
PGHOST=... PGUSER=... bash tests/build_test_db.sh airport_real
PGDATABASE=airport_real python3 tests/run_tests.py
```

The tests use stand-in `streamlit` / `psycopg` modules, so they check logic and SQL, not how the pages look. Run the app once in a browser as well.
