-- CMPE 180B: Airline Database Tests
-- Run after schema.sql, data_gen.sql and roles.sql.
-- Rollback at the end to preserve existing records.

\set ON_ERROR_STOP on
\pset pager off

SET TIME ZONE 'UTC';

BEGIN;

CREATE TEMP TABLE test_results (
    id serial,
    test_name text,
    passed boolean,
    detail text
);

CREATE FUNCTION pg_temp.check_test(n text, q text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    ok boolean;
BEGIN
    EXECUTE q INTO ok;

    INSERT INTO test_results(test_name, passed, detail)
    VALUES(n, coalesce(ok, false),
        CASE WHEN ok THEN 'OK'
        ELSE 'Assertion false or NULL' END);

EXCEPTION WHEN OTHERS THEN
    INSERT INTO test_results(test_name, passed, detail)
    VALUES(n, false, SQLSTATE || ': ' || SQLERRM);
END $$;


CREATE FUNCTION pg_temp.reject_test(n text, q text, expected text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
    msg text;
    code text;
BEGIN
    BEGIN
        EXECUTE q;

        RAISE EXCEPTION USING
            ERRCODE = 'ZX001',
            MESSAGE = 'Unexpected success';

    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS
            msg = MESSAGE_TEXT,
            code = RETURNED_SQLSTATE;
    END;

    INSERT INTO test_results(test_name, passed, detail)
    VALUES(n,
        code <> 'ZX001'
        AND (code = expected OR position(expected in msg) > 0),
        code || ': ' || msg);
END $$;


-- =========================================================
-- Member 1: Airports, Airlines, Aircraft, Routes and Flights
-- =========================================================

-- Check that generated data exists

SELECT pg_temp.check_test('Data: airports',
    $q$SELECT EXISTS (SELECT 1 FROM airports)$q$);

SELECT pg_temp.check_test('Data: airlines',
    $q$SELECT EXISTS (SELECT 1 FROM airlines)$q$);

SELECT pg_temp.check_test('Data: aircraft',
    $q$SELECT EXISTS (SELECT 1 FROM aircraft)$q$);

SELECT pg_temp.check_test('Data: routes',
    $q$SELECT EXISTS (SELECT 1 FROM routes)$q$);

SELECT pg_temp.check_test('Data: route_stops',
    $q$SELECT EXISTS (SELECT 1 FROM route_stops)$q$);

SELECT pg_temp.check_test('Data: flights',
    $q$SELECT EXISTS (SELECT 1 FROM flights)$q$);

SELECT pg_temp.check_test('Data: seats',
    $q$SELECT EXISTS (SELECT 1 FROM seats)$q$);

SELECT pg_temp.check_test('Data: crew',
    $q$SELECT EXISTS (SELECT 1 FROM crew)$q$);

SELECT pg_temp.check_test('Data: pilots',
    $q$SELECT EXISTS (SELECT 1 FROM pilots)$q$);

SELECT pg_temp.check_test('Data: flight_trip_details',
    $q$SELECT EXISTS (SELECT 1 FROM flight_trip_details)$q$);

SELECT pg_temp.check_test('Data: flight_crew',
    $q$SELECT EXISTS (SELECT 1 FROM flight_crew)$q$);

SELECT pg_temp.check_test('Data: passengers',
    $q$SELECT EXISTS (SELECT 1 FROM passengers)$q$);

SELECT pg_temp.check_test('Data: bookings',
    $q$SELECT EXISTS (SELECT 1 FROM bookings)$q$);

SELECT pg_temp.check_test('Data: tickets',
    $q$SELECT EXISTS (SELECT 1 FROM tickets)$q$);

SELECT pg_temp.check_test('Data: payments',
    $q$SELECT EXISTS (SELECT 1 FROM payments)$q$);


-- Check aircraft seat totals

SELECT pg_temp.check_test('Aircraft seat totals',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM aircraft a
        WHERE total_seats <> (
            SELECT count(*)
            FROM seats s
            WHERE s.aircraft_id = a.aircraft_id
        )
    )
    $q$);


-- Check flight details view

SELECT pg_temp.check_test('Flight detail view',
    $q$
    SELECT (SELECT count(*) FROM v_flight_details)
        = (SELECT count(*) FROM flights)
    $q$);


-- Check distance calculation

SELECT pg_temp.check_test('Distance zero',
    $q$SELECT miles_between(0,0,0,0) = 0$q$);

SELECT pg_temp.check_test('Distance one degree',
    $q$SELECT miles_between(0,0,0,1) BETWEEN 68 AND 70$q$);


-- Check ticket status helper

SELECT pg_temp.check_test('Ticket status helper',
    $q$
    SELECT is_active_ticket('ACTIVE')
        AND NOT is_active_ticket('CANCELLED')
        AND NOT is_active_ticket('REFUNDED')
    $q$);


-- Airport constraints

SELECT pg_temp.reject_test('Invalid airport timezone',
    $q$
    UPDATE airports
    SET timezone = 'Not/AZone'
    WHERE airport_code = (
        SELECT min(airport_code) FROM airports
    )
    $q$, 'unknown timezone');

SELECT pg_temp.reject_test('Invalid airport code',
    $q$
    INSERT INTO airports
    VALUES ('sj1','X','X','X','UTC',0,0)
    $q$, '23514');

SELECT pg_temp.reject_test('Invalid latitude',
    $q$
    INSERT INTO airports
    VALUES ('ZZY','X','X','X','UTC',95,0)
    $q$, '23514');


-- Airline and aircraft constraints

SELECT pg_temp.reject_test('Duplicate airline code',
    $q$
    INSERT INTO airlines(iata_code, name)
    SELECT iata_code, 'Test Airline'
    FROM airlines
    LIMIT 1
    $q$, '23505');

SELECT pg_temp.reject_test('Duplicate registration',
    $q$
    INSERT INTO aircraft(
        airline_id, registration_no, model, total_seats
    )
    SELECT airline_id, registration_no, model, total_seats
    FROM aircraft
    LIMIT 1
    $q$, '23505');

SELECT pg_temp.reject_test('Zero aircraft capacity',
    $q$
    UPDATE aircraft
    SET total_seats = 0
    WHERE aircraft_id = (
        SELECT min(aircraft_id) FROM aircraft
    )
    $q$, '23514');


-- Route constraints

SELECT pg_temp.reject_test('Invalid route endpoints',
    $q$
    UPDATE routes
    SET arrival_airport_code = departure_airport_code
    WHERE route_id = (
        SELECT min(route_id) FROM routes
    )
    $q$, '23514');

SELECT pg_temp.reject_test('Zero route distance',
    $q$
    UPDATE routes
    SET distance_miles = 0
    WHERE route_id = (
        SELECT min(route_id) FROM routes
    )
    $q$, '23514');

SELECT pg_temp.reject_test('Invalid route stop',
    $q$
    INSERT INTO route_stops(
        route_id, stop_order, airport_code
    )
    SELECT route_id, 999, departure_airport_code
    FROM routes
    LIMIT 1
    $q$, 'is the origin or destination');


-- Flight constraints

SELECT pg_temp.reject_test('Invalid flight prefix',
    $q$
    UPDATE flights
    SET flight_number = 'ZZ9999'
    WHERE flight_number = (
        SELECT min(flight_number) FROM flights
    )
    $q$, 'should start with');


-- Seat constraints

SELECT pg_temp.reject_test('Duplicate seat',
    $q$
    INSERT INTO seats(aircraft_id, seat_number, class)
    SELECT aircraft_id, seat_number, class
    FROM seats
    LIMIT 1
    $q$, '23505');

SELECT pg_temp.reject_test('Invalid seat class',
    $q$
    UPDATE seats
    SET class = 'LUXURY'
    WHERE seat_id = (
        SELECT min(seat_id) FROM seats
    )
    $q$, '23514');

SELECT pg_temp.reject_test('Invalid seat format',
    $q$
    UPDATE seats
    SET seat_number = 'A12'
    WHERE seat_id = (
        SELECT min(seat_id) FROM seats
    )
    $q$, '23514');

SELECT pg_temp.reject_test('Aircraft seat limit',
    $q$
    INSERT INTO seats(aircraft_id, seat_number, class)
    SELECT aircraft_id, '99K', 'ECONOMY'
    FROM aircraft
    WHERE total_seats = (
        SELECT count(*)
        FROM seats s
        WHERE s.aircraft_id = aircraft.aircraft_id
    )
    AND NOT EXISTS (
        SELECT 1
        FROM seats s
        WHERE s.aircraft_id = aircraft.aircraft_id
            AND seat_number = '99K'
    )
    LIMIT 1
    $q$, 'only has');


-- Route and flight search functions

SELECT pg_temp.check_test('Route points endpoints',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM routes r
        WHERE NOT EXISTS (
            SELECT 1
            FROM route_points(r.route_id) p
            WHERE p.point_order = 0
                AND p.airport_code = r.departure_airport_code
        )
        OR NOT EXISTS (
            SELECT 1
            FROM route_points(r.route_id) p
            WHERE p.point_type = 'DESTINATION'
                AND p.airport_code = r.arrival_airport_code
        )
    )
    $q$);

