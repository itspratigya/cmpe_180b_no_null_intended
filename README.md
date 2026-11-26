# Airline Database Management System

CMPE 180B - Team No Null Intended

Our project uses PostgreSQL to manage flights, passengers, bookings, tickets, payments and flight crews. We combined all three members' work into one database using generated sample data.

## Team members

- Member 1: Airports, airlines, aircraft, routes, flights and seats. Also handles the report and presentation.
- Member 2: Passengers, bookings, tickets and payments. Also handles integration, testing, results and GitHub.
- Member 3: Flight trips, crew, pilots, reports, UI, backend and user roles.

## Consolidated Database Setup

All three members' SQL files have been combined into the `AirlineDatabase` folder to simplify database setup and UI integration.

### Files

| File | Description |
|---|---|
| `schema.sql` | Combined tables, constraints, functions, triggers, and views |
| `data_gen.sql` | Combined sample data generation |
| `run_all.sql` | Runs the schema and data generation scripts |
| `tests.sql` | Combined integration tests |
| `optimization.sql` | Database optimization and performance tests |

### Database Setup

Navigate to the consolidated folder:

```bash
cd AirlineDatabase
```

Create a new PostgreSQL database:

```bash
createdb airline_db
```

Run the complete database setup:

```bash
psql -d airline_db -v ON_ERROR_STOP=1 -v past_days=7 -v future_days=7 -v staff_days=8 -f run_all.sql
```

### Integration Testing

```bash
psql -d airline_db -v ON_ERROR_STOP=1 -f tests.sql
```

### Optimization Testing

```bash
psql -d airline_db -v ON_ERROR_STOP=1 -f optimization.sql
```

### Verify Database Tables

```bash
psql -d airline_db -c "\dt"
```

The database should contain 16 tables.

### UI Integration

The UI should connect to the database created using the consolidated SQL files. All existing database functions and views are available through the combined schema.

The original member folders are retained for reference. Use the `AirlineDatabase` folder for final database setup and UI integration.

For PostgreSQL installations requiring a specific username, add `-U username` to the PostgreSQL commands.


## File structure

Each member has their own folder (`member1`, `member2`, `member3`). Each folder contains:

- `schema.sql` - Creates tables, constraints and indexes.
- `data.sql` - Inserts and generates sample data.
- `queries.sql` - Contains queries, views, functions and triggers.
- `tests.sql` - Tests that the database works correctly.
- `optimization.sql` - Tests query performance.
- `results.txt` - Test results for that member.
- `operations_allowed_from_UI.txt` - Lists UI operations and their required inputs.

Member 3 also has `control_users_roles.sql` for user access (not finished yet).

The main folder contains `run_all.sql`, `run_tests.sql`, `run_optimization.sql`, the combined results files, `.gitignore` and this README.

## How to run the project

We used PostgreSQL 18.6 on Windows. Make sure PostgreSQL is installed and running. Open the folder containing `run_all.sql`, type `cmd` in the File Explorer address bar and press Enter.

If downloading from GitHub after the project is uploaded, you can also use:

```cmd
git clone https://github.com/itspratigya/cmpe_180b_no_null_intended.git
cd cmpe_180b_no_null_intended
```

### 1. Create the database

Run in CMD:

```cmd
"C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres airline_standardized
```

Enter your PostgreSQL password when asked. If the database already exists, use a new database name and replace it in the commands below.

### 2. Run all three parts

```cmd
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -v past_days=7 -v future_days=7 -v staff_days=8 -f run_all.sql
echo %ERRORLEVEL%
```

This creates the tables, functions and sample data in the correct order. The exit code should be 0. Some NOTICE messages are normal. Only run this script on a new empty database because it resets data. The sample uses seven past days, seven future days and eight staffing days.

### 3. Check the database

```cmd
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized
```

Inside PostgreSQL, run:

```sql
\pset pager off
\dt public.*
\dv public.*
\df public.*
\dm public.*
```

There should be 16 permanent tables. To see exact row counts:

```sql
SELECT format('SELECT %L AS table_name, COUNT(*) AS row_count FROM %I.%I;', table_name, table_schema, table_name)
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name
\gexec
```

Type `\q` to return to CMD.

### 4. Run the tests

```cmd
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f run_tests.sql
echo %ERRORLEVEL%
```

Member 1 should have 24 passed and 0 failed. Member 2's cancellation and double-booking checks should return `t`. Member 3 should have 57 passed and 0 failed. Check the results as well as the exit code.

### 5. Run optimization

