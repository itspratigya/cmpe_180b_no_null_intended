-- Member 1: triggers, functions, views and queries for my tables
--   1. validation triggers
--   2. helper functions
--   3. flight details
--   4. routes, stops and schedules
--   5. seat maps and seat availability
--
-- times: everything is stored as TIMESTAMPTZ (UTC). I only convert to local time here,
-- using the airport's timezone, for the columns that end in _local.
--
-- part 5 uses flight_trip_details (member 3) and tickets (member 2). I wrote those functions
-- in plpgsql so this file still runs before your tables exist.
--
-- operations_allowed_from_UI.txt lists which of these the UI calls and what inputs they need.

DROP VIEW IF EXISTS v_flight_details, v_busiest_routes, v_airport_connectivity CASCADE;
DROP FUNCTION IF EXISTS search_flights_on_date(CHAR, CHAR, DATE, VARCHAR), seat_availability(TEXT, DATE),
    seat_map_grid(TEXT, DATE), seat_map(TEXT, DATE), aircraft_seat_config(INT),
    departures_board(CHAR, DATE), search_flights(CHAR, CHAR), flight_timeline(TEXT, DATE),
    route_points(INT), departure_on_date(TEXT, DATE), is_active_ticket(TEXT) CASCADE;


-- 1. VALIDATION TRIGGERS ---------------------------------------------------------

-- a CHECK can't look at another table, so I used a trigger to make sure the timezone exists
CREATE OR REPLACE FUNCTION check_airport_timezone() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = NEW.timezone) THEN
        RAISE EXCEPTION 'unknown timezone % for airport %', NEW.timezone, NEW.airport_code;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS airport_timezone_check ON airports;
CREATE TRIGGER airport_timezone_check
BEFORE INSERT OR UPDATE ON airports
FOR EACH ROW EXECUTE FUNCTION check_airport_timezone();


-- I added this so a stop can't be the same airport as the start or end of the route
CREATE OR REPLACE FUNCTION check_route_stop() RETURNS trigger AS $$
DECLARE
    dep CHAR(3);
    arr CHAR(3);
BEGIN
    SELECT departure_airport_code, arrival_airport_code INTO dep, arr
    FROM routes WHERE route_id = NEW.route_id;

    IF NEW.airport_code = dep OR NEW.airport_code = arr THEN
        RAISE EXCEPTION 'stop % is the origin or destination of route %', NEW.airport_code, NEW.route_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS route_stop_check ON route_stops;
CREATE TRIGGER route_stop_check
BEFORE INSERT OR UPDATE ON route_stops
FOR EACH ROW EXECUTE FUNCTION check_route_stop();


-- flight number should start with the airline's code (UA500 has to be United)
CREATE OR REPLACE FUNCTION check_flight_number() RETURNS trigger AS $$
DECLARE
    code CHAR(2);
BEGIN
    SELECT iata_code INTO code FROM airlines WHERE airline_id = NEW.airline_id;
    IF left(NEW.flight_number, 2) <> code THEN
        RAISE EXCEPTION 'flight % should start with %', NEW.flight_number, code;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS flight_number_check ON flights;
CREATE TRIGGER flight_number_check
BEFORE INSERT OR UPDATE ON flights
FOR EACH ROW EXECUTE FUNCTION check_flight_number();


-- I don't want an aircraft to end up with more seats than total_seats
CREATE OR REPLACE FUNCTION check_seat_count() RETURNS trigger AS $$
DECLARE
    max_seats INT;
    num_seats INT;
BEGIN
    -- I lock the aircraft row so two inserts at once can't both get past the check
    SELECT total_seats INTO max_seats FROM aircraft WHERE aircraft_id = NEW.aircraft_id FOR UPDATE;
    SELECT count(*) INTO num_seats FROM seats WHERE aircraft_id = NEW.aircraft_id;

    IF num_seats > max_seats THEN
        RAISE EXCEPTION 'aircraft % only has % seats', NEW.aircraft_id, max_seats;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS seat_count_check ON seats;
CREATE TRIGGER seat_count_check
AFTER INSERT OR UPDATE ON seats
FOR EACH ROW EXECUTE FUNCTION check_seat_count();


-- 2. HELPER FUNCTIONS -------------------------------------------------------------

-- distance between two lat/long points in miles (haversine formula)
CREATE OR REPLACE FUNCTION miles_between(lat1 NUMERIC, lon1 NUMERIC, lat2 NUMERIC, lon2 NUMERIC)
RETURNS INT AS $$
    SELECT round(3958.8 * 2 * asin(sqrt(
        power(sin(radians(lat2 - lat1) / 2), 2) +
        cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)
    )))::int
$$ LANGUAGE sql IMMUTABLE;

-- a ticket holds its seat unless it was cancelled or refunded.
-- if you (member 2) end up using different status names, change it here
CREATE FUNCTION is_active_ticket(status TEXT) RETURNS BOOLEAN AS $$
    SELECT upper(status) NOT IN ('CANCELLED', 'REFUNDED')
$$ LANGUAGE sql IMMUTABLE;

