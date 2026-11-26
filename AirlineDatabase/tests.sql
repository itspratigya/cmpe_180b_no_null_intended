\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';

-- Source: member1/tests.sql
-- my tests for the constraints in 01_schema.sql
-- each test tries an insert/delete and checks if it got accepted or rejected.
-- I roll everything back at the end so the data doesn't change.
--
-- psql -d airline -f tests/test_constraints.sql

BEGIN;

CREATE TEMP TABLE test_results (test_name TEXT, should_fail BOOLEAN, failed BOOLEAN, message TEXT);

CREATE FUNCTION pg_temp.run_test(test_name TEXT, sql TEXT, should_fail BOOLEAN) RETURNS void AS $$
BEGIN
    EXECUTE sql;
    INSERT INTO test_results VALUES (test_name, should_fail, false, 'accepted');
EXCEPTION WHEN OTHERS THEN
    INSERT INTO test_results VALUES (test_name, should_fail, true, SQLERRM);
END;
$$ LANGUAGE plpgsql;

-- airports
SELECT pg_temp.run_test('bad airport code', $$INSERT INTO airports VALUES ('sj1','X','X','X','America/Los_Angeles',0,0)$$, true);
SELECT pg_temp.run_test('fake timezone', $$INSERT INTO airports VALUES ('ZZZ','X','X','X','Mars/Olympus',0,0)$$, true);
SELECT pg_temp.run_test('latitude over 90', $$INSERT INTO airports VALUES ('ZZY','X','X','X','UTC',95,0)$$, true);
SELECT pg_temp.run_test('valid airport', $$INSERT INTO airports VALUES ('OAK','Oakland International','Oakland','United States','America/Los_Angeles',37.7213,-122.2208)$$, false);

-- airlines and aircraft
SELECT pg_temp.run_test('duplicate airline code', $$INSERT INTO airlines (iata_code, name) VALUES ('UA','Fake Air')$$, true);
SELECT pg_temp.run_test('duplicate tail number', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (1,'N101AA','Boeing 737-800',160)$$, true);
SELECT pg_temp.run_test('aircraft with 0 seats', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (1,'N999ZZ','Boeing 737-800',0)$$, true);
SELECT pg_temp.run_test('aircraft for airline that does not exist', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (9999,'N998ZZ','Boeing 737-800',160)$$, true);
SELECT pg_temp.run_test('delete airline that has planes', $$DELETE FROM airlines WHERE airline_id = 1$$, true);

-- routes and stops
SELECT pg_temp.run_test('route to same airport', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','SJC',10)$$, true);
SELECT pg_temp.run_test('route with 0 miles', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','LAX',0)$$, true);
SELECT pg_temp.run_test('route to airport that does not exist', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','QQQ',100)$$, true);
SELECT pg_temp.run_test('stop at the route origin', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' LIMIT 1), 5, 'SJC', 'LAYOVER', 60)$$, true);
SELECT pg_temp.run_test('bad stop type', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 5, 'DEN', 'NAP', 60)$$, true);
SELECT pg_temp.run_test('stop order 0', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 0, 'DEN', 'LAYOVER', 60)$$, true);
SELECT pg_temp.run_test('layover over 24 hours', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 5, 'DEN', 'LAYOVER', 2000)$$, true);

-- flights
SELECT pg_temp.run_test('flight using another airline''s plane',
    $$INSERT INTO flights VALUES ('UA9999', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'DL' LIMIT 1), 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('flight number with wrong airline code',
    $$INSERT INTO flights VALUES ('DL9999', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'UA' LIMIT 1), 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('bad flight number format', $$INSERT INTO flights VALUES ('UA-12', 3, 1, 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('overnight flight is allowed',
    $$INSERT INTO flights VALUES ('UA9998', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'UA' LIMIT 1), 1, '2026-12-01 23:30+00', '2026-12-02 06:10+00')$$, false);

-- seats
SELECT pg_temp.run_test('duplicate seat on same plane', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '1A', 'FIRST')$$, true);
SELECT pg_temp.run_test('bad seat class', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '99A', 'LUXURY')$$, true);
SELECT pg_temp.run_test('bad seat number format', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, 'A12', 'ECONOMY')$$, true);
SELECT pg_temp.run_test('more seats than the plane has', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '99K', 'ECONOMY')$$, true);

