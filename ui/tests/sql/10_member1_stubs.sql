-- TEST STAND-INS for Member 1's functions/views (operations.txt, section 1).
-- Same names and argument lists as the document; the column lists follow what the document says
-- each one returns. Replace by the real ones in your own database - the UI only calls them.

CREATE OR REPLACE FUNCTION departure_on_date(p_flight TEXT, p_date DATE) RETURNS TIMESTAMPTZ
LANGUAGE sql STABLE AS $$
    SELECT ((p_date + (f.scheduled_departure_time AT TIME ZONE ap.timezone)::time) AT TIME ZONE ap.timezone)
    FROM flights f JOIN routes r USING (route_id) JOIN airports ap ON ap.airport_code = r.departure_airport_code
    WHERE f.flight_number = upper(p_flight)
$$;

CREATE OR REPLACE FUNCTION route_text(p_route INT) RETURNS TEXT LANGUAGE sql STABLE AS $$
    SELECT r.departure_airport_code
           || COALESCE((SELECT ' -> ' || string_agg(s.airport_code, ' -> ' ORDER BY s.stop_order)
                        FROM route_stops s WHERE s.route_id = r.route_id), '')
           || ' -> ' || r.arrival_airport_code
    FROM routes r WHERE r.route_id = p_route
$$;

CREATE OR REPLACE VIEW v_flight_details AS
SELECT f.flight_number, al.name AS airline, r.route_id, ac.aircraft_id,
       r.departure_airport_code AS origin, r.arrival_airport_code AS destination,
       o.city AS origin_city, d.city AS destination_city,
       (SELECT count(*) FROM route_stops s WHERE s.route_id = r.route_id) AS stops,
       (SELECT string_agg(s.airport_code, ', ' ORDER BY s.stop_order) FROM route_stops s WHERE s.route_id = r.route_id) AS via,
       r.distance_miles,
       f.scheduled_departure_time, f.scheduled_arrival_time,
       (f.scheduled_departure_time AT TIME ZONE o.timezone) AS departs_local,
       (f.scheduled_arrival_time   AT TIME ZONE d.timezone) AS arrives_local,
       (f.scheduled_arrival_time - f.scheduled_departure_time) AS flight_time,
       ac.model AS aircraft_model, ac.registration_no AS tail_number,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'FIRST') AS first_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'BUSINESS') AS business_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'PREMIUM_ECONOMY') AS premium_economy_seats,
       (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id AND s.class = 'ECONOMY') AS economy_seats
FROM flights f
JOIN airlines al ON al.airline_id = f.airline_id
JOIN routes r ON r.route_id = f.route_id
JOIN aircraft ac ON ac.aircraft_id = f.aircraft_id
JOIN airports o ON o.airport_code = r.departure_airport_code
JOIN airports d ON d.airport_code = r.arrival_airport_code;

CREATE OR REPLACE FUNCTION search_flights(p_from TEXT, p_to TEXT)
RETURNS TABLE (flight_number VARCHAR, airline VARCHAR, stops BIGINT, via TEXT, full_route TEXT,
               departs_local TIMESTAMP, aircraft_model VARCHAR, route_id INT)
LANGUAGE sql STABLE AS $$
    SELECT v.flight_number, v.airline, v.stops, v.via, route_text(v.route_id), v.departs_local, v.aircraft_model, v.route_id
    FROM v_flight_details v WHERE v.origin = upper(p_from) AND v.destination = upper(p_to)
    ORDER BY v.departs_local::time
$$;

CREATE OR REPLACE FUNCTION route_points(p_route INT)
RETURNS TABLE (stop_order INT, airport_code CHAR, point_type TEXT, layover_minutes INT, leg_miles INT, total_miles INT)
LANGUAGE sql STABLE AS $$
    SELECT 0, r.departure_airport_code, 'ORIGIN', 0, 0, 0 FROM routes r WHERE r.route_id = p_route
    UNION ALL
    SELECT s.stop_order, s.airport_code, s.stop_type, s.layover_minutes, 0, 0 FROM route_stops s WHERE s.route_id = p_route
    UNION ALL
    SELECT 99, r.arrival_airport_code, 'DESTINATION', 0, r.distance_miles, r.distance_miles FROM routes r WHERE r.route_id = p_route
    ORDER BY 1
$$;

CREATE OR REPLACE FUNCTION flight_timeline(p_flight TEXT, p_date DATE)
RETURNS TABLE (airport_code CHAR, arrive_time TIMESTAMPTZ, depart_time TIMESTAMPTZ, arrive_local TIMESTAMP, depart_local TIMESTAMP)
LANGUAGE sql STABLE AS $$
    SELECT o.airport_code, NULL::timestamptz, departure_on_date(f.flight_number, p_date), NULL::timestamp,
           departure_on_date(f.flight_number, p_date) AT TIME ZONE o.timezone
    FROM flights f JOIN routes r USING (route_id) JOIN airports o ON o.airport_code = r.departure_airport_code
    WHERE f.flight_number = upper(p_flight)
    UNION ALL
    SELECT d.airport_code, departure_on_date(f.flight_number, p_date) + (f.scheduled_arrival_time - f.scheduled_departure_time),
           NULL, (departure_on_date(f.flight_number, p_date) + (f.scheduled_arrival_time - f.scheduled_departure_time)) AT TIME ZONE d.timezone, NULL
    FROM flights f JOIN routes r USING (route_id) JOIN airports d ON d.airport_code = r.arrival_airport_code
    WHERE f.flight_number = upper(p_flight)
$$;