SELECT pg_temp.check_test('Flight search finds known flight',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM flights f
        JOIN routes r USING(route_id)
        CROSS JOIN LATERAL search_flights(
            r.departure_airport_code,
            r.arrival_airport_code
        ) x
        WHERE x.flight_number = f.flight_number
    )
    $q$);

SELECT pg_temp.check_test('Flight search rejects unknown airports',
    $q$
    SELECT NOT EXISTS (
        SELECT 1 FROM search_flights('ZZZ','ZZZ')
    )
    $q$);

SELECT pg_temp.check_test('Airport connectivity view',
    $q$
    SELECT (SELECT count(*) FROM v_airport_connectivity)
        = (SELECT count(*) FROM airports)
    $q$);

SELECT pg_temp.check_test('Busiest routes totals',
    $q$
    SELECT (SELECT sum(daily_flights) FROM v_busiest_routes)
        = (SELECT count(*) FROM flights)
    $q$);


-- Select a future flight with available seats

CREATE TEMP TABLE fixture AS
SELECT
    t.trip_id,
    t.flight_number,
    t.aircraft_id,
    t.planned_departure,
    t.planned_arrival,
    (t.planned_departure AT TIME ZONE a.timezone)::date
        AS local_day,
    r.departure_airport_code AS origin,
    r.arrival_airport_code AS destination,
    free.ids[1] AS seat1,
    free.ids[2] AS seat2,
    (
        SELECT min(seat_id)
        FROM seats
        WHERE aircraft_id <> t.aircraft_id
    ) AS wrong_seat,
    (
        SELECT min(passenger_id)
        FROM passengers
    ) AS passenger_id
