# Airline Database Management System

CMPE 180B - Team No Null Intended

A PostgreSQL database for flights, passengers, bookings, tickets, payments and flight crews, with a small Streamlit web app on top of it. The three members' work is combined into one database that is filled with generated sample data.

## Team work responsibility

| Member | Area |
|---|---|
| Member 1 | Airports, airlines, aircraft, routes, flights and seats. Report and presentation. |
| Member 2 | Passengers, bookings, tickets and payments. Integration, testing, results and GitHub. |
| Member 3 | Flight trips, crew, pilots, reports, UI, backend and user roles. |

## Repository layout

```
database/   SQL files (schema, data, queries, tests, roles), saved test results     -> database/README.md
ui/         Streamlit app (login, six pages)                                        -> ui/README.md
docs/       ER diagram, presentation deck, report
```

## Documents
All project related documents can be found in docs directory. It contains ER Diagram, Final project report, presentation dec, etc.


## Quick start

1. **Build the database.** Create a new, empty PostgreSQL database and run the SQL files. Full commands, test expectations and troubleshooting are in [database/README.md](database/README.md).
2. **Run the tests** (also in the database README).
3. **Start the UI.** Install the requirements, create `ui/.env` from `ui/.env.example`, and run `streamlit run app.py` from the `ui` folder. Steps are in [ui/README.md](ui/README.md).

We used PostgreSQL 18 and Python 3.11 on Windows and Mac.

## Sample data size

The generator is kept intentionally of the project's scale with no table exceeding 5000 records : 25 airports, 8 airlines, 28 aircraft, 12 days of trips and 1,200 passengers. The exact row counts are produced by `database_counts.sql`; record them here after your final run:

| Table | Rows |
|---|---:|
| aircraft | 28 |
| aircraft_model_layout | 21 |
| airports | 25 |
| airlines | 8 |
| flights | 57 |
| routes | 56 |
| route_stops | 11 |
| seats | 3,972 |
| passengers | 1,200 |
| bookings | 2,400 |
| payments | 2,400 |
| tickets | 2,400 |
| crew | 724 |
| pilots | 290 |
| flight_crew | 3,412 |
| flight_trip_details | 684 |

Some numbers change from run to run because the generator uses the current date.

## Results

Saved outputs are in `AirlineDatabase/*_results.txt`:

- test results (integration tests)
- optimization results (EXPLAIN ANALYZE timings)
- table list and row counts

The summary of what passed and the timing table belong in `results files` and the database README, not here, so they stay in one place.

## Date and time

Stored date and time columns are `TIMESTAMPTZ` so they represent real points in time; scripts use UTC. Airport time zones are used only to show local times and to calculate recurring departures. `trip_date` stays a `DATE` because it only stores a calendar day. The recurring flight schedule uses 1 December 2026 as its reference date; actual flights come from `flight_trip_details`.

## Working on the repository

- `main` is the shared branch. Use a separate branch for each change and merge after review. Do not force-push over other members' work.
- Never commit passwords, `.env` files or database backups (`*.dump`). The `.gitignore` excludes them; check with `git status` before every commit.
- Repository: https://github.com/itspratigya/cmpe_180b_no_null_intended