SELECT test_name,
       CASE WHEN failed = should_fail THEN 'PASS' ELSE 'FAIL' END AS result,
       left(message, 70) AS message
FROM test_results;

SELECT count(*) FILTER (WHERE failed = should_fail) AS passed,
       count(*) FILTER (WHERE failed <> should_fail) AS failed
FROM test_results;

ROLLBACK;


-- Source: member2/tests.sql
-- Member 2 Database Test Cases

-- Test 1: Verify table records
SELECT 'passengers' AS table_name, COUNT(*) FROM passengers
UNION ALL
SELECT 'bookings', COUNT(*) FROM bookings
UNION ALL
SELECT 'tickets', COUNT(*) FROM tickets
UNION ALL
SELECT 'payments', COUNT(*) FROM payments;


-- Test 2: Passenger itinerary lookup
SELECT
    p.name,
    b.booking_id,
    t.ticket_id,
    t.trip_id,
    t.seat_id
FROM passengers p
JOIN bookings b ON p.passenger_id = b.passenger_id
JOIN tickets t ON b.booking_id = t.booking_id
WHERE p.passenger_id = 500;


-- Test 3: Check duplicate active seats
SELECT trip_id, seat_id, COUNT(*)
FROM tickets
WHERE status = 'ACTIVE'
GROUP BY trip_id, seat_id
HAVING COUNT(*) > 1;


-- Test 4: Verify cancelled bookings
SELECT
    b.booking_id,
    b.status AS booking_status,
    t.status AS ticket_status
FROM bookings b
JOIN tickets t ON b.booking_id = t.booking_id
WHERE b.status = 'CANCELLED';


-- Test 5: Verify payment statuses
SELECT status, COUNT(*), SUM(amount)
FROM payments
GROUP BY status;


-- Test 6: reserve and cancel using a real available seat; rollback afterward.
BEGIN;
SELECT t.trip_id,s.seat_id,t.base_fare FROM flight_trip_details t JOIN seats s USING(aircraft_id)
WHERE t.status IN ('Scheduled','Delayed','Boarding') AND t.planned_departure>now() AND t.base_fare>0
AND NOT EXISTS (SELECT 1 FROM tickets k WHERE k.trip_id=t.trip_id AND k.seat_id=s.seat_id AND k.status='ACTIVE')
ORDER BY t.trip_id,s.seat_id LIMIT 1 \gset
SELECT reserve_seat((SELECT min(passenger_id) FROM passengers),:trip_id,:seat_id,:base_fare,'CARD') AS test_booking \gset
SELECT cancel_booking(:test_booking);
SELECT b.status='CANCELLED' AND t.status='CANCELLED' AND p.status='REFUNDED' AS cancellation_pass
FROM bookings b JOIN tickets t USING(booking_id) JOIN payments p USING(booking_id) WHERE b.booking_id=:test_booking;
ROLLBACK;

-- Test 7: Verify active seats remain unique
SELECT COUNT(*) = 0 AS no_double_bookings
FROM (
    SELECT trip_id, seat_id
    FROM tickets
    WHERE status = 'ACTIVE'
    GROUP BY trip_id, seat_id
    HAVING COUNT(*) > 1
) duplicates;


-- Source: member3/tests.sql
-- =====================================================================
-- 06_tests.sql
-- Automated tests for the business rules, operations, look-ups, generated
-- data and report totals. Runs inside ONE transaction and rolls back at
-- the end, so your data is left exactly as it was.
--
--   psql -v ON_ERROR_STOP=1 -f 06_tests.sql      (exit code 0 = all passed)
--
-- Needs 04_generate_data.sql and 04b (or the real ticket data) loaded.
-- =====================================================================
\set QUIET on
BEGIN;

CREATE TEMP TABLE test_results (id SERIAL, name TEXT, passed BOOLEAN, detail TEXT);
CREATE TEMP TABLE fx (k TEXT PRIMARY KEY, v TEXT);