CREATE OR REPLACE FUNCTION departures_board(p_airport TEXT, p_date DATE)
RETURNS TABLE (depart_time TIMESTAMPTZ, depart_local TIMESTAMP, flight_number VARCHAR, airline VARCHAR,
               destination CHAR, destination_city VARCHAR, aircraft_model VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT departure_on_date(v.flight_number, p_date), departure_on_date(v.flight_number, p_date) AT TIME ZONE o.timezone,
           v.flight_number, v.airline, v.destination, v.destination_city, v.aircraft_model
    FROM v_flight_details v JOIN airports o ON o.airport_code = v.origin
    WHERE v.origin = upper(p_airport) ORDER BY 1
$$;

CREATE OR REPLACE FUNCTION aircraft_seat_config(p_aircraft INT)
RETURNS TABLE (class VARCHAR, first_row INT, last_row INT, seats_per_row BIGINT, seats BIGINT)
LANGUAGE sql STABLE AS $$
    SELECT s.class, min(substring(seat_number from '^[0-9]+')::int), max(substring(seat_number from '^[0-9]+')::int),
           count(DISTINCT right(seat_number, 1)), count(*)
    FROM seats s WHERE s.aircraft_id = p_aircraft GROUP BY s.class ORDER BY 2
$$;

CREATE OR REPLACE FUNCTION seat_map(p_flight TEXT, p_date DATE)
RETURNS TABLE (trip_id INT, seat_id INT, seat_number VARCHAR, seat_row INT, seat_letter TEXT, class VARCHAR, available BOOLEAN)
LANGUAGE sql STABLE AS $$
    SELECT t.trip_id, s.seat_id, s.seat_number, substring(s.seat_number from '^[0-9]+')::int, right(s.seat_number, 1), s.class,
           NOT EXISTS (SELECT 1 FROM tickets k WHERE k.trip_id = t.trip_id AND k.seat_id = s.seat_id AND k.status = 'ACTIVE')
    FROM flight_trip_details t JOIN seats s ON s.aircraft_id = t.aircraft_id
    WHERE t.flight_number = upper(p_flight) AND t.trip_date = p_date
    ORDER BY 4, 5
$$;

CREATE OR REPLACE FUNCTION seat_map_grid(p_flight TEXT, p_date DATE)
RETURNS TABLE (seat_row INT, class VARCHAR, seats TEXT)
LANGUAGE sql STABLE AS $$
    SELECT m.seat_row, min(m.class)::varchar, string_agg(CASE WHEN m.available THEN m.seat_letter ELSE 'x' END, ' ' ORDER BY m.seat_letter)
    FROM seat_map(p_flight, p_date) m GROUP BY m.seat_row ORDER BY 1
$$;

CREATE OR REPLACE FUNCTION seat_availability(p_flight TEXT, p_date DATE)
RETURNS TABLE (class VARCHAR, total BIGINT, taken BIGINT, open BIGINT, percent_full NUMERIC)
LANGUAGE sql STABLE AS $$
    SELECT m.class, count(*), count(*) FILTER (WHERE NOT m.available), count(*) FILTER (WHERE m.available),
           round(100.0 * count(*) FILTER (WHERE NOT m.available) / count(*), 1)
    FROM seat_map(p_flight, p_date) m GROUP BY m.class
    ORDER BY CASE m.class WHEN 'FIRST' THEN 1 WHEN 'BUSINESS' THEN 2 WHEN 'PREMIUM_ECONOMY' THEN 3 ELSE 4 END
$$;

CREATE OR REPLACE FUNCTION search_flights_on_date(p_from TEXT, p_to TEXT, p_date DATE, p_class TEXT DEFAULT NULL)
RETURNS TABLE (flight_number VARCHAR, airline VARCHAR, stops BIGINT, full_route TEXT, planned_departure TIMESTAMPTZ,
               departs_local TIMESTAMP, trip_id INT, status VARCHAR, base_fare NUMERIC, total_seats INT, open_seats BIGINT)
LANGUAGE sql STABLE AS $$
    SELECT v.flight_number, v.airline, v.stops, route_text(v.route_id), t.planned_departure,
           t.planned_departure AT TIME ZONE o.timezone, t.trip_id, t.status, t.base_fare, ac.total_seats,
           (SELECT count(*) FROM seat_map(v.flight_number, p_date) m
            WHERE m.available AND (p_class IS NULL OR m.class = upper(p_class)))
    FROM v_flight_details v
    JOIN flight_trip_details t ON t.flight_number = v.flight_number AND t.trip_date = p_date
    JOIN aircraft ac ON ac.aircraft_id = t.aircraft_id
    JOIN airports o ON o.airport_code = v.origin
    WHERE v.origin = upper(p_from) AND v.destination = upper(p_to)
    ORDER BY t.planned_departure
$$;

CREATE OR REPLACE VIEW v_busiest_routes AS
SELECT r.departure_airport_code AS origin, r.arrival_airport_code AS destination,
       count(*) AS daily_flights, count(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM route_stops s WHERE s.route_id = r.route_id)) AS nonstop_flights,
       count(DISTINCT f.airline_id) AS airlines
FROM flights f JOIN routes r USING (route_id) GROUP BY 1, 2;

CREATE OR REPLACE VIEW v_airport_connectivity AS
SELECT a.airport_code, a.city, count(DISTINCT r.arrival_airport_code) AS destinations,
       count(f.flight_number) AS daily_departures, count(DISTINCT f.airline_id) AS airlines
FROM airports a LEFT JOIN routes r ON r.departure_airport_code = a.airport_code LEFT JOIN flights f ON f.route_id = r.route_id
GROUP BY a.airport_code, a.city;