FROM flight_trip_details t
JOIN flights f USING(flight_number)
JOIN routes r USING(route_id)
JOIN airports a
    ON a.airport_code = r.departure_airport_code

CROSS JOIN LATERAL (
    SELECT array_agg(s.seat_id ORDER BY s.seat_id) AS ids
    FROM seats s
    WHERE s.aircraft_id = t.aircraft_id
    AND NOT EXISTS (
        SELECT 1
        FROM tickets k
        WHERE k.trip_id = t.trip_id
            AND k.seat_id = s.seat_id
            AND k.status = 'ACTIVE'
    )
) free

WHERE t.planned_departure > now()
    AND t.status = 'Scheduled'
    AND cardinality(free.ids) >= 2

ORDER BY t.planned_departure, t.trip_id
LIMIT 1;


SELECT pg_temp.check_test('Future test fixture exists',
    $q$
    SELECT count(*) = 1
        AND count(passenger_id) = 1
        AND count(wrong_seat) = 1
    FROM fixture
    $q$);


-- Test 41: Check daily local departure

SELECT pg_temp.check_test('Daily local departure',
    $q$
    SELECT f.planned_departure =
        (
            f.local_day +
            (fl.scheduled_departure_time
                AT TIME ZONE a.timezone)::time
        ) AT TIME ZONE a.timezone
    FROM fixture f
    JOIN flights fl USING(flight_number)
    JOIN airports a ON a.airport_code = f.origin
    $q$);