-- when a flight departs on a given day. p_date is the local calendar date at the
-- departure airport. the flight leaves at the same local time every day, so I take the
-- local time from the schedule and put it on p_date. returns TIMESTAMPTZ.
-- member 3: this is what planned_departure should be for a trip
--           (planned_arrival = this + v_flight_details.flight_time)
-- ex: SELECT departure_on_date('B6247', '2026-12-10');
CREATE FUNCTION departure_on_date(p_flight_number TEXT, p_date DATE) RETURNS TIMESTAMPTZ AS $$
    SELECT (p_date + (f.scheduled_departure_time AT TIME ZONE o.timezone)::time) AT TIME ZONE o.timezone
    FROM flights f
    JOIN routes r ON r.route_id = f.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    WHERE f.flight_number = upper(p_flight_number)
$$ LANGUAGE sql STABLE;


-- 3. FLIGHT DETAILS ---------------------------------------------------------------

-- one row per flight with everything about it.
-- scheduled_departure_time / scheduled_arrival_time are the stored TIMESTAMPTZ values,
-- departs_local / arrives_local are the same times shown in each airport's timezone
-- ex: SELECT * FROM v_flight_details WHERE flight_number = 'B6247';
CREATE VIEW v_flight_details AS
SELECT f.flight_number,
       al.name AS airline,
       r.route_id,
       r.departure_airport_code AS origin,
       o.city AS origin_city,
       r.arrival_airport_code AS destination,
       d.city AS destination_city,
       (SELECT count(*) FROM route_stops rs WHERE rs.route_id = r.route_id) AS num_stops,
       (SELECT string_agg(rs.airport_code, ', ' ORDER BY rs.stop_order)
        FROM route_stops rs WHERE rs.route_id = r.route_id) AS stops,
       r.distance_miles,
       f.scheduled_departure_time,
       f.scheduled_arrival_time,
       (f.scheduled_departure_time AT TIME ZONE o.timezone)::time AS departs_local,
       (f.scheduled_arrival_time AT TIME ZONE d.timezone)::time AS arrives_local,
       f.scheduled_arrival_time - f.scheduled_departure_time AS flight_time,
       o.timezone AS origin_timezone,
       d.timezone AS destination_timezone,
       ac.aircraft_id,
       ac.registration_no,
       ac.model AS aircraft_model,
       ac.total_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'FIRST') AS first_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'BUSINESS') AS business_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'PREMIUM_ECONOMY') AS premium_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'ECONOMY') AS economy_seats
FROM flights f
JOIN airlines al ON al.airline_id = f.airline_id
JOIN routes r ON r.route_id = f.route_id
JOIN airports o ON o.airport_code = r.departure_airport_code
JOIN airports d ON d.airport_code = r.arrival_airport_code
JOIN aircraft ac ON ac.aircraft_id = f.aircraft_id;


-- 4. ROUTES, STOPS, SCHEDULES -----------------------------------------------------

-- all the airports on a route in order (0 = origin, then stops, then destination)
-- ex: SELECT * FROM route_points(1625);
CREATE FUNCTION route_points(p_route_id INT)
RETURNS TABLE (point_order INT, airport_code CHAR(3), city VARCHAR, point_type VARCHAR,
               layover_minutes INT, leg_miles INT, total_miles INT) AS $$
    WITH pts AS (
        SELECT 0 AS ord, departure_airport_code AS code, 'ORIGIN' AS ptype, 0 AS layover
        FROM routes WHERE route_id = p_route_id
        UNION ALL
        SELECT stop_order, airport_code, stop_type, layover_minutes
        FROM route_stops WHERE route_id = p_route_id
        UNION ALL
        SELECT 999, arrival_airport_code, 'DESTINATION', 0
        FROM routes WHERE route_id = p_route_id
    ),
    with_prev AS (
        SELECT p.*, a.city, a.latitude, a.longitude,
               lag(a.latitude) OVER (ORDER BY p.ord) AS prev_lat,
               lag(a.longitude) OVER (ORDER BY p.ord) AS prev_lon
        FROM pts p JOIN airports a ON a.airport_code = p.code
    ),
    with_legs AS (
        SELECT *, coalesce(miles_between(prev_lat, prev_lon, latitude, longitude), 0) AS leg
        FROM with_prev
    )
    SELECT (row_number() OVER (ORDER BY ord) - 1)::int, code, city, ptype, layover,
           leg, (sum(leg) OVER (ORDER BY ord))::int
    FROM with_legs
    ORDER BY ord;
$$ LANGUAGE sql STABLE;