CREATE FUNCTION pg_temp.t_check(p_name TEXT, p_ok BOOLEAN, p_detail TEXT DEFAULT '') RETURNS void
LANGUAGE sql AS $$ INSERT INTO test_results (name, passed, detail) VALUES (p_name, COALESCE(p_ok, false), p_detail) $$;

-- run p_sql and expect an error whose message matches p_pattern (changes are rolled back)
CREATE FUNCTION pg_temp.expect_error(p_name TEXT, p_sql TEXT, p_pattern TEXT) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE EXCEPTION 'NO_ERROR_RAISED';
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM = 'NO_ERROR_RAISED' THEN
            PERFORM pg_temp.t_check(p_name, false, 'expected an error but the statement succeeded');
        ELSE
            PERFORM pg_temp.t_check(p_name, SQLERRM ILIKE p_pattern, SQLERRM);
        END IF;
    END;
END $$;

-- run p_sql and expect it to succeed (changes are kept)
CREATE FUNCTION pg_temp.expect_ok(p_name TEXT, p_sql TEXT) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
        PERFORM pg_temp.t_check(p_name, true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM pg_temp.t_check(p_name, false, SQLERRM);
    END;
END $$;

CREATE FUNCTION pg_temp.fx(p_k TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT v FROM fx WHERE k = p_k $$;

-- make a test trip on 2035-01-10 (UTC). Aircraft defaults to the flight's own aircraft.
CREATE FUNCTION pg_temp.mk_trip(p_flight TEXT, p_dep TEXT, p_arr TEXT, p_aircraft INT DEFAULT NULL) RETURNS INT
LANGUAGE sql AS $$
    INSERT INTO flight_trip_details (flight_number, aircraft_id, trip_date, planned_departure, planned_arrival, base_fare)
    SELECT f.flight_number, COALESCE(p_aircraft, f.aircraft_id), DATE '2035-01-10',
           (DATE '2035-01-10' + p_dep::time) AT TIME ZONE 'UTC',
           (DATE '2035-01-10' + p_arr::time) AT TIME ZONE 'UTC', 100
    FROM flights f WHERE f.flight_number = p_flight
    RETURNING trip_id
$$;

-- ---------------------------------------------------------------------
-- Fixtures: one airline with >= 7 flights, one captain of that airline,
-- and some other crew for the negative tests.
-- ---------------------------------------------------------------------
INSERT INTO fx
SELECT 'airline', airline_id::text FROM (SELECT airline_id FROM flights GROUP BY airline_id HAVING COUNT(DISTINCT aircraft_id) >= 7 ORDER BY airline_id LIMIT 1) a;
INSERT INTO fx SELECT 'f' || rn, flight_number
FROM (SELECT flight_number, row_number() OVER (ORDER BY flight_number) rn FROM (SELECT DISTINCT ON (aircraft_id) flight_number, aircraft_id FROM flights WHERE airline_id = pg_temp.fx('airline')::int ORDER BY aircraft_id,flight_number) distinct_planes) x
WHERE rn <= 7;
INSERT INTO fx SELECT 'cap', c.crew_id::text FROM crew c JOIN pilots p USING (crew_id)
 WHERE c.airline_id = pg_temp.fx('airline')::int AND c.status = 'Active' AND p.rank = 'Captain'
   AND NOT EXISTS (SELECT 1 FROM flight_crew fc JOIN flight_trip_details t USING (trip_id) WHERE fc.crew_id = c.crew_id AND t.trip_date >= DATE '2034-01-01')
 ORDER BY c.crew_id LIMIT 1;
INSERT INTO fx SELECT 'other_airline_pilot', c.crew_id::text FROM crew c JOIN pilots p USING (crew_id)
 WHERE c.airline_id <> pg_temp.fx('airline')::int AND c.status = 'Active' AND p.rank = 'Captain' ORDER BY c.crew_id LIMIT 1;
INSERT INTO fx SELECT 'inactive', crew_id::text FROM crew
 WHERE airline_id = pg_temp.fx('airline')::int AND status <> 'Active' ORDER BY crew_id LIMIT 1;
INSERT INTO fx SELECT 'first_officer', c.crew_id::text FROM crew c JOIN pilots p USING (crew_id)
 WHERE c.airline_id = pg_temp.fx('airline')::int AND c.status = 'Active' AND p.rank = 'First Officer' ORDER BY c.crew_id LIMIT 1;
INSERT INTO fx SELECT 'attendant', crew_id::text FROM crew
 WHERE airline_id = pg_temp.fx('airline')::int AND status = 'Active' AND role = 'Flight Attendant' ORDER BY crew_id LIMIT 1;
INSERT INTO fx SELECT 'purser', crew_id::text FROM crew
 WHERE airline_id = pg_temp.fx('airline')::int AND status = 'Active' AND role = 'Purser' ORDER BY crew_id LIMIT 1;
INSERT INTO fx SELECT 'arrived_trip', trip_id::text FROM flight_trip_details WHERE status = 'Arrived' ORDER BY trip_id LIMIT 1;
INSERT INTO fx SELECT 'cancelled_trip', trip_id::text FROM flight_trip_details WHERE status = 'Cancelled' ORDER BY trip_id LIMIT 1;

SELECT pg_temp.t_check('fixtures found (airline, 7 flights, captain, other-airline pilot, inactive, FO, attendant, purser, arrived/cancelled trip)',
    (SELECT COUNT(*) FROM fx) = 16, (SELECT COUNT(*)::text || ' of 16 fixtures' FROM fx));

-- test trips (all on 2035-01-10, UTC)
INSERT INTO fx VALUES
 ('tA', pg_temp.mk_trip(pg_temp.fx('f1'), '10:00', '12:00')::text),
 ('tB', pg_temp.mk_trip(pg_temp.fx('f2'), '11:00', '13:00')::text),   -- overlaps tA
 ('tC', pg_temp.mk_trip(pg_temp.fx('f3'), '13:00', '15:00')::text),   -- exactly the rest gap after tA
 ('tD', pg_temp.mk_trip(pg_temp.fx('f4'), '12:59', '14:30')::text),   -- 1 minute short of the rest gap
 ('tE', pg_temp.mk_trip(pg_temp.fx('f5'), '20:00', '22:00')::text);   -- the trip we staff fully

-- =====================================================================
-- RULE: no overlapping assignments
-- =====================================================================
SELECT pg_temp.expect_ok('R1  assign captain to trip A',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tA'), pg_temp.fx('cap')));
SELECT pg_temp.expect_error('R2  same person on an overlapping trip is rejected',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tB'), pg_temp.fx('cap')), '%overlapping%');
SELECT pg_temp.expect_error('R3  1 minute short of the rest gap is rejected',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tD'), pg_temp.fx('cap')), '%overlapping%');
SELECT pg_temp.expect_ok('R4  exactly the rest gap after the previous trip is allowed',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tC'), pg_temp.fx('cap')));
SELECT pg_temp.expect_error('R5  direct INSERT into flight_crew is also checked (trigger, not just the function)',
    format('INSERT INTO flight_crew VALUES (%s, %s, ''Captain'')', pg_temp.fx('tB'), pg_temp.fx('cap')), '%overlapping%');
SELECT pg_temp.expect_error('R6  moving a trip so it overlaps the crew''s other trip is rejected',
    format('UPDATE flight_trip_details SET planned_departure = (DATE ''2035-01-10'' + TIME ''11:30'') AT TIME ZONE ''UTC'' WHERE trip_id = %s', pg_temp.fx('tC')),
    '%overlap%');

-- aircraft rule
SELECT pg_temp.expect_error('R7  same aircraft on an overlapping trip is rejected',
    format('SELECT pg_temp.mk_trip(%L, ''10:30'', ''11:30'', (SELECT aircraft_id FROM flight_trip_details WHERE trip_id = %s))',
           pg_temp.fx('f6'), pg_temp.fx('tA')), '%Aircraft%');
SELECT pg_temp.expect_error('R8  aircraft turnaround: 29 min after the previous trip is rejected',
    format('SELECT pg_temp.mk_trip(%L, ''12:29'', ''13:30'', (SELECT aircraft_id FROM flight_trip_details WHERE trip_id = %s))',
           pg_temp.fx('f6'), pg_temp.fx('tA')), '%Aircraft%');
SELECT pg_temp.expect_ok('R9  aircraft turnaround: exactly 30 min after is allowed',
    format('SELECT pg_temp.mk_trip(%L, ''12:30'', ''13:30'', (SELECT aircraft_id FROM flight_trip_details WHERE trip_id = %s))',
           pg_temp.fx('f6'), pg_temp.fx('tA')));
SELECT pg_temp.expect_error('R10 a trip cannot arrive before it departs',
    format('SELECT pg_temp.mk_trip(%L, ''15:00'', ''14:00'')', pg_temp.fx('f7')), '%check%');

-- cancelling frees the crew
SELECT pg_temp.expect_ok('R11 unassign crew from an open trip',
    format('SELECT unassign_crew(%s, %s)', pg_temp.fx('tC'), pg_temp.fx('cap')));
SELECT pg_temp.expect_ok('R12 cancel trip A',
    format('SELECT update_flight_status(%s, ''Cancelled'')', pg_temp.fx('tA')));
SELECT pg_temp.expect_ok('R13 a cancelled trip no longer blocks the crew member (B overlaps cancelled A)',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tB'), pg_temp.fx('cap')));

-- =====================================================================
-- RULE: who may be assigned
-- =====================================================================
SELECT pg_temp.expect_error('W1  crew from another airline is rejected',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tE'), pg_temp.fx('other_airline_pilot')), '%airline%');
SELECT pg_temp.expect_error('W2  crew who are not Active are rejected',
    format('SELECT assign_crew(%s, %s, ''Cabin Crew'')', pg_temp.fx('tE'), pg_temp.fx('inactive')), '%not Active%');
SELECT pg_temp.expect_error('W3  a flight attendant cannot be Captain',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tE'), pg_temp.fx('attendant')), '%not a qualified%');
SELECT pg_temp.expect_error('W4  a First Officer cannot be Captain',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('tE'), pg_temp.fx('first_officer')), '%not a qualified%');
SELECT pg_temp.expect_error('W5  a purser cannot fill a Cabin Crew position',
    format('SELECT assign_crew(%s, %s, ''Cabin Crew'')', pg_temp.fx('tE'), pg_temp.fx('purser')), '%not a Flight Attendant%');
SELECT pg_temp.expect_error('W6  cannot change crew of a finished trip',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('arrived_trip'), pg_temp.fx('cap')), '%Cannot change crew%');
SELECT pg_temp.expect_error('W7  cannot change crew of a cancelled trip',
    format('SELECT assign_crew(%s, %s, ''Captain'')', pg_temp.fx('cancelled_trip'), pg_temp.fx('cap')), '%Cannot change crew%');
SELECT pg_temp.expect_error('W8  the trigger also blocks a direct INSERT on a cancelled trip',
    format('INSERT INTO flight_crew VALUES (%s, %s, ''Captain'')', pg_temp.fx('cancelled_trip'), pg_temp.fx('cap')), '%cancelled%');

-- =====================================================================
-- OPERATION: status workflow (trip E)
-- =====================================================================
SELECT pg_temp.expect_error('S1  boarding is refused while the crew is incomplete',
    format('SELECT update_flight_status(%s, ''Boarding'')', pg_temp.fx('tE')), '%crew is not complete%');

-- staff trip E completely using the look-up function
DO $$
DECLARE
    e INT := pg_temp.fx('tE')::int;
    s v_trip_staffing%ROWTYPE;
    d TEXT; n INT; r RECORD;
BEGIN
    SELECT * INTO s FROM v_trip_staffing WHERE trip_id = e;
    FOR d, n IN SELECT * FROM (VALUES ('Captain', s.need_captain), ('First Officer', s.need_first_officer),
                                      ('Purser', s.need_purser), ('Cabin Crew', s.need_cabin_crew)) v LOOP
        FOR r IN SELECT crew_id FROM available_crew(e, d) LIMIT n LOOP
            PERFORM assign_crew(e, r.crew_id, d);
        END LOOP;
    END LOOP;
    PERFORM pg_temp.t_check('S2  trip E can be fully staffed from available_crew()', trip_crew_complete(e),
        (SELECT format('captain %s/%s, FO %s/%s, purser %s/%s, cabin %s/%s', have_captain, need_captain,
                have_first_officer, need_first_officer, have_purser, need_purser, have_cabin_crew, need_cabin_crew)
         FROM v_trip_staffing WHERE trip_id = e));
END $$;

SELECT pg_temp.expect_error('S3  over-staffing a position is rejected',
    format('SELECT assign_crew(%s, (SELECT crew_id FROM available_crew(%s, ''Captain'') LIMIT 1), ''Captain'')', pg_temp.fx('tE'), pg_temp.fx('tE')),
    '%already has enough crew%');
SELECT pg_temp.expect_error('S4  the same person cannot be assigned twice to one trip',
    format('SELECT assign_crew(%s, (SELECT crew_id FROM flight_crew WHERE trip_id = %s AND duty = ''Purser''), ''Cabin Crew'')',
           pg_temp.fx('tE'), pg_temp.fx('tE')), '%already%');
SELECT pg_temp.expect_ok('S5  Scheduled -> Boarding once the crew is complete',
    format('SELECT update_flight_status(%s, ''Boarding'')', pg_temp.fx('tE')));
SELECT pg_temp.expect_error('S6  Boarding -> Arrived (skipping Departed) is rejected',
    format('SELECT update_flight_status(%s, ''Arrived'')', pg_temp.fx('tE')), '%Illegal status change%');
SELECT pg_temp.expect_ok('S7  Boarding -> Departed',
    format('SELECT update_flight_status(%s, ''Departed'', TIMESTAMPTZ ''2035-01-10 20:05:00+00'')', pg_temp.fx('tE')));
SELECT pg_temp.t_check('S8  Departed writes actual_departure_time',
    (SELECT actual_departure_time = TIMESTAMPTZ '2035-01-10 20:05:00+00' FROM flight_trip_details WHERE trip_id = pg_temp.fx('tE')::int));
SELECT pg_temp.expect_error('S9  arrival time before departure time is rejected',
    format('SELECT update_flight_status(%s, ''Arrived'', TIMESTAMPTZ ''2035-01-10 19:00:00+00'')', pg_temp.fx('tE')), '%not after departure%');
SELECT pg_temp.expect_ok('S10 Departed -> Arrived',
    format('SELECT update_flight_status(%s, ''Arrived'', TIMESTAMPTZ ''2035-01-10 22:03:00+00'')', pg_temp.fx('tE')));
SELECT pg_temp.t_check('S11 Arrived writes actual_arrival_time',
    (SELECT actual_arrival_time = TIMESTAMPTZ '2035-01-10 22:03:00+00' FROM flight_trip_details WHERE trip_id = pg_temp.fx('tE')::int));
SELECT pg_temp.expect_error('S12 Arrived is final',
    format('SELECT update_flight_status(%s, ''Scheduled'')', pg_temp.fx('tE')), '%Illegal status change%');
SELECT pg_temp.expect_error('S13 Cancelled is final',
    format('SELECT update_flight_status(%s, ''Scheduled'')', pg_temp.fx('tA')), '%Illegal status change%');
SELECT pg_temp.expect_error('S14 unknown trip is rejected',
    'SELECT update_flight_status(-1, ''Boarding'')', '%does not exist%');
SELECT pg_temp.expect_error('S15 crew of a finished trip cannot be removed',
    format('SELECT unassign_crew(%s, (SELECT crew_id FROM flight_crew WHERE trip_id = %s LIMIT 1))', pg_temp.fx('tE'), pg_temp.fx('tE')),
    '%Cannot change crew%');
SELECT pg_temp.expect_error('S16 invalid status text violates the table constraint',
    format('UPDATE flight_trip_details SET status = ''Flying'' WHERE trip_id = %s', pg_temp.fx('tB')), '%check%');

-- =====================================================================
-- LOOK-UPS
-- =====================================================================
SELECT pg_temp.t_check('L1  trip_roster returns every assigned person, captain first',
    (SELECT COUNT(*) FROM trip_roster(pg_temp.fx('tE')::int)) = (SELECT COUNT(*) FROM flight_crew WHERE trip_id = pg_temp.fx('tE')::int)
    AND (SELECT duty FROM trip_roster(pg_temp.fx('tE')::int) LIMIT 1) = 'Captain');
SELECT pg_temp.t_check('L2  trip_roster shows the pilot licence number',
    (SELECT license_no FROM trip_roster(pg_temp.fx('tE')::int) WHERE duty = 'Captain') LIKE 'ATP-%');
SELECT pg_temp.t_check('L3  crew_schedule lists the person''s trips on a day, in time order, cancelled ones flagged',
    (SELECT (array_agg(status::text ORDER BY planned_departure))[1:2] FROM crew_schedule(pg_temp.fx('cap')::int, DATE '2035-01-10', DATE '2035-01-10'))
        = ARRAY['Cancelled', 'Scheduled']
    AND (SELECT COUNT(*) FROM crew_schedule(pg_temp.fx('cap')::int, DATE '2035-01-10', DATE '2035-01-10')) >= 2
    AND (SELECT array_agg(planned_departure) = array_agg(planned_departure ORDER BY planned_departure)
         FROM crew_schedule(pg_temp.fx('cap')::int, DATE '2035-01-10', DATE '2035-01-10')),
    'got: ' || COALESCE((SELECT string_agg(status || ' @ ' || planned_departure, ', ' ORDER BY planned_departure)
                         FROM crew_schedule(pg_temp.fx('cap')::int, DATE '2035-01-10', DATE '2035-01-10')), 'no rows'));
SELECT pg_temp.t_check('L4  crew_schedule is empty outside the date range',
    (SELECT COUNT(*) FROM crew_schedule(pg_temp.fx('cap')::int, DATE '2035-02-01', DATE '2035-02-28')) = 0);
SELECT pg_temp.t_check('L5  available_crew excludes someone who is busy at that time (captain is on trip B)',
    NOT EXISTS (SELECT 1 FROM available_crew(pg_temp.fx('tD')::int, 'Captain') WHERE crew_id = pg_temp.fx('cap')::int)
    AND EXISTS (SELECT 1 FROM available_crew(pg_temp.fx('tD')::int, 'Captain')));
SELECT pg_temp.t_check('L6  available_crew never offers inactive or other-airline crew',
    NOT EXISTS (SELECT 1 FROM available_crew(pg_temp.fx('tD')::int, 'Cabin Crew') a
                JOIN crew c ON c.crew_id = a.crew_id
                WHERE c.status <> 'Active' OR c.airline_id <> pg_temp.fx('airline')::int));
SELECT pg_temp.t_check('L7  status board only lists trips inside its window',
    NOT EXISTS (SELECT 1 FROM v_flight_status_board WHERE planned_departure < now() - interval '3 hours' OR planned_departure > now() + interval '24 hours'));

-- =====================================================================
-- GENERATED DATA
-- =====================================================================
SELECT pg_temp.t_check('D1  data exists (crew, pilots, trips, rosters)',
    (SELECT COUNT(*) FROM crew) > 0 AND (SELECT COUNT(*) FROM pilots) > 0
    AND (SELECT COUNT(*) FROM flight_trip_details WHERE trip_date < DATE '2035-01-01') > 0
    AND (SELECT COUNT(*) FROM flight_crew) > 0);
SELECT pg_temp.t_check('D2  no crew member is double-booked anywhere in the data (with rest gap)',
    NOT EXISTS (
        SELECT 1 FROM flight_crew a
        JOIN flight_crew b ON b.crew_id = a.crew_id AND b.trip_id > a.trip_id
        JOIN flight_trip_details ta ON ta.trip_id = a.trip_id AND ta.status <> 'Cancelled'
        JOIN flight_trip_details tb ON tb.trip_id = b.trip_id AND tb.status <> 'Cancelled'
        WHERE ta.planned_departure - crew_rest_gap() < tb.planned_arrival
          AND tb.planned_departure < ta.planned_arrival + crew_rest_gap()));
SELECT pg_temp.t_check('D3  no aircraft is double-booked anywhere in the data',
    NOT EXISTS (
        SELECT 1 FROM flight_trip_details a
        JOIN flight_trip_details b ON b.aircraft_id = a.aircraft_id AND b.trip_id > a.trip_id
        WHERE a.status <> 'Cancelled' AND b.status <> 'Cancelled'
          AND a.planned_departure - aircraft_turnaround() < b.planned_arrival
          AND b.planned_departure < a.planned_arrival + aircraft_turnaround()));
SELECT pg_temp.t_check('D4  every assigned person works for the flight''s airline and was Active',
    NOT EXISTS (SELECT 1 FROM flight_crew fc JOIN crew c USING (crew_id)
                JOIN flight_trip_details t USING (trip_id) JOIN flights f USING (flight_number)
                WHERE c.airline_id <> f.airline_id OR c.status <> 'Active'));
SELECT pg_temp.t_check('D5  captains / first officers on rosters really hold that pilot rank',
    NOT EXISTS (SELECT 1 FROM flight_crew fc LEFT JOIN pilots p USING (crew_id)
                WHERE fc.duty IN ('Captain', 'First Officer') AND p.rank IS DISTINCT FROM fc.duty));
SELECT pg_temp.t_check('D6  every trip that has already departed, and every trip with a roster, has a complete crew',
    NOT EXISTS (SELECT 1 FROM v_trip_staffing s
                WHERE s.status <> 'Cancelled' AND NOT s.crew_complete AND s.planned_departure < DATE '2034-01-01'
                  AND (s.planned_departure < now()
                       OR s.have_captain + s.have_first_officer + s.have_purser + s.have_cabin_crew > 0)));
SELECT pg_temp.t_check('D7  finished trips have both actual times, unfinished ones have no actual arrival',
    NOT EXISTS (SELECT 1 FROM flight_trip_details
                WHERE (status = 'Arrived' AND (actual_departure_time IS NULL OR actual_arrival_time IS NULL))
                   OR (status IN ('Scheduled', 'Delayed', 'Boarding', 'Cancelled') AND (actual_departure_time IS NOT NULL OR actual_arrival_time IS NOT NULL))));
SELECT pg_temp.t_check('D8  licence numbers are unique and every pilot has a crew row with role Pilot',
    (SELECT COUNT(DISTINCT license_no) FROM pilots) = (SELECT COUNT(*) FROM pilots)
    AND NOT EXISTS (SELECT 1 FROM pilots p JOIN crew c USING (crew_id) WHERE c.role <> 'Pilot'));

-- =====================================================================
-- REPORT TOTALS
-- =====================================================================
SELECT pg_temp.t_check('F1  route revenue adds up to the ticket total (no double counting)',
    (SELECT SUM(ticket_revenue) FROM v_trip_load WHERE trip_date < DATE '2034-01-01')
    = (SELECT COALESCE(SUM(tk.fare), 0) FROM tickets tk JOIN flight_trip_details t USING (trip_id)
       WHERE tk.status = 'ACTIVE' AND t.status <> 'Cancelled' AND t.trip_date < DATE '2034-01-01'));
SELECT pg_temp.t_check('F2  no trip is more than 100% full',
    (SELECT COUNT(*) FROM v_trip_load WHERE load_factor_pct > 100) = 0);
SELECT pg_temp.t_check('F3  cancelled trips earn no revenue in the reports',
    (SELECT COUNT(*) FROM v_trip_load l JOIN flight_trip_details t USING (trip_id) WHERE t.status = 'Cancelled') = 0);
SELECT pg_temp.t_check('F4  every seat is sold at most once per trip',
    (SELECT COUNT(*) FROM (SELECT 1 FROM tickets WHERE status = 'ACTIVE' GROUP BY trip_id, seat_id HAVING COUNT(*) > 1) d) = 0);

-- ---------------------------------------------------------------------
-- Results
-- ---------------------------------------------------------------------
\set QUIET off
SELECT id, CASE WHEN passed THEN 'PASS' ELSE 'FAIL' END AS result, name,
       CASE WHEN passed THEN '' ELSE detail END AS failure_detail
FROM test_results ORDER BY id;

SELECT COUNT(*) FILTER (WHERE passed) AS passed, COUNT(*) FILTER (WHERE NOT passed) AS failed, COUNT(*) AS total
FROM test_results;

DO $$
DECLARE n INT;
BEGIN
    SELECT COUNT(*) INTO n FROM test_results WHERE NOT passed;
    IF n > 0 THEN RAISE EXCEPTION '% test(s) FAILED', n; END IF;
END $$;

ROLLBACK;