```cmd
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f run_optimization.sql
echo %ERRORLEVEL%
```

This shows the query plans and execution times. Run the tests again after optimization to check that nothing broke.

## Integration checks

Connect to PostgreSQL using step 3. Run the following queries to check that the three parts work together.

### Passenger itinerary

```sql
SELECT p.name, b.booking_id, t.ticket_id, ft.flight_number,
       ft.planned_departure, s.seat_number
FROM passengers p
JOIN bookings b ON p.passenger_id = b.passenger_id
JOIN tickets t ON b.booking_id = t.booking_id
JOIN flight_trip_details ft ON t.trip_id = ft.trip_id
JOIN seats s ON t.seat_id = s.seat_id
LIMIT 10;
```

Expected: 10 rows.

### Seat and trip integrity

```sql
SELECT COUNT(*) AS invalid_seats
FROM tickets t
JOIN flight_trip_details ft ON t.trip_id = ft.trip_id
JOIN seats s ON t.seat_id = s.seat_id
WHERE s.aircraft_id <> ft.aircraft_id;

SELECT COUNT(*) AS invalid_trips
FROM tickets t
LEFT JOIN flight_trip_details ft ON t.trip_id = ft.trip_id
WHERE ft.trip_id IS NULL;

SELECT trip_id, seat_id, COUNT(*)
FROM tickets WHERE status = 'ACTIVE'
GROUP BY trip_id, seat_id HAVING COUNT(*) > 1;

SELECT COUNT(*) AS invalid_passengers
FROM bookings b
LEFT JOIN passengers p ON b.passenger_id = p.passenger_id
WHERE p.passenger_id IS NULL;
```

Expected: all counts zero and duplicate-seat query returns zero rows.

### Stored timestamp consistency

```sql
SELECT c.table_name, c.column_name, c.data_type
FROM information_schema.columns c
JOIN information_schema.tables t
  ON c.table_schema = t.table_schema AND c.table_name = t.table_name
WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE'
AND c.data_type IN ('timestamp without time zone',
                    'time without time zone', 'time with time zone');
```

Expected: zero rows. DATE is allowed for calendar days.

## Date and time

We changed stored time columns to `TIMESTAMPTZ` so they represent consistent points in time. Our scripts use UTC. We use the airport timezone to show local times and calculate recurring departures. `trip_date` stays as `DATE` because it only stores a day. Some views return `TIME` for local clock times, which is fine because those are not stored time columns.

The recurring flight schedule uses December 1, 2026 as a reference date. Actual flight dates and times come from `flight_trip_details`. Reports and crew date filters use UTC. The team should review this schedule setup before deployment.

## Test results

Both the original installation and a fresh installation in `airline_final_test` worked. Member 1 passed 24/24 tests and Member 3 passed 57/57 tests. Member 2's reservation checks also passed. We found no invalid seats, missing trips, missing passengers or duplicate active seats. The crew audit found no overlaps, airline mismatches or understaffed trips within its staffing window. Some future trips are intentionally not staffed yet.

### Data from the first run

| Table | Exact rows |
|---|---:|
| airports | 43 |
| airlines | 12 |
| aircraft | 816 |
| routes | 1,685 |
| route_stops | 499 |
| flights | 2,642 |
| seats | 175,968 |
| passengers | 1,000 |
| bookings | 2,000 |
| tickets | 2,000 |
| payments | 2,000 |
| flight_trip_details | 39,630 |
| crew | 35,761 |
| pilots | 11,680 |
| flight_crew | 235,626 |

The `aircraft_model_layout` table also exists. We did not record its exact count. Total: 16 tables.

The first run had 2,000 successful payments totaling 654,783.62. The fresh run had 235,674 crew assignments and payments totaling 664,750.90. Some results change because the data generator uses the current date and time.

## Optimization results

We used EXPLAIN ANALYZE to compare query times with index scans discouraged and with normal planner settings. We did not remove constraints.

| Query | Index scans discouraged (ms) | Normal planner (ms) |
|---|---:|---:|
| SJC to JFK flights with open seats | 24.343 | 0.208 |
| Seat map | 13.485 | 0.295 |
| Flights stopping at ORD | 0.322 | 0.188 |
| Departures from SJC | 0.251 | 0.283 |
| Passenger itinerary | 12.226 | 0.058 |

Member 3 also tested the status board (117.845 ms), daily occupancy report (2.625 ms) and monthly revenue view (0.303 ms). These only have one measured time each.

Most queries were faster with the normal planner. The departure query was slightly slower. Times can change between runs, and the saved results file may show different times.