-- arrival and departure time at every airport for a flight on a given day.
-- p_date = local date at the departure airport.
-- arrive_time/depart_time are TIMESTAMPTZ, the _local columns are for display.
-- times at the stops use the same formula as data.sql (500 mph + 30 min per leg + layover),
-- and the final arrival comes straight from the schedule
-- ex: SELECT * FROM flight_timeline('AS310', '2026-12-01');
CREATE FUNCTION flight_timeline(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (point_order INT, airport_code CHAR(3), city VARCHAR, point_type VARCHAR,
               arrive_time TIMESTAMPTZ, depart_time TIMESTAMPTZ,
               arrive_local TIMESTAMP, depart_local TIMESTAMP, timezone VARCHAR) AS $$
    WITH f AS (
        SELECT fl.route_id,
               departure_on_date(fl.flight_number, p_date) AS dep,
               fl.scheduled_arrival_time - fl.scheduled_departure_time AS duration
        FROM flights fl
        WHERE fl.flight_number = upper(p_flight_number)
    ),
    pts AS (
        -- minutes after takeoff that the plane lands at each point
        SELECT rp.*, a.timezone AS tz,
               round(sum(CASE WHEN rp.point_order = 0 THEN 0 ELSE rp.leg_miles / 500.0 * 60 + 30 END)
                         OVER (ORDER BY rp.point_order)
                     + sum(rp.layover_minutes) OVER (ORDER BY rp.point_order) - rp.layover_minutes
               ) AS arrive_min
        FROM f
        CROSS JOIN route_points(f.route_id) rp
        JOIN airports a ON a.airport_code = rp.airport_code
    ),
    timed AS (
        SELECT p.*,
               CASE WHEN p.point_order = 0 THEN NULL
                    WHEN p.point_type = 'DESTINATION' THEN f.dep + f.duration
                    ELSE f.dep + p.arrive_min * interval '1 minute' END AS arr,
               CASE WHEN p.point_type = 'DESTINATION' THEN NULL
                    WHEN p.point_order = 0 THEN f.dep
                    ELSE f.dep + (p.arrive_min + p.layover_minutes) * interval '1 minute' END AS dep
        FROM pts p, f
    )
    SELECT point_order, airport_code, city, point_type,
           arr, dep, arr AT TIME ZONE tz, dep AT TIME ZONE tz, tz
    FROM timed
    ORDER BY point_order;
$$ LANGUAGE sql STABLE;


-- all flights that go from p_from to p_to. this includes nonstops, one-stops, and
-- flights where you only ride part of the route (ex: SFO-LHR-FRA shows up for SFO to LHR).
-- departs_local is the flight's local departure time from its first airport
-- ex: SELECT * FROM search_flights('SJC', 'JFK');
CREATE FUNCTION search_flights(p_from CHAR(3), p_to CHAR(3))
RETURNS TABLE (flight_number VARCHAR, airline VARCHAR, stops INT, via TEXT,
               full_route TEXT, departs_local TIME, aircraft_model VARCHAR, route_id INT) AS $$
    WITH candidate_routes AS (
        -- routes that start at p_from or stop there
        SELECT r.route_id FROM routes r WHERE r.departure_airport_code = upper(p_from)
        UNION
        SELECT rs.route_id FROM route_stops rs WHERE rs.airport_code = upper(p_from)
    ),
    pts AS (
        SELECT c.route_id, rp.point_order, rp.airport_code
        FROM candidate_routes c CROSS JOIN route_points(c.route_id) rp
    ),
    matches AS (
        -- p_from has to come before p_to on the route
        SELECT a.route_id, a.point_order AS board, b.point_order AS get_off
        FROM pts a
        JOIN pts b ON b.route_id = a.route_id AND b.point_order > a.point_order
        WHERE a.airport_code = upper(p_from) AND b.airport_code = upper(p_to)
    )
    SELECT f.flight_number,
           al.name,
           m.get_off - m.board - 1,
           (SELECT string_agg(p.airport_code, ', ' ORDER BY p.point_order) FROM pts p
            WHERE p.route_id = m.route_id AND p.point_order > m.board AND p.point_order < m.get_off),
           (SELECT string_agg(p.airport_code, '-' ORDER BY p.point_order) FROM pts p
            WHERE p.route_id = m.route_id),
           (f.scheduled_departure_time AT TIME ZONE o.timezone)::time,
           ac.model,
           m.route_id
    FROM matches m
    JOIN flights f ON f.route_id = m.route_id
    JOIN routes r ON r.route_id = m.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    JOIN airlines al ON al.airline_id = f.airline_id
    JOIN aircraft ac ON ac.aircraft_id = f.aircraft_id
    ORDER BY 3, 6;
$$ LANGUAGE sql STABLE;


-- departures from an airport on a date (local date at that airport).
-- includes flights that are only stopping there
-- ex: SELECT * FROM departures_board('SJC', '2026-12-01');
CREATE FUNCTION departures_board(p_airport CHAR(3), p_date DATE)
RETURNS TABLE (depart_time TIMESTAMPTZ, depart_local TIMESTAMP, flight_number VARCHAR, airline VARCHAR,
               destination CHAR(3), destination_city VARCHAR, aircraft_model VARCHAR) AS $$
    SELECT t.depart_time, t.depart_local, f.flight_number, al.name, r.arrival_airport_code, d.city, ac.model
    FROM flights f
    JOIN routes r ON r.route_id = f.route_id
    JOIN airlines al ON al.airline_id = f.airline_id
    JOIN aircraft ac ON ac.aircraft_id = f.aircraft_id
    JOIN airports d ON d.airport_code = r.arrival_airport_code
    -- a flight passing through might have left its origin the day before
    CROSS JOIN (VALUES (p_date - 1), (p_date)) start_day(day)
    CROSS JOIN flight_timeline(f.flight_number, start_day.day) t
    WHERE (r.departure_airport_code = upper(p_airport)
           OR r.route_id IN (SELECT route_id FROM route_stops WHERE airport_code = upper(p_airport)))
      AND t.airport_code = upper(p_airport)
      AND t.depart_local::date = p_date
    ORDER BY t.depart_time;
$$ LANGUAGE sql STABLE;


-- city pairs with the most daily flights
CREATE VIEW v_busiest_routes AS
SELECT r.departure_airport_code AS origin,
       r.arrival_airport_code AS destination,
       count(*) AS daily_flights,
       count(*) FILTER (WHERE rs.route_id IS NULL) AS nonstop_flights,
       count(DISTINCT f.airline_id) AS num_airlines
FROM routes r
JOIN flights f ON f.route_id = r.route_id
LEFT JOIN (SELECT DISTINCT route_id FROM route_stops) rs ON rs.route_id = r.route_id
GROUP BY r.departure_airport_code, r.arrival_airport_code;

-- number of destinations and daily departures for each airport
CREATE VIEW v_airport_connectivity AS
SELECT a.airport_code, a.city,
       count(DISTINCT r.arrival_airport_code) AS destinations,
       count(f.flight_number) AS daily_departures,
       count(DISTINCT f.airline_id) AS num_airlines
FROM airports a
LEFT JOIN routes r ON r.departure_airport_code = a.airport_code
LEFT JOIN flights f ON f.route_id = r.route_id
GROUP BY a.airport_code, a.city;


-- 5. SEAT MAPS AND AVAILABILITY ---------------------------------------------------
-- these find the trip by flight number + planned_departure falling on p_date
-- (local date at the departure airport), so they work with planned_departure as TIMESTAMPTZ

-- cabin layout of a plane (doesn't need any bookings)
-- ex: SELECT * FROM aircraft_seat_config(1);
CREATE FUNCTION aircraft_seat_config(p_aircraft_id INT)
RETURNS TABLE (class VARCHAR, first_row INT, last_row INT, seats_per_row BIGINT, num_seats BIGINT) AS $$
    SELECT class,
           min(substring(seat_number FROM '[0-9]+')::int),
           max(substring(seat_number FROM '[0-9]+')::int),
           count(DISTINCT right(seat_number, 1)),
           count(*)
    FROM seats
    WHERE aircraft_id = p_aircraft_id
    GROUP BY class
    ORDER BY 2;
$$ LANGUAGE sql STABLE;

-- every seat for a flight on a date and whether it's taken.
-- I use the trip's aircraft_id, not the flight's, in case the plane got swapped
-- ex: SELECT * FROM seat_map('B6247', current_date);
CREATE FUNCTION seat_map(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (trip_id INT, seat_id INT, seat_number VARCHAR, seat_row INT, seat_letter TEXT,
               class VARCHAR, available BOOLEAN) AS $$
BEGIN
    RETURN QUERY
    SELECT t.trip_id, s.seat_id, s.seat_number,
           substring(s.seat_number FROM '[0-9]+')::int,
           right(s.seat_number, 1),
           s.class,
           NOT EXISTS (SELECT 1 FROM tickets tk
                       WHERE tk.trip_id = t.trip_id
                         AND tk.seat_id = s.seat_id
                         AND is_active_ticket(tk.status))
    FROM flights f
    JOIN routes r ON r.route_id = f.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    JOIN flight_trip_details t ON t.flight_number = f.flight_number
    JOIN seats s ON s.aircraft_id = t.aircraft_id
    WHERE f.flight_number = upper(p_flight_number)
      AND t.planned_departure >= p_date::timestamp AT TIME ZONE o.timezone
      AND t.planned_departure < (p_date + 1)::timestamp AT TIME ZONE o.timezone
    ORDER BY 4, 5;
END;
$$ LANGUAGE plpgsql STABLE;

-- seat map as one line per row. open seats show their letter, taken seats show x
-- ex: SELECT * FROM seat_map_grid('B6247', current_date);
CREATE FUNCTION seat_map_grid(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (seat_row INT, class VARCHAR, seats TEXT) AS $$
    SELECT seat_row, class,
           string_agg(CASE WHEN available THEN seat_letter ELSE 'x' END, ' ' ORDER BY seat_letter)
    FROM seat_map(p_flight_number, p_date)
    GROUP BY seat_row, class
    ORDER BY seat_row;
$$ LANGUAGE sql STABLE;

-- open seats per class for a flight on a date
-- ex: SELECT * FROM seat_availability('B6247', current_date);
CREATE FUNCTION seat_availability(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (class VARCHAR, total BIGINT, taken BIGINT, open BIGINT, percent_full NUMERIC) AS $$
    SELECT class,
           count(*),
           count(*) FILTER (WHERE NOT available),
           count(*) FILTER (WHERE available),
           round(100.0 * count(*) FILTER (WHERE NOT available) / count(*), 1)
    FROM seat_map(p_flight_number, p_date)
    GROUP BY class
    ORDER BY min(seat_row);
$$ LANGUAGE sql STABLE;

-- main search: flights between two airports on a date with fare and open seats.
-- p_date = local date at the departure airport. p_class is optional (ex: 'BUSINESS'),
-- leave it out to count all seats
-- ex: SELECT * FROM search_flights_on_date('SJC', 'JFK', current_date);
CREATE FUNCTION search_flights_on_date(p_from CHAR(3), p_to CHAR(3), p_date DATE,
                                       p_class VARCHAR DEFAULT NULL)
RETURNS TABLE (flight_number VARCHAR, airline VARCHAR, stops INT, full_route TEXT,
               planned_departure TIMESTAMPTZ, departs_local TIMESTAMP, trip_id INT,
               status VARCHAR, base_fare NUMERIC, total_seats BIGINT, open_seats BIGINT) AS $$
BEGIN
    RETURN QUERY
    SELECT sf.flight_number, sf.airline, sf.stops, sf.full_route,
           t.planned_departure,
           t.planned_departure AT TIME ZONE o.timezone,
           t.trip_id, t.status::varchar, t.base_fare::numeric,
           (SELECT count(*) FROM seats s
            WHERE s.aircraft_id = t.aircraft_id
              AND (p_class IS NULL OR s.class = upper(p_class))),
           (SELECT count(*) FROM seats s
            WHERE s.aircraft_id = t.aircraft_id
              AND (p_class IS NULL OR s.class = upper(p_class))
              AND NOT EXISTS (SELECT 1 FROM tickets tk
                              WHERE tk.trip_id = t.trip_id
                                AND tk.seat_id = s.seat_id
                                AND is_active_ticket(tk.status)))
    FROM search_flights(p_from, p_to) sf
    JOIN routes r ON r.route_id = sf.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    JOIN flight_trip_details t ON t.flight_number = sf.flight_number
     AND t.planned_departure >= p_date::timestamp AT TIME ZONE o.timezone
     AND t.planned_departure < (p_date + 1)::timestamp AT TIME ZONE o.timezone
    ORDER BY sf.stops, t.planned_departure;
END;
$$ LANGUAGE plpgsql STABLE;




-- ---------------------------------------------------------------------
-- 1. Constants (Rest Gap & Aircraft Turnaround)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION crew_rest_gap() RETURNS interval
LANGUAGE sql IMMUTABLE AS $$ SELECT interval '60 minutes' $$;

CREATE OR REPLACE FUNCTION aircraft_turnaround() RETURNS interval
LANGUAGE sql IMMUTABLE AS $$ SELECT interval '30 minutes' $$;



-- ---------------------------------------------------------------------
-- 2. Trigger: Validate Crew Assignments
--    Checks: trip exists/not cancelled, crew active/same airline,
--    duty matches role/rank, and no overlapping flights + 60m rest.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_check_crew_assignment() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_trip    flight_trip_details%ROWTYPE;
    v_crew    crew%ROWTYPE;
    v_airline INT;
    v_rank    TEXT;
BEGIN
    -- Validate trip
    SELECT * INTO v_trip FROM flight_trip_details WHERE trip_id = NEW.trip_id;
    IF NOT FOUND OR v_trip.status = 'Cancelled' THEN
        RAISE EXCEPTION 'Trip % does not exist or is Cancelled', NEW.trip_id;
    END IF;

    -- Validate crew member & airline match
    SELECT * INTO v_crew FROM crew WHERE crew_id = NEW.crew_id;
    SELECT airline_id INTO v_airline FROM flights WHERE flight_number = v_trip.flight_number;
    IF NOT FOUND OR v_crew.status <> 'Active' OR v_crew.airline_id <> v_airline THEN
        RAISE EXCEPTION 'Crew % must be Active and belong to airline %', NEW.crew_id, v_airline;
    END IF;

    -- Validate duty matches role / pilot rank
    SELECT rank INTO v_rank FROM pilots WHERE crew_id = NEW.crew_id;
    IF (NEW.duty IN ('Captain', 'First Officer') AND v_rank IS DISTINCT FROM NEW.duty)
    OR (NEW.duty = 'Purser'     AND v_crew.role <> 'Purser')
    OR (NEW.duty = 'Cabin Crew' AND v_crew.role <> 'Flight Attendant') THEN
        RAISE EXCEPTION 'Crew % is not qualified for duty %', NEW.crew_id, NEW.duty;
    END IF;

    -- Prevent overlapping trips (including 60-minute rest gap)
    IF EXISTS (
        SELECT 1
        FROM flight_crew fc
        JOIN flight_trip_details o ON o.trip_id = fc.trip_id
        WHERE fc.crew_id = NEW.crew_id
          AND fc.trip_id <> NEW.trip_id
          AND o.status <> 'Cancelled'
          AND o.planned_departure - crew_rest_gap() < v_trip.planned_arrival
          AND v_trip.planned_departure < o.planned_arrival + crew_rest_gap()
    ) THEN
        RAISE EXCEPTION 'Crew % has an overlapping trip within the rest gap', NEW.crew_id;
    END IF;

    RETURN NEW;
END $$;

CREATE TRIGGER trg_flight_crew_rules
BEFORE INSERT OR UPDATE OF trip_id, crew_id, duty ON flight_crew
FOR EACH ROW EXECUTE FUNCTION trg_check_crew_assignment();



-- ---------------------------------------------------------------------
-- 3. Trigger: Validate Trip Aircraft & Schedule Changes
--    Checks: no overlapping trips for the same aircraft (+ 30m turnaround),
--    and rescheduling doesn't create conflicts for assigned crew.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_check_trip_times() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'Cancelled' THEN
        RETURN NEW;
    END IF;

    -- Prevent double-booking the same aircraft (including 30m turnaround)
    IF EXISTS (
        SELECT 1
        FROM flight_trip_details o
        WHERE o.aircraft_id = NEW.aircraft_id
          AND o.trip_id <> NEW.trip_id
          AND o.status <> 'Cancelled'
          AND o.planned_departure - aircraft_turnaround() < NEW.planned_arrival
          AND NEW.planned_departure < o.planned_arrival + aircraft_turnaround()
    ) THEN
        RAISE EXCEPTION 'Aircraft % is already scheduled on an overlapping trip', NEW.aircraft_id;
    END IF;

    -- If rescheduling an existing trip, ensure assigned crew don't overlap
    IF TG_OP = 'UPDATE' AND EXISTS (
        SELECT 1
        FROM flight_crew fc
        JOIN flight_crew fc2 ON fc2.crew_id = fc.crew_id AND fc2.trip_id <> fc.trip_id
        JOIN flight_trip_details o ON o.trip_id = fc2.trip_id
        WHERE fc.trip_id = NEW.trip_id
          AND o.status <> 'Cancelled'
          AND o.planned_departure - crew_rest_gap() < NEW.planned_arrival
          AND NEW.planned_departure < o.planned_arrival + crew_rest_gap()
    ) THEN
        RAISE EXCEPTION 'Rescheduling trip % creates a crew overlap', NEW.trip_id;
    END IF;

    RETURN NEW;
END $$;

CREATE TRIGGER trg_trip_time_rules
BEFORE INSERT OR UPDATE OF planned_departure, planned_arrival, aircraft_id ON flight_trip_details
FOR EACH ROW EXECUTE FUNCTION trg_check_trip_times();




-- ---------------------------------------------------------------------
-- 4. View: Trip Staffing Requirements & Readiness
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_trip_staffing AS
WITH counts AS (
    SELECT t.trip_id, t.flight_number, t.planned_departure, t.status,
           LEAST(GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0), 2) AS need_cabin_crew,   -- at most 2 cabin crew per trip
           COUNT(*) FILTER (WHERE fc.duty = 'Captain')       AS have_captain,
           COUNT(*) FILTER (WHERE fc.duty = 'First Officer') AS have_first_officer,
           COUNT(*) FILTER (WHERE fc.duty = 'Purser')        AS have_purser,
           COUNT(*) FILTER (WHERE fc.duty = 'Cabin Crew')    AS have_cabin_crew
    FROM flight_trip_details t
    JOIN aircraft a ON a.aircraft_id = t.aircraft_id
    LEFT JOIN flight_crew fc ON fc.trip_id = t.trip_id
    GROUP BY t.trip_id, a.total_seats
)
SELECT *,
       1 AS need_captain,
       1 AS need_first_officer,
       1 AS need_purser,
       (have_captain >= 1 AND have_first_officer >= 1 AND have_purser >= 1
        AND have_cabin_crew >= need_cabin_crew) AS crew_complete
FROM counts;


-- ------------------------------------------------------------------------------
-- 5. View: Analytics : One row per trip: seats, seats sold, load factor, revenue
-- ------------------------------------------------------------------------------

CREATE OR REPLACE VIEW v_trip_load AS
SELECT t.trip_id, t.flight_number, t.trip_date, t.planned_departure, f.route_id, f.airline_id,
       a.total_seats,
       COUNT(tk.ticket_id) FILTER (WHERE tk.status = 'ACTIVE')                  AS seats_sold,
       ROUND(100.0 * COUNT(tk.ticket_id) FILTER (WHERE tk.status = 'ACTIVE')
                   / a.total_seats, 1)                                             AS load_factor_pct,
       COALESCE(SUM(tk.fare) FILTER (WHERE tk.status = 'ACTIVE'), 0)            AS ticket_revenue
FROM flight_trip_details t
JOIN flights  f ON f.flight_number = t.flight_number
JOIN aircraft a ON a.aircraft_id   = t.aircraft_id
LEFT JOIN tickets tk ON tk.trip_id = t.trip_id
WHERE t.status <> 'Cancelled'
GROUP BY t.trip_id, f.route_id, f.airline_id, a.total_seats;


-- -----------------------------------------------------------------------------------
-- 6. MATERIALIZED View: Monthly summary for dashboards 
--    -Only flights already flown (recognised revenue)
--    Refresh with: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_route_revenue;
-- -----------------------------------------------------------------------------------

DROP MATERIALIZED VIEW IF EXISTS mv_monthly_route_revenue;
CREATE MATERIALIZED VIEW mv_monthly_route_revenue AS
SELECT date_trunc('month', l.planned_departure)::date AS month,
       l.route_id,
       COUNT(*)                          AS trips,
       SUM(l.seats_sold)                 AS seats_sold,
       SUM(l.total_seats)                AS seats_offered,
       ROUND(100.0 * SUM(l.seats_sold) / NULLIF(SUM(l.total_seats), 0), 1) AS load_factor_pct,
       SUM(l.ticket_revenue)             AS revenue
FROM v_trip_load l
WHERE l.planned_departure < now()
GROUP BY 1, 2;
CREATE UNIQUE INDEX ON mv_monthly_route_revenue (month, route_id);


-- ---------------------------------------------------------------------
-- 7. Operation: Update Flight Status (State Machine)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION update_flight_status(
    p_trip_id    INT,
    p_new_status TEXT,
    p_event_time TIMESTAMPTZ DEFAULT now()
) RETURNS flight_trip_details
LANGUAGE plpgsql AS $$
DECLARE
    v flight_trip_details%ROWTYPE;
BEGIN
    SELECT * INTO v FROM flight_trip_details WHERE trip_id = p_trip_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trip % does not exist', p_trip_id;
    END IF;

    -- Enforce valid status transitions
    IF NOT (
        (v.status = 'Scheduled' AND p_new_status IN ('Delayed', 'Boarding', 'Cancelled')) OR
        (v.status = 'Delayed'   AND p_new_status IN ('Boarding', 'Cancelled')) OR
        (v.status = 'Boarding'  AND p_new_status IN ('Departed', 'Delayed', 'Cancelled')) OR
        (v.status = 'Departed'  AND p_new_status = 'Arrived')
    ) THEN
        RAISE EXCEPTION 'Illegal status transition: % -> %', v.status, p_new_status;
    END IF;

    -- Require full crew before boarding
    IF p_new_status = 'Boarding' AND NOT EXISTS (
        SELECT 1 FROM v_trip_staffing WHERE trip_id = p_trip_id AND crew_complete
    ) THEN
        RAISE EXCEPTION 'Trip % cannot board without a complete crew', p_trip_id;
    END IF;

    -- Validate arrival > departure
    IF p_new_status = 'Arrived' AND p_event_time <= v.actual_departure_time THEN
        RAISE EXCEPTION 'Arrival time must be after departure time';
    END IF;

    -- Update status and timestamps
    UPDATE flight_trip_details
       SET status = p_new_status,
           actual_departure_time = CASE WHEN p_new_status = 'Departed' THEN p_event_time ELSE actual_departure_time END,
           actual_arrival_time   = CASE WHEN p_new_status = 'Arrived'  THEN p_event_time ELSE actual_arrival_time END
     WHERE trip_id = p_trip_id
    RETURNING * INTO v;

    RETURN v;
END $$;




-- ---------------------------------------------------------------------
-- 8. Operations: Assign & Unassign Crew
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION assign_crew(p_trip_id INT, p_crew_id INT, p_duty TEXT)
RETURNS flight_crew
LANGUAGE plpgsql AS $$
DECLARE
    s v_trip_staffing%ROWTYPE;
    r flight_crew%ROWTYPE;
BEGIN
    SELECT * INTO s FROM v_trip_staffing WHERE trip_id = p_trip_id;
    IF NOT FOUND OR s.status NOT IN ('Scheduled', 'Delayed', 'Boarding') THEN
        RAISE EXCEPTION 'Trip % is not open for crew assignment', p_trip_id;
    END IF;

    IF (p_duty = 'Captain'       AND s.have_captain       >= s.need_captain)
    OR (p_duty = 'First Officer' AND s.have_first_officer >= s.need_first_officer)
    OR (p_duty = 'Purser'        AND s.have_purser        >= s.need_purser)
    OR (p_duty = 'Cabin Crew'    AND s.have_cabin_crew    >= s.need_cabin_crew) THEN
        RAISE EXCEPTION 'Trip % already has enough crew for %', p_trip_id, p_duty;
    END IF;

    INSERT INTO flight_crew (trip_id, crew_id, duty)
    VALUES (p_trip_id, p_crew_id, p_duty)
    RETURNING * INTO r;

    RETURN r;
END $$;

CREATE OR REPLACE FUNCTION unassign_crew(p_trip_id INT, p_crew_id INT) RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
    DELETE FROM flight_crew fc
    USING flight_trip_details t
    WHERE fc.trip_id = t.trip_id
      AND fc.trip_id = p_trip_id
      AND fc.crew_id = p_crew_id
      AND t.status IN ('Scheduled', 'Delayed', 'Boarding');

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Cannot unassign crew % from trip % (not assigned or trip closed)', p_crew_id, p_trip_id;
    END IF;
END $$;




-- ---------------------------------------------------------------------
-- 9. Lookups & Departure Board
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trip_roster(p_trip_id INT)
RETURNS TABLE (duty VARCHAR, crew_id INT, name VARCHAR, role VARCHAR, pilot_rank VARCHAR, license_no VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT fc.duty, c.crew_id, c.name, c.role, p.rank, p.license_no
    FROM flight_crew fc
    JOIN crew c ON c.crew_id = fc.crew_id
    LEFT JOIN pilots p ON p.crew_id = c.crew_id
    WHERE fc.trip_id = p_trip_id
    ORDER BY array_position(ARRAY['Captain', 'First Officer', 'Purser', 'Cabin Crew'], fc.duty), c.name;
$$;


CREATE OR REPLACE FUNCTION crew_schedule(p_crew_id INT, p_from TIMESTAMPTZ, p_to TIMESTAMPTZ)
RETURNS TABLE (trip_id INT, flight_number VARCHAR, route TEXT,
               planned_departure TIMESTAMPTZ, planned_arrival TIMESTAMPTZ, status VARCHAR, duty VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT t.trip_id, t.flight_number,
           r.departure_airport_code || ' -> ' || r.arrival_airport_code,
           t.planned_departure, t.planned_arrival, t.status, fc.duty
    FROM flight_crew fc
    JOIN flight_trip_details t ON t.trip_id = fc.trip_id
    JOIN flights f ON f.flight_number = t.flight_number
    JOIN routes  r ON r.route_id = f.route_id
    WHERE fc.crew_id = p_crew_id
      AND t.planned_departure >= p_from
      AND t.planned_departure <  p_to
    ORDER BY t.planned_departure;
$$;


CREATE OR REPLACE FUNCTION available_crew(p_trip_id INT, p_duty TEXT)
RETURNS TABLE (crew_id INT, name VARCHAR, pilot_rank VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT c.crew_id, c.name, p.rank
    FROM flight_trip_details t
    JOIN flights f ON f.flight_number = t.flight_number
    JOIN crew c ON c.airline_id = f.airline_id AND c.status = 'Active'
    LEFT JOIN pilots p ON p.crew_id = c.crew_id
    WHERE t.trip_id = p_trip_id
      AND CASE p_duty
            WHEN 'Captain'       THEN c.role = 'Pilot' AND p.rank = 'Captain'
            WHEN 'First Officer' THEN c.role = 'Pilot' AND p.rank = 'First Officer'
            WHEN 'Purser'        THEN c.role = 'Purser'
            WHEN 'Cabin Crew'    THEN c.role = 'Flight Attendant'
            ELSE FALSE
          END
      AND NOT EXISTS (
            SELECT 1
            FROM flight_crew fc
            JOIN flight_trip_details o ON o.trip_id = fc.trip_id
            WHERE fc.crew_id = c.crew_id
              AND o.status <> 'Cancelled'
              AND o.planned_departure - crew_rest_gap() < t.planned_arrival
              AND t.planned_departure < o.planned_arrival + crew_rest_gap()
      )
    ORDER BY c.crew_id;
$$;


CREATE OR REPLACE VIEW v_flight_status_board AS
SELECT t.trip_id, t.flight_number,
       r.departure_airport_code || ' -> ' || r.arrival_airport_code AS route,
       t.planned_departure, t.planned_arrival, t.status,
       t.actual_departure_time, t.actual_arrival_time,
       s.crew_complete
FROM flight_trip_details t
JOIN flights f ON f.flight_number = t.flight_number
JOIN routes  r ON r.route_id = f.route_id
JOIN v_trip_staffing s ON s.trip_id = t.trip_id
WHERE t.planned_departure BETWEEN now() - interval '3 hours' AND now() + interval '24 hours'
ORDER BY t.planned_departure;


CREATE FUNCTION public.cancel_booking(p_booking_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN

    UPDATE bookings
    SET status = 'CANCELLED'
    WHERE booking_id = p_booking_id
      AND status = 'CONFIRMED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found or already cancelled';
    END IF;

    UPDATE tickets
    SET status = 'CANCELLED'
    WHERE booking_id = p_booking_id;

    UPDATE payments
    SET status = 'REFUNDED'
    WHERE booking_id = p_booking_id
      AND status = 'SUCCESS';

END;
$$;

CREATE FUNCTION public.change_ticket_seat(p_ticket_id integer, p_new_seat_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN

    IF p_new_seat_id IS NULL OR p_new_seat_id <= 0 THEN
        RAISE EXCEPTION 'Invalid seat ID';
    END IF;

    UPDATE tickets t
    SET seat_id = p_new_seat_id
    FROM bookings b
    WHERE t.ticket_id = p_ticket_id
      AND t.booking_id = b.booking_id
      AND t.status = 'ACTIVE'
      AND b.status = 'CONFIRMED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active ticket not found';
    END IF;

END;
$$;

CREATE FUNCTION public.reserve_seat(p_passenger_id integer, p_trip_id integer, p_seat_id integer, p_fare numeric, p_method character varying) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    new_booking_id INT;
BEGIN

    IF p_fare IS NULL OR p_fare <= 0 THEN
        RAISE EXCEPTION 'Invalid fare';
    END IF;

    PERFORM 1 FROM flight_trip_details WHERE trip_id=p_trip_id AND status IN ('Scheduled','Delayed','Boarding') AND planned_departure>now() FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Trip is not open for booking'; END IF;

    INSERT INTO bookings (passenger_id, status)
    VALUES (p_passenger_id, 'CONFIRMED')
    RETURNING booking_id INTO new_booking_id;

    INSERT INTO tickets (
        booking_id,
        passenger_id,
        trip_id,
        seat_id,
        fare,
        status
    )
    VALUES (
        new_booking_id,
        p_passenger_id,
        p_trip_id,
        p_seat_id,
        p_fare,
        'ACTIVE'
    );

    INSERT INTO payments (
        booking_id,
        amount,
        method,
        status
    )
    VALUES (
        new_booking_id,
        p_fare,
        p_method,
        'SUCCESS'
    );

    RETURN new_booking_id;

END;
$$;
CREATE OR REPLACE FUNCTION validate_ticket_aircraft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    PERFORM 1 FROM flight_trip_details WHERE trip_id=NEW.trip_id FOR SHARE;
    IF NOT EXISTS (SELECT 1 FROM flight_trip_details t JOIN seats s ON s.aircraft_id=t.aircraft_id WHERE t.trip_id=NEW.trip_id AND s.seat_id=NEW.seat_id) THEN
        RAISE EXCEPTION 'Seat does not belong to this flight aircraft';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER trg_ticket_aircraft BEFORE INSERT OR UPDATE OF trip_id, seat_id ON tickets FOR EACH ROW EXECUTE FUNCTION validate_ticket_aircraft();
CREATE OR REPLACE FUNCTION protect_ticket_aircraft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM tickets t JOIN seats s USING(seat_id) WHERE t.trip_id=NEW.trip_id AND s.aircraft_id<>NEW.aircraft_id) THEN
        RAISE EXCEPTION 'Aircraft change conflicts with existing tickets';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER trg_protect_ticket_aircraft BEFORE UPDATE OF aircraft_id ON flight_trip_details FOR EACH ROW EXECUTE FUNCTION protect_ticket_aircraft();
CREATE OR REPLACE VIEW v_passenger_itinerary AS
SELECT p.passenger_id,p.name,b.booking_id,b.booking_date,b.status AS booking_status,t.ticket_id,t.trip_id,t.seat_id,t.fare,t.status AS ticket_status,ft.flight_number,ft.planned_departure,ft.planned_arrival,s.seat_number
FROM passengers p JOIN bookings b USING(passenger_id) JOIN tickets t ON t.booking_id=b.booking_id AND t.passenger_id=p.passenger_id JOIN flight_trip_details ft USING(trip_id) JOIN seats s USING(seat_id);