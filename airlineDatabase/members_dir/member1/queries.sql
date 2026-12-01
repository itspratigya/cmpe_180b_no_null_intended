CREATE OR REPLACE FUNCTION check_airport_timezone() RETURNS trigger AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_timezone_names WHERE name = NEW.timezone) THEN
        RAISE EXCEPTION 'unknown timezone % for airport %', NEW.timezone, NEW.airport_code;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER airport_timezone_check
BEFORE INSERT OR UPDATE ON airports
FOR EACH ROW EXECUTE FUNCTION check_airport_timezone();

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

CREATE TRIGGER route_stop_check
BEFORE INSERT OR UPDATE ON route_stops
FOR EACH ROW EXECUTE FUNCTION check_route_stop();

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

CREATE TRIGGER flight_number_check
BEFORE INSERT OR UPDATE ON flights
FOR EACH ROW EXECUTE FUNCTION check_flight_number();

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

CREATE TRIGGER seat_count_check
AFTER INSERT OR UPDATE ON seats
FOR EACH ROW EXECUTE FUNCTION check_seat_count();
-- my queries (member 1)
--   1. flight details
--   2. routes, stops and schedules
--   3. seat maps and seat availability
--
-- part 3 uses flight_trip_details (member 3) and tickets (member 2). I wrote those functions
-- in plpgsql so this file still runs before your tables exist.

DROP VIEW IF EXISTS v_flight_details, v_busiest_routes, v_airport_connectivity CASCADE;
DROP FUNCTION IF EXISTS search_flights_on_date(CHAR, CHAR, DATE, VARCHAR), seat_availability(TEXT, DATE),
    seat_map_grid(TEXT, DATE), seat_map(TEXT, DATE), aircraft_seat_config(INT),
    departures_board(CHAR, DATE), search_flights(CHAR, CHAR), flight_timeline(TEXT, DATE),
    route_points(INT), block_minutes(INT), is_active_ticket(TEXT) CASCADE;


CREATE OR REPLACE FUNCTION miles_between(lat1 NUMERIC, lon1 NUMERIC, lat2 NUMERIC, lon2 NUMERIC)
RETURNS INT AS $$
    SELECT round(3958.8 * 2 * asin(sqrt(
        power(sin(radians(lat2 - lat1) / 2), 2) +
        cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)
    )))::int
$$ LANGUAGE sql IMMUTABLE;

-- a ticket holds its seat unless it was cancelled or refunded.
-- if you (member 2) end up using different status names, change it here
CREATE OR REPLACE FUNCTION is_active_ticket(status TEXT) RETURNS BOOLEAN AS $$
    SELECT upper(status) = 'ACTIVE'
$$ LANGUAGE sql IMMUTABLE;

-- total minutes from departure to arrival, same formula I used in 03_generate_data:
-- distance / 500 mph + 30 min per leg + layover time
CREATE OR REPLACE FUNCTION block_minutes(p_route_id INT) RETURNS INT AS $$
    SELECT round(r.distance_miles / 500.0 * 60
                 + 30 * (1 + count(rs.stop_order))
                 + coalesce(sum(rs.layover_minutes), 0))::int
    FROM routes r
    LEFT JOIN route_stops rs ON rs.route_id = r.route_id
    WHERE r.route_id = p_route_id
    GROUP BY r.route_id, r.distance_miles
$$ LANGUAGE sql STABLE;


-- 1. FLIGHT DETAILS ----------------------------------------------------------

-- one row per flight with everything about it
-- ex: SELECT * FROM v_flight_details WHERE flight_number = 'UA500';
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
       (f.scheduled_departure_time AT TIME ZONE o.timezone)::time AS departs_local,
       (f.scheduled_arrival_time AT TIME ZONE d.timezone)::time AS arrives_local,
       block_minutes(r.route_id) * interval '1 minute' AS flight_time,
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


-- 2. ROUTES, STOPS, SCHEDULES -----------------------------------------------------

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