-- Test 42: Check flight timeline origin

SELECT pg_temp.check_test('Flight timeline origin',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL flight_timeline(
            f.flight_number, f.local_day
        ) x
        WHERE x.point_type = 'ORIGIN'
            AND x.depart_local =
                (f.planned_departure AT TIME ZONE x.timezone)
    )
    $q$);


-- Check departure board

SELECT pg_temp.check_test('Departures board',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL departures_board(
            f.origin, f.local_day
        ) x
        WHERE x.flight_number = f.flight_number
    )
    $q$);


-- Check flight search by date

SELECT pg_temp.check_test('Date search',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL search_flights_on_date(
            f.origin, f.destination, f.local_day
        ) x
        WHERE x.trip_id = f.trip_id
            AND x.open_seats >= 2
    )
    $q$);


-- Check aircraft seat configuration

SELECT pg_temp.check_test('Aircraft seat configuration',
    $q$
    SELECT (
        SELECT sum(num_seats)
        FROM aircraft_seat_config(f.aircraft_id)
    ) = (
        SELECT count(*)
        FROM seats
        WHERE aircraft_id = f.aircraft_id
    )
    FROM fixture f
    $q$);


-- Check free seats

SELECT pg_temp.check_test('Seat map free seat',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL seat_map(
            f.flight_number, f.local_day
        ) m
        WHERE m.seat_id = f.seat1
            AND m.available
    )
    $q$);


-- Check seat map grid

SELECT pg_temp.check_test('Seat map grid',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL seat_map_grid(
            f.flight_number, f.local_day
        )
    )
    $q$);


-- Check seat availability totals

SELECT pg_temp.check_test('Seat availability counts',
    $q$
    SELECT bool_and(total = taken + open)
    FROM fixture f
    CROSS JOIN LATERAL seat_availability(
        f.flight_number, f.local_day
    )
    $q$);


-- =========================================================
-- Member 2: Passengers, Bookings, Tickets and Payments
-- =========================================================

CREATE TEMP TABLE test_booking (
    booking_id int
);


-- Test reservation

SELECT pg_temp.check_test('Reserve seat',
    $q$
    WITH b AS (
        INSERT INTO test_booking
        SELECT reserve_seat(
            passenger_id, trip_id, seat1, 125, 'CARD'
        )
        FROM fixture
        RETURNING booking_id
    )
    SELECT count(*) = 1 FROM b
    $q$);


-- Check booking was created

SELECT pg_temp.check_test('Booking confirmed',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM bookings
        JOIN test_booking USING(booking_id)
        WHERE status = 'CONFIRMED'
    )
    $q$);


-- Check ticket was created

SELECT pg_temp.check_test('Ticket created',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM tickets t
        JOIN test_booking b USING(booking_id)
        JOIN fixture f
            ON t.trip_id = f.trip_id
            AND t.seat_id = f.seat1
        WHERE t.status = 'ACTIVE'
            AND t.fare = 125
    )
    $q$);


-- Check payment was created

SELECT pg_temp.check_test('Payment created',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM payments
        JOIN test_booking USING(booking_id)
        WHERE amount = 125
            AND status = 'SUCCESS'
            AND method = 'CARD'
    )
    $q$);


