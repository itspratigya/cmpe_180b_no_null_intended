# Database

PostgreSQL schema, sample data, tests and optimization for the airline project.

Use a **fresh, empty database**. The data generator resets data, so never run it on a database you want to keep. Do not run the per-member scripts, as in memebrs_dir against this database.

The generator is a medium version for the class project. Few tables like airports, airlines, aircrafts have smaller number of data because other tables entries are based on multiplication of the size of these tables hence cascading multiplication can cause data of the order of 100K for some tables. For data generation it is ensured that no table holds records more than 5000. Tables include 25 airports, 8 airlines, 28 aircraft, up to 10 route candidates per airline, 12 days of trips (5 days back, 6 ahead, plus today) and 1,200 passengers by default. Flight and booking counts depend on scheduling and available seats. Each trip needs one captain, one first officer, one purser and up to 2 cabin crew.

## Files

| File | Purpose                                                          |
|---|------------------------------------------------------------------|
| `schema.sql` | Tables, constraints, functions, triggers, views                  |
| `data_gen.sql` | Sample data generation                                           |
| `roles.sql` | Roles and users `airline_operator1` / `airline_operator2` for UI connection |
| `run_all.sql` | Runs the schema and data scripts in the right order              |
| `tests.sql` | Integration tests                                                |
| `database_counts.sql` | Row counts per table                                             |
| `optimization.sql` | Index and query-plan checks                                      |
| `database_results.txt` `integration_test_results.txt` `optimization_results.txt` | Saved results and outputs from different tests     |
| `members_dir` | Individual member's code stored for referance       |


## Set up 

### Option 1: (Postgres and psql tools)
Create database `airline` in postgres Pgadmin tool. Then open psql tool from the database and run each file separately in the order : schema.sql -> data_gen.sql -> tests.sql -> roles.sql. Then you can run the test files in any order. 
Command to run an sql file directly from psql tool: ``` \i absolute_file_path ```


### Option 2: (Windows, PowerShell, run from the repository root)
```powershell
& "C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres airline
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline -v ON_ERROR_STOP=1 -f database/run_all.sql
```


Enter the PostgreSQL password when asked. NOTICE messages are normal. Check the exit code (`echo $LASTEXITCODE`); it should be 0. Apply the roles file **after** the data is generated.

Then, once, as the database owner:

```sql
REFRESH MATERIALIZED VIEW mv_monthly_route_revenue;
```

The monthly summary in the UI stays empty until this has run.

### Option 3: Mac / Linux

```bash
createdb airline
psql -d airline -v ON_ERROR_STOP=1 -f database/run_all.sql
```

## Check the database

```sql
\pset pager off
\dt public.*     -- tables
\dv public.*     -- views
\df public.*     -- functions
\dm public.*     -- materialized views
```

Exact row counts:

```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_db -f database/database_counts.sql
```

## Tests

```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline -v ON_ERROR_STOP=1 -f database/tests.sql
```

Read the results as well as the exit code. Run the tests again after optimization to confirm nothing broke.

### Integration checks

Expected results are in brackets.

```sql
-- passenger itinerary (10 rows)
SELECT p.name, b.booking_id, t.ticket_id, ft.flight_number, ft.planned_departure, s.seat_number
FROM passengers p
JOIN bookings b ON p.passenger_id = b.passenger_id
JOIN tickets t ON b.booking_id = t.booking_id
JOIN flight_trip_details ft ON t.trip_id = ft.trip_id
JOIN seats s ON t.seat_id = s.seat_id
LIMIT 10;

-- seat on the wrong aircraft (0)
SELECT COUNT(*) FROM tickets t
JOIN flight_trip_details ft ON t.trip_id = ft.trip_id
JOIN seats s ON t.seat_id = s.seat_id
WHERE s.aircraft_id <> ft.aircraft_id;

-- seat sold twice on the same trip (0 rows)
SELECT trip_id, seat_id, COUNT(*) FROM tickets
WHERE status = 'ACTIVE' GROUP BY trip_id, seat_id HAVING COUNT(*) > 1;

-- stored columns that are not timezone-aware (0 rows)
SELECT c.table_name, c.column_name, c.data_type
FROM information_schema.columns c
JOIN information_schema.tables t
  ON c.table_schema = t.table_schema AND c.table_name = t.table_name
WHERE c.table_schema = 'public' AND t.table_type = 'BASE TABLE'
  AND c.data_type IN ('timestamp without time zone', 'time without time zone', 'time with time zone');
```

## Optimization

```powershell
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline -v ON_ERROR_STOP=1 -f database/optimization.sql
```

This shows query plans and execution times (EXPLAIN ANALYZE), comparing index scans discouraged against the normal planner. Constraints are not removed. Times vary between runs, so compare with the saved file in `results/` rather than expecting identical numbers.

## Save results

```powershell
psql -U postgres -d airline -v ON_ERROR_STOP=1 -f database/tests.sql        > database/results/test_results.txt 2>&1
psql -U postgres -d airline -v ON_ERROR_STOP=1 -f database/optimization.sql > database/results/optimization_results.txt 2>&1
psql -U postgres -d airline -f database/database_counts.sql                  > database/results/database_counts.txt 2>&1
```

(Use the full path to `psql.exe` if it is not on your PATH.) Re-save the files after any SQL change so they never go stale.

## Roles and users

| Role | Access |
|---|---|
| `app_reader` | Read all tables and views, run all functions |
| `app_operator` | Reader plus the inserts / updates / deletes the functions need (bookings, status updates, crew assignment, new trips) and ownership of the monthly revenue view so it can be refreshed |


## Database operations used by the UI

| Operation | SQL interface |
|---|---|
| Flight search | `search_flights(from, to)` |
| Dated search | `search_flights_on_date(from, to, date, [class])` |
| Departure board | `departures_board(airport, date)` |
| Seat map / availability | `seat_map`, `seat_map_grid`, `seat_availability(flight_number, date)` |
| Create passenger | insert into `passengers` |
| Reserve seat | `reserve_seat(passenger_id, trip_id, seat_id, fare, method)` |
| Cancel booking | `cancel_booking(booking_id)` |
| Change seat | `change_ticket_seat(ticket_id, new_seat_id)` |
| Itinerary | `v_passenger_itinerary` |
| Assign / remove crew | `assign_crew(trip_id, crew_id, duty)`, `unassign_crew(trip_id, crew_id)` |
| Flight status | `update_flight_status(trip_id, status, [event_time])` |
| Crew | `trip_roster`, `available_crew`, `crew_schedule` |
| Reports | `v_trip_load`, `mv_monthly_route_revenue` |

Use parameterized queries. Fares come from the database, never from customer input. Payments are simulated.

## Notes

- Integration changes made to the combined schema: ticket foreign keys and seat validation, real trip and seat ids instead of mock ids, matching ticket and payment statuses, and an index on `flight_trip_details (aircraft_id, planned_departure)` that keeps the trip-time trigger fast. The team should review them.
- Sample bookings are random, so some trips are fuller than others.