## Saving results

Run these commands in CMD to save the output in text files. Check the exit code after each command.

```cmd
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f run_tests.sql > integration_test_results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f run_optimization.sql > optimization_results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f member1/tests.sql > member1/results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f member2/tests.sql > member2/results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -v ON_ERROR_STOP=1 -f member3/tests.sql > member3/results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -c "SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE' ORDER BY table_name;" > database_results.txt 2>&1
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_standardized -c "SELECT relname AS table_name, n_live_tup AS estimated_rows FROM pg_stat_user_tables ORDER BY relname;" >> database_results.txt 2>&1
```

The database results file uses estimated row counts. Use step 3 for exact counts.

## Backup and restore

To save a local backup:

```cmd
"C:\Program Files\PostgreSQL\18\bin\pg_dump.exe" -U postgres -Fc -d airline_standardized -f airline_standardized_backup.dump
echo %ERRORLEVEL%
dir *.dump
```

To test restoring the backup into a separate database:

```cmd
"C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres airline_restore_test
"C:\Program Files\PostgreSQL\18\bin\pg_restore.exe" -U postgres --exit-on-error -d airline_restore_test airline_standardized_backup.dump
echo %ERRORLEVEL%
"C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_restore_test -v ON_ERROR_STOP=1 -f run_tests.sql
```

Compare row counts with the original database. Keep the dump file off GitHub. The backup was created, but restoring it has not been tested yet.

## UI operations

The `operations_allowed_from_UI.txt` files have the full list of functions and inputs for the UI. Here are the main ones:

| Operation | SQL interface / inputs |
|---|---|
| Flight search | `search_flights(origin_code,destination_code)` |
| Dated search | `search_flights_on_date(origin_code,destination_code,date,optional_class)` |
| Departure board | `departures_board(airport_code,date)` |
| Seat map / availability | `seat_map`, `seat_map_grid`, `seat_availability(flight_number,date)` |
| Create passenger | Insert name, email, optional phone into passengers |
| Reserve seat | `reserve_seat(passenger_id,trip_id,seat_id,fare,payment_method)` |
| Cancel booking | `cancel_booking(booking_id)` |
| Change seat | `change_ticket_seat(ticket_id,new_seat_id)` |
| Itinerary | `v_passenger_itinerary`, filter by passenger_id |
| Payment lookup | payments, filter by booking_id |
| Assign / remove crew | `assign_crew(trip_id,crew_id,duty)`, `unassign_crew(trip_id,crew_id)` |
| Flight status update | `update_flight_status(trip_id,new_status,event_time)` (event time optional) |
| Crew roster | `trip_roster(trip_id)` |
| Crew availability | `available_crew(trip_id,duty)` |
| Crew schedule | `crew_schedule(crew_id,from_date,to_date)` |
| Reports | `v_trip_load`, `mv_monthly_route_revenue` |

Use parameterized queries in the backend. Check user permissions and get fares from trusted database data, not customer input. Payments are simulated. Do not use the postgres superuser for the UI. Refresh the revenue materialized view when updated reports are needed.

## Changes made during integration

Besides renaming files and changing time datatypes, we added ticket foreign keys and seat validation, used real trip and seat IDs instead of mock IDs, matched ticket and payment statuses, updated tests and changed how optimization is tested. The team should review these extra changes. Original ZIP files were kept unchanged. Sample bookings may be concentrated on a few flights.

## GitHub

Our shared branch is intended to be `main`. Use separate branches for new changes and merge after review. The repository is:

https://github.com/itspratigya/cmpe_180b_no_null_intended

Make sure `.gitignore` excludes backups and private files:

```gitignore
*.dump
.env
.env.*
__pycache__/
*.pyc
.venv/
venv/
.vscode/
.idea/
```

If Git is already set up, check the remote and staged files:

```cmd
git remote -v
git ls-remote --heads origin
git check-ignore airline_standardized_backup.dump
git status
```

If the shared remote is empty and you have write access:

```cmd
git add .
git status
git diff --cached
```

Check that no passwords, private files or backups are staged. Then run:

```cmd
git branch -M main
git commit -m "Integrate airline database and test results"
git push -u origin main
```

If the remote already has files, fetch or clone it and work on a separate branch instead. Do not force-push over other members' work.

## Still to finish

- Verify optimization and rerun tests on the fresh test database.
- Check the individual saved test logs and review extra integration changes.
- Test restoring the backup.
- Finish and test the UI, backend and user roles (Member 3).
- Confirm the GitHub upload.