-- Check passenger itinerary

SELECT pg_temp.check_test('Passenger itinerary',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM v_passenger_itinerary
        JOIN test_booking USING(booking_id)
    )
    $q$);


-- Reserved seat should not be available

SELECT pg_temp.check_test('Reserved seat unavailable',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL seat_map(
            f.flight_number, f.local_day
        ) m
        WHERE m.seat_id = f.seat1
            AND NOT m.available
    )
    $q$);


-- Save booking count before invalid reservations

CREATE TEMP TABLE booking_count AS
SELECT count(*) AS n FROM bookings;


-- Duplicate seat reservation should fail

SELECT pg_temp.reject_test('Double booking rejected',
    $q$
    SELECT reserve_seat(
        passenger_id, trip_id, seat1, 125, 'CARD'
    )
    FROM fixture
    $q$, '23505');


-- Negative fare should fail

SELECT pg_temp.reject_test('Negative fare rejected',
    $q$
    SELECT reserve_seat(
        passenger_id, trip_id, seat2, -1, 'CARD'
    )
    FROM fixture
    $q$, 'Invalid fare');


-- Seat belonging to another aircraft should fail

SELECT pg_temp.reject_test('Wrong aircraft seat rejected',
    $q$
    SELECT reserve_seat(
        passenger_id, trip_id, wrong_seat, 125, 'CARD'
    )
    FROM fixture
    $q$, 'Seat does not belong');


-- Check failed reservations did not create bookings

SELECT pg_temp.check_test('Failed reservations atomic',
    $q$
    SELECT (SELECT count(*) FROM bookings) = n
    FROM booking_count
    $q$);


-- Change ticket seat

SELECT pg_temp.check_test('Change ticket seat',
    $q$
    SELECT change_ticket_seat(t.ticket_id, f.seat2)
        IS NOT NULL
    FROM tickets t
    JOIN test_booking b USING(booking_id)
    CROSS JOIN fixture f
    $q$);


-- Verify new seat was saved

SELECT pg_temp.check_test('Seat change persisted',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM tickets t
        JOIN test_booking USING(booking_id)
        CROSS JOIN fixture f
        WHERE t.seat_id = f.seat2
    )
    $q$);


-- Cancel booking

SELECT pg_temp.check_test('Cancel booking',
    $q$
    SELECT cancel_booking(booking_id)::text IS NOT NULL
    FROM test_booking
    $q$);


-- Verify booking, ticket and payment statuses

SELECT pg_temp.check_test('Cancellation cascades',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM bookings
        JOIN test_booking USING(booking_id)
        WHERE status = 'CANCELLED'
    )
    AND EXISTS (
        SELECT 1
        FROM tickets
        JOIN test_booking USING(booking_id)
        WHERE status = 'CANCELLED'
    )
    AND EXISTS (
        SELECT 1
        FROM payments
        JOIN test_booking USING(booking_id)
        WHERE status = 'REFUNDED'
    )
    $q$);


-- Cancelled seat should become available

SELECT pg_temp.check_test('Cancelled seat released',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL seat_map(
            f.flight_number, f.local_day
        ) m
        WHERE m.seat_id = f.seat2
            AND m.available
    )
    $q$);


-- Already cancelled booking should fail

SELECT pg_temp.reject_test('Repeated cancellation',
    $q$
    SELECT cancel_booking(booking_id)
    FROM test_booking
    $q$, 'already cancelled');


-- Verify no duplicate active seats

SELECT pg_temp.check_test('No duplicate active seats',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM tickets
        WHERE status = 'ACTIVE'
        GROUP BY trip_id, seat_id
        HAVING count(*) > 1
    )
    $q$);


-- Verify every ticket uses the correct aircraft

SELECT pg_temp.check_test('Tickets match aircraft',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM tickets k
        JOIN seats s USING(seat_id)
        JOIN flight_trip_details t USING(trip_id)
        WHERE s.aircraft_id <> t.aircraft_id
    )
    $q$);


