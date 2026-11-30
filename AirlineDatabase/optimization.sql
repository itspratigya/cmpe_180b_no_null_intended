\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';

-- Source: member1/optimization.sql
-- I wrote this to show how much the indexes help on the most common searches.
-- Compare planner settings; not a literal index removal benchmark.
-- Discourage index scans locally; never drop integrity constraints.
-- needs flight_trip_details and tickets to exist.
--
-- psql -d airline -f 06_optimization_demo.sql > optimization_results.txt

\pset pager off

-- q1: flights from Sample route today with number of open seats
\set q1 'SELECT f.flight_number, t.trip_id, t.base_fare, (SELECT count(*) FROM seats s WHERE s.aircraft_id = t.aircraft_id) - (SELECT count(*) FROM tickets k WHERE k.trip_id = t.trip_id AND k.status = ''ACTIVE'') AS open_seats FROM routes r JOIN flights f ON f.route_id = r.route_id JOIN flight_trip_details t ON t.flight_number = f.flight_number AND t.trip_date = current_date WHERE r.route_id = (SELECT min(route_id) FROM flights) ORDER BY f.scheduled_departure_time'

-- q2: seat map for one flight today
\set q2 'SELECT s.seat_number, s.class, k.ticket_id IS NULL AS available FROM flight_trip_details t JOIN seats s ON s.aircraft_id = t.aircraft_id LEFT JOIN tickets k ON k.trip_id = t.trip_id AND k.seat_id = s.seat_id AND k.status = ''ACTIVE'' WHERE t.flight_number = (SELECT min(flight_number) FROM flight_trip_details WHERE trip_date = current_date) AND t.trip_date = current_date'

-- q3: flights that stop at ORD
\set q3 'SELECT f.flight_number, r.departure_airport_code, r.arrival_airport_code FROM route_stops rs JOIN routes r ON r.route_id = rs.route_id JOIN flights f ON f.route_id = r.route_id WHERE rs.airport_code = (SELECT min(airport_code) FROM route_stops)'

-- q4: all Departures from a sample airport in time order
\set q4 'SELECT f.flight_number, r.arrival_airport_code, f.scheduled_departure_time FROM routes r JOIN flights f ON f.route_id = r.route_id WHERE r.departure_airport_code = (SELECT min(r2.departure_airport_code) FROM routes r2 JOIN flights f2 ON f2.route_id=r2.route_id) ORDER BY f.scheduled_departure_time'


\echo '==================== INDEX SCANS DISCOURAGED ===================='
BEGIN;
SET LOCAL enable_indexscan = off;
SET LOCAL enable_indexonlyscan = off;
SET LOCAL enable_bitmapscan = off;

\echo 'q1 - Sample route today with open seats'
EXPLAIN (ANALYZE, COSTS OFF) :q1;
\echo 'q2 - seat map for one flight'
EXPLAIN (ANALYZE, COSTS OFF) :q2;
\echo 'q3 - Flights at a sample stop'
EXPLAIN (ANALYZE, COSTS OFF) :q3;
\echo 'q4 - Departures from a sample airport'
EXPLAIN (ANALYZE, COSTS OFF) :q4;
ROLLBACK;


\echo '==================== NORMAL PLANNER ===================='
\echo 'q1 - Sample route today with open seats'
EXPLAIN (ANALYZE, COSTS OFF) :q1;
\echo 'q2 - seat map for one flight'
EXPLAIN (ANALYZE, COSTS OFF) :q2;
\echo 'q3 - Flights at a sample stop'
EXPLAIN (ANALYZE, COSTS OFF) :q3;
\echo 'q4 - Departures from a sample airport'
EXPLAIN (ANALYZE, COSTS OFF) :q4;


-- Source: member2/optimization.sql
-- Compare plans without removing integrity constraints.
BEGIN;
SET LOCAL enable_indexscan=off;
SET LOCAL enable_indexonlyscan=off;
SET LOCAL enable_bitmapscan=off;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_passenger_itinerary WHERE passenger_id=(SELECT min(passenger_id) FROM v_passenger_itinerary);
ROLLBACK;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_passenger_itinerary WHERE passenger_id=(SELECT min(passenger_id) FROM v_passenger_itinerary);


-- Source: member3/optimization.sql
-- Measure operational and reporting queries on integrated data.
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_flight_status_board;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_trip_load WHERE trip_date=current_date;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM mv_monthly_route_revenue ORDER BY month,route_id;