-- arrival and departure time at every airport for a flight on a given day
-- ex: SELECT * FROM flight_timeline('UA500', '2026-12-01');
CREATE FUNCTION flight_timeline(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (point_order INT, airport_code CHAR(3), city VARCHAR, point_type VARCHAR,
               arrive_local TIMESTAMP, depart_local TIMESTAMP, timezone VARCHAR) AS $$
    WITH f AS (
        SELECT fl.route_id,
               COALESCE((SELECT t.planned_departure FROM flight_trip_details t WHERE t.flight_number=fl.flight_number AND t.trip_date=p_date), (p_date + (fl.scheduled_departure_time AT TIME ZONE o.timezone)::time) AT TIME ZONE o.timezone) AS dep_time
        FROM flights fl
        JOIN routes r ON r.route_id = fl.route_id
        JOIN airports o ON o.airport_code = r.departure_airport_code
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
    )
    SELECT p.point_order, p.airport_code, p.city, p.point_type,
           CASE WHEN p.point_order = 0 THEN NULL
                ELSE (f.dep_time + p.arrive_min * interval '1 minute') AT TIME ZONE p.tz END,
           CASE WHEN p.point_type = 'DESTINATION' THEN NULL
                ELSE (f.dep_time + (p.arrive_min + p.layover_minutes) * interval '1 minute') AT TIME ZONE p.tz END,
           p.tz
    FROM pts p, f
    ORDER BY p.point_order;
$$ LANGUAGE sql STABLE;


-- all flights that go from p_from to p_to. this includes nonstops, one-stops, and
-- flights where you only ride part of the route (ex: SFO-LHR-FRA shows up for SFO to LHR)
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
    JOIN routes r ON r.route_id = f.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    JOIN airlines al ON al.airline_id = f.airline_id
    JOIN aircraft ac ON ac.aircraft_id = f.aircraft_id
    ORDER BY 3, 6;
$$ LANGUAGE sql STABLE;


-- departures from an airport on a date (local date at that airport).
-- includes flights that are only stopping there
-- ex: SELECT * FROM departures_board('SJC', '2026-12-01');
CREATE FUNCTION departures_board(p_airport CHAR(3), p_date DATE)
RETURNS TABLE (depart_local TIMESTAMP, flight_number VARCHAR, airline VARCHAR,
               destination CHAR(3), destination_city VARCHAR, aircraft_model VARCHAR) AS $$
    SELECT t.depart_local, f.flight_number, al.name, r.arrival_airport_code, d.city, ac.model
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
    ORDER BY t.depart_local;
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


-- 3. SEAT MAPS AND AVAILABILITY ---------------------------------------------------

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
-- ex: SELECT * FROM seat_map('AA493', current_date);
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
    FROM flight_trip_details t
    JOIN seats s ON s.aircraft_id = t.aircraft_id
    WHERE t.flight_number = upper(p_flight_number)
      AND t.trip_date = p_date
    ORDER BY 4, 5;
END;
$$ LANGUAGE plpgsql STABLE;

-- seat map as one line per row. open seats show their letter, taken seats show x
-- ex: SELECT * FROM seat_map_grid('AA493', current_date);
CREATE FUNCTION seat_map_grid(p_flight_number TEXT, p_date DATE)
RETURNS TABLE (seat_row INT, class VARCHAR, seats TEXT) AS $$
    SELECT seat_row, class,
           string_agg(CASE WHEN available THEN seat_letter ELSE 'x' END, ' ' ORDER BY seat_letter)
    FROM seat_map(p_flight_number, p_date)
    GROUP BY seat_row, class
    ORDER BY seat_row;
$$ LANGUAGE sql STABLE;

-- open seats per class for a flight on a date
-- ex: SELECT * FROM seat_availability('AA493', current_date);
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
-- p_class is optional (ex: 'BUSINESS'), leave it out to count all seats
-- ex: SELECT * FROM search_flights_on_date('SJC', 'JFK', current_date);
CREATE FUNCTION search_flights_on_date(p_from CHAR(3), p_to CHAR(3), p_date DATE,
                                       p_class VARCHAR DEFAULT NULL)
RETURNS TABLE (flight_number VARCHAR, airline VARCHAR, stops INT, full_route TEXT,
               departs_local TIME, trip_id INT, status VARCHAR, base_fare NUMERIC,
               total_seats BIGINT, open_seats BIGINT) AS $$
BEGIN
    RETURN QUERY
    SELECT sf.flight_number, sf.airline, sf.stops, sf.full_route,
           (t.planned_departure AT TIME ZONE o.timezone)::time,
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
    JOIN flight_trip_details t ON t.flight_number = sf.flight_number AND t.trip_date = p_date
    JOIN routes r ON r.route_id = sf.route_id
    JOIN airports o ON o.airport_code = r.departure_airport_code
    ORDER BY sf.stops, 5;
END;
$$ LANGUAGE plpgsql STABLE;