-- Cancelled bookings should not have active tickets

SELECT pg_temp.check_test(
    'Cancelled bookings have no active tickets',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM bookings b
        JOIN tickets t USING(booking_id)
        WHERE b.status = 'CANCELLED'
            AND t.status = 'ACTIVE'
    )
    $q$);


-- =========================================================
-- Member 3: Crew, Flight Trips and Reports
-- =========================================================

-- Check crew rest and aircraft turnaround rules

SELECT pg_temp.check_test('Rest gap and turnaround',
    $q$
    SELECT crew_rest_gap() = interval '60 minutes'
        AND aircraft_turnaround() = interval '30 minutes'
    $q$);


-- Check staffing view

SELECT pg_temp.check_test('Staffing view rows',
    $q$
    SELECT (SELECT count(*) FROM v_trip_staffing)
        = (SELECT count(*) FROM flight_trip_details)
    $q$);


-- Check crew roster

SELECT pg_temp.check_test('Crew roster',
    $q$
    SELECT (
        SELECT count(*) FROM trip_roster(f.trip_id)
    ) = (
        SELECT count(*)
        FROM flight_crew c
        WHERE c.trip_id = f.trip_id
    )
    FROM fixture f
    $q$);


-- Check crew qualifications

SELECT pg_temp.check_test('Available crew qualification',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM fixture f
        CROSS JOIN LATERAL available_crew(
            f.trip_id, 'Captain'
        ) c
        WHERE c.pilot_rank IS DISTINCT FROM 'Captain'
    )
    AND EXISTS (SELECT 1 FROM fixture)
    $q$);


-- Test 72: Check crew schedule using DATE arguments

SELECT pg_temp.check_test('Crew schedule',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM flight_crew c
        JOIN flight_trip_details t USING(trip_id)
        CROSS JOIN LATERAL crew_schedule(
            c.crew_id,
            (t.planned_departure AT TIME ZONE 'UTC')::date,
            (t.planned_departure AT TIME ZONE 'UTC')::date
        ) x
        WHERE x.trip_id = t.trip_id
    )
    $q$);


-- Test 73: Check invalid flight status change

SELECT pg_temp.reject_test('Illegal flight status',
    $q$
    SELECT update_flight_status(trip_id, 'Arrived')
    FROM fixture
    $q$, 'Illegal status change');


-- Check valid flight status change

SELECT pg_temp.check_test('Delay flight',
    $q$
    SELECT (update_flight_status(trip_id, 'Delayed')).status
        = 'Delayed'
    FROM fixture
    $q$);


-- Check trip load

SELECT pg_temp.check_test('Trip load totals',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM v_trip_load l
        WHERE seats_sold <> (
            SELECT count(*)
            FROM tickets t
            WHERE t.trip_id = l.trip_id
                AND t.status = 'ACTIVE'
        )
        OR seats_sold > total_seats
    )
    $q$);


-- Check flight status board time window

SELECT pg_temp.check_test('Status board time window',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM v_flight_status_board
        WHERE planned_departure NOT BETWEEN
            now() - interval '3 hours'
            AND now() + interval '24 hours'
    )
    $q$);


-- Check revenue materialized view

SELECT pg_temp.check_test('Monthly revenue view exists',
    $q$
    SELECT EXISTS (
        SELECT 1
        FROM pg_matviews
        WHERE schemaname = 'public'
            AND matviewname = 'mv_monthly_route_revenue'
    )
    $q$);


-- Check for overlapping crew assignments

SELECT pg_temp.check_test('No crew schedule overlap',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM flight_crew a
        JOIN flight_crew b
            ON a.crew_id = b.crew_id
            AND a.trip_id < b.trip_id
        JOIN flight_trip_details ta
            ON ta.trip_id = a.trip_id
        JOIN flight_trip_details tb
            ON tb.trip_id = b.trip_id
        WHERE ta.status <> 'Cancelled'
            AND tb.status <> 'Cancelled'
            AND ta.planned_departure - crew_rest_gap()
                < tb.planned_arrival
            AND tb.planned_departure
                < ta.planned_arrival + crew_rest_gap()
    )
    $q$);


-- Check for overlapping aircraft assignments

SELECT pg_temp.check_test('No aircraft schedule overlap',
    $q$
    SELECT NOT EXISTS (
        SELECT 1
        FROM flight_trip_details a
        JOIN flight_trip_details b
            ON a.aircraft_id = b.aircraft_id
            AND a.trip_id < b.trip_id
        WHERE a.status <> 'Cancelled'
            AND b.status <> 'Cancelled'
            AND a.planned_departure - aircraft_turnaround()
                < b.planned_arrival
            AND b.planned_departure
                < a.planned_arrival + aircraft_turnaround()
    )
    $q$);


-- Verify revenue matches active ticket sales

SELECT pg_temp.check_test('Revenue matches active tickets',
    $q$
    SELECT (
        SELECT coalesce(sum(ticket_revenue), 0)
        FROM v_trip_load
    ) = (
        SELECT coalesce(sum(k.fare), 0)
        FROM tickets k
        JOIN flight_trip_details t USING(trip_id)
        WHERE k.status = 'ACTIVE'
            AND t.status <> 'Cancelled'
    )
    $q$);


-- =========================================================
-- Database Role and Permission Tests
-- =========================================================

-- Reader can view flight data

SELECT pg_temp.check_test('Reader can select',
    $q$
    SELECT has_table_privilege(
        'app_reader', 'flights', 'SELECT'
    )
    $q$);


-- Reader cannot create bookings

SELECT pg_temp.check_test('Reader cannot insert booking',
    $q$
    SELECT NOT has_table_privilege(
        'app_reader', 'bookings', 'INSERT'
    )
    $q$);


-- Operator can create reservations

SELECT pg_temp.check_test('Operator can reserve',
    $q$
    SELECT has_table_privilege(
        'app_operator', 'bookings', 'INSERT'
    )
    AND has_table_privilege(
        'app_operator', 'tickets', 'INSERT'
    )
    AND has_table_privilege(
        'app_operator', 'payments', 'INSERT'
    )
    AND has_sequence_privilege(
        'app_operator', 'bookings_booking_id_seq', 'USAGE'
    )
    $q$);


-- Operator cannot delete flights

SELECT pg_temp.check_test('Operator cannot delete flights',
    $q$
    SELECT NOT has_table_privilege(
        'app_operator', 'flights', 'DELETE'
    )
    $q$);


-- Both operator accounts inherit permissions

SELECT pg_temp.check_test('Operator logins inherit role',
    $q$
    SELECT pg_has_role(
        'airline_operator1', 'app_operator', 'USAGE'
    )
    AND pg_has_role(
        'airline_operator2', 'app_operator', 'USAGE'
    )
    $q$);


-- =========================================================
-- Test Results
-- =========================================================

\echo === Test Results ===

SELECT
    id,
    test_name,
    CASE
        WHEN passed THEN 'PASS'
        ELSE 'FAIL'
    END AS result,
    detail
FROM test_results
ORDER BY id;


-- Display total, passed and failed tests

SELECT
    count(*) AS total,
    count(*) FILTER (WHERE passed) AS passed,
    count(*) FILTER (WHERE NOT passed) AS failed
FROM test_results;


-- Check whether all tests passed

SELECT count(*) FILTER (WHERE NOT passed) = 0
    AS all_passed
FROM test_results \gset


-- Undo changes made during testing

ROLLBACK;


\if :all_passed
    \echo ALL TESTS PASSED
\else
    \echo SOME TESTS FAILED - see results above
    DO $$
    BEGIN
        RAISE EXCEPTION 'Airline test suite failed';
    END $$;
\endif