\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';
SET search_path TO public;

-- Source: member1/schema.sql
-- CMPE 180B airline project
-- Member 1 (my part): schema for airports, airlines, aircraft, routes, route_stops, flights, seats
-- I run this first since Members 2 and 3 have FKs into flights, aircraft, seats and airlines.

BEGIN;

-- I drop the old versions first so I can re-run this script
-- (CASCADE also drops your FKs to my tables, so re-run your DDL after)


CREATE TABLE airports (
    airport_code  CHAR(3) PRIMARY KEY,
    airport_name  VARCHAR(120) NOT NULL,
    city          VARCHAR(80) NOT NULL,
    country       VARCHAR(80) NOT NULL,
    timezone      VARCHAR(64) NOT NULL,   -- ex: America/Los_Angeles
    latitude      NUMERIC(9,6),           -- lat/long are only used to calculate route distance
    longitude     NUMERIC(9,6),
    CHECK (airport_code ~ '^[A-Z]{3}$'),
    CHECK (latitude BETWEEN -90 AND 90),
    CHECK (longitude BETWEEN -180 AND 180)
);

-- a CHECK can't look at another table, so I used a trigger to make sure the timezone exists



CREATE TABLE airlines (
    airline_id  SERIAL PRIMARY KEY,
    iata_code   CHAR(2) NOT NULL UNIQUE,
    name        VARCHAR(100) NOT NULL UNIQUE,
    CHECK (iata_code ~ '^[A-Z0-9]{2}$')
);


CREATE TABLE aircraft (
    aircraft_id      SERIAL PRIMARY KEY,
    airline_id       INT NOT NULL REFERENCES airlines(airline_id) ON DELETE RESTRICT,
    registration_no  VARCHAR(10) NOT NULL UNIQUE,   -- tail number
    model            VARCHAR(50) NOT NULL,
    total_seats      INT NOT NULL CHECK (total_seats BETWEEN 1 AND 900),
    -- needed so flights can reference (aircraft_id, airline_id) together
    UNIQUE (aircraft_id, airline_id)
);


-- a route is origin -> destination. any stops in between go in route_stops.
-- I didn't make (departure, arrival) unique because the same pair can have
-- a nonstop route and a one-stop route
CREATE TABLE routes (
    route_id                SERIAL PRIMARY KEY,
    departure_airport_code  CHAR(3) NOT NULL REFERENCES airports(airport_code),
    arrival_airport_code    CHAR(3) NOT NULL REFERENCES airports(airport_code),
    distance_miles          INT NOT NULL CHECK (distance_miles > 0),
    CHECK (departure_airport_code <> arrival_airport_code)
);


CREATE TABLE route_stops (
    route_id         INT NOT NULL REFERENCES routes(route_id) ON DELETE CASCADE,
    stop_order       SMALLINT NOT NULL CHECK (stop_order >= 1),
    airport_code     CHAR(3) NOT NULL REFERENCES airports(airport_code),
    stop_type        VARCHAR(12) NOT NULL DEFAULT 'LAYOVER'
                     CHECK (stop_type IN ('LAYOVER', 'TECHNICAL', 'CREW_CHANGE')),
    layover_minutes  INT NOT NULL DEFAULT 0 CHECK (layover_minutes BETWEEN 0 AND 1440),
    PRIMARY KEY (route_id, stop_order),
    UNIQUE (route_id, airport_code)   -- can't stop at the same airport twice
);

-- I added this so a stop can't be the same airport as the start or end of the route



-- flights = the regular daily schedule (ex: UA500 leaves at 22:15 every day).
-- Reference schedule instants; actual dated trips are in flight_trip_details.
CREATE TABLE flights (
    flight_number             VARCHAR(8) PRIMARY KEY,
    airline_id                INT NOT NULL REFERENCES airlines(airline_id),
    aircraft_id               INT NOT NULL,
    route_id                  INT NOT NULL REFERENCES routes(route_id),
    scheduled_departure_time  TIMESTAMPTZ NOT NULL,
    scheduled_arrival_time    TIMESTAMPTZ NOT NULL,
    -- the plane has to belong to the same airline as the flight
    FOREIGN KEY (aircraft_id, airline_id) REFERENCES aircraft(aircraft_id, airline_id),
    CHECK (scheduled_arrival_time > scheduled_departure_time),
    CHECK (flight_number ~ '^[A-Z0-9]{2}[0-9]{1,4}$')
);

-- flight number should start with the airline's code (UA500 has to be United)



CREATE TABLE seats (
    seat_id      SERIAL PRIMARY KEY,
    aircraft_id  INT NOT NULL REFERENCES aircraft(aircraft_id) ON DELETE CASCADE,
    seat_number  VARCHAR(4) NOT NULL,   -- ex: 12A
    class        VARCHAR(16) NOT NULL
                 CHECK (class IN ('FIRST', 'BUSINESS', 'PREMIUM_ECONOMY', 'ECONOMY')),
    UNIQUE (aircraft_id, seat_number),
    CHECK (seat_number ~ '^[0-9]{1,2}[A-K]$')
);

-- I don't want an aircraft to end up with more seats than total_seats


COMMIT;

CREATE TABLE aircraft_model_layout (
    model        VARCHAR(50),
    class        VARCHAR(16),
    first_row    INT,
    last_row     INT,
    seat_letters TEXT,
    max_range_mi INT,
    PRIMARY KEY (model, class)
);
-- I added indexes for the searches that get run the most
--
-- already indexed because of PK/UNIQUE: airport_code, iata_code, registration_no,
-- route_stops(route_id, stop_order), route_stops(route_id, airport_code),
-- flight_number, seats(aircraft_id, seat_number)
-- postgres doesn't index foreign keys automatically so I added some for that

-- searching flights from one airport to another
CREATE INDEX IF NOT EXISTS idx_routes_dep_arr ON routes (departure_airport_code, arrival_airport_code);
CREATE INDEX IF NOT EXISTS idx_routes_arr ON routes (arrival_airport_code);

-- finding routes that stop at an airport
CREATE INDEX IF NOT EXISTS idx_route_stops_airport ON route_stops (airport_code, route_id);

-- flights on a route sorted by time, so the schedule doesn't need a sort
CREATE INDEX IF NOT EXISTS idx_flights_route_time ON flights (route_id, scheduled_departure_time);

-- foreign keys
CREATE INDEX IF NOT EXISTS idx_flights_aircraft ON flights (aircraft_id);
CREATE INDEX IF NOT EXISTS idx_flights_airline ON flights (airline_id);
CREATE INDEX IF NOT EXISTS idx_aircraft_airline ON aircraft (airline_id);

-- seat map filtered by class
CREATE INDEX IF NOT EXISTS idx_seats_aircraft_class ON seats (aircraft_id, class);

ANALYZE routes, route_stops, flights, aircraft, seats;

-- what I'd suggest for your tables (you make these, not me):
--
-- member 3:
--   UNIQUE (flight_number, trip_date) on flight_trip_details
--   CREATE INDEX ON flight_trip_details (trip_date);
--
-- member 2:
--   CREATE INDEX ON tickets (trip_id);
--   -- only one active ticket per seat per trip, stops double booking
--   CREATE UNIQUE INDEX uq_ticket_seat_trip ON tickets (trip_id, seat_id)
--       WHERE status NOT IN ('CANCELLED', 'REFUNDED');


-- Source: member3/schema.sql
-- =====================================================================
-- 01_ddl_my_tables.sql
-- Pratigya: Flight_Trip_Details, Crew, Pilots, Flight_Crew
-- Needs Member 1's tables first: airlines, aircraft, flights.
-- =====================================================================

CREATE TABLE crew (
    crew_id    SERIAL      PRIMARY KEY,
    airline_id INT         NOT NULL REFERENCES airlines(airline_id),
    name       VARCHAR(100) NOT NULL,
    role       VARCHAR(20) NOT NULL
               CHECK (role IN ('Pilot', 'Purser', 'Flight Attendant')),
    status     VARCHAR(15) NOT NULL DEFAULT 'Active'
               CHECK (status IN ('Active', 'On Leave', 'Retired'))
);

-- A pilot IS a crew member (1-to-1, shared primary key).
-- license_no is the pilot's certification number.
CREATE TABLE pilots (
    crew_id    INT         PRIMARY KEY REFERENCES crew(crew_id) ON DELETE CASCADE,
    license_no VARCHAR(30) NOT NULL UNIQUE,
    rank       VARCHAR(15) NOT NULL CHECK (rank IN ('Captain', 'First Officer'))
);

-- One row per flight on one calendar day (an "instance" of a scheduled flight).
CREATE TABLE flight_trip_details (
    trip_id               SERIAL        PRIMARY KEY,
    flight_number         VARCHAR(10)   NOT NULL REFERENCES flights(flight_number),
    aircraft_id           INT           NOT NULL REFERENCES aircraft(aircraft_id),
    trip_date             DATE          NOT NULL,
    planned_departure     TIMESTAMPTZ   NOT NULL,
    planned_arrival       TIMESTAMPTZ   NOT NULL,
    actual_departure_time TIMESTAMPTZ,
    actual_arrival_time   TIMESTAMPTZ,
    status                VARCHAR(10)   NOT NULL DEFAULT 'Scheduled'
                          CHECK (status IN ('Scheduled','Delayed','Boarding','Departed','Arrived','Cancelled')),
    base_fare             NUMERIC(10,2) NOT NULL CHECK (base_fare >= 0),
    UNIQUE (flight_number, trip_date),
    CHECK (planned_arrival > planned_departure),
    CHECK (actual_arrival_time IS NULL OR actual_departure_time IS NULL
           OR actual_arrival_time > actual_departure_time),
    -- a trip that has not departed cannot have an actual arrival
    CHECK (actual_arrival_time IS NULL OR actual_departure_time IS NOT NULL)
);

CREATE TABLE flight_crew (
    trip_id INT         NOT NULL REFERENCES flight_trip_details(trip_id) ON DELETE CASCADE,
    crew_id INT         NOT NULL REFERENCES crew(crew_id),
    duty    VARCHAR(15) NOT NULL
            CHECK (duty IN ('Captain', 'First Officer', 'Purser', 'Cabin Crew')),
    PRIMARY KEY (trip_id, crew_id)
);

-- The PK (trip_id, crew_id) serves "who is on this trip".
-- This index serves "which trips is this person on" and the overlap trigger.
CREATE INDEX idx_flight_crew_crew ON flight_crew (crew_id);
-- Used by crew look-ups (find available crew of an airline and role).
CREATE INDEX idx_crew_airline_role ON crew (airline_id, role) WHERE status = 'Active';


CREATE INDEX idx_trips_date ON flight_trip_details(trip_date);
CREATE INDEX idx_trips_aircraft_time ON flight_trip_details(aircraft_id,planned_departure);


-- Source: member2/schema.sql
CREATE TABLE public.bookings (
    booking_id integer NOT NULL,
    passenger_id integer NOT NULL,
    booking_date TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    status character varying(20) DEFAULT 'CONFIRMED'::character varying,
    CONSTRAINT bookings_status_check CHECK (((status)::text = ANY ((ARRAY['CONFIRMED'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: bookings_booking_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.bookings_booking_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: bookings_booking_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.bookings_booking_id_seq OWNED BY public.bookings.booking_id;


--
-- Name: passengers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.passengers (
    passenger_id integer NOT NULL,
    name character varying(100) NOT NULL,
    email character varying(100) NOT NULL,
    phone character varying(20)
);


--
-- Name: passengers_passenger_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.passengers_passenger_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: passengers_passenger_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.passengers_passenger_id_seq OWNED BY public.passengers.passenger_id;


--
-- Name: payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payments (
    payment_id integer NOT NULL,
    booking_id integer NOT NULL,
    amount numeric(10,2) NOT NULL,
    method character varying(30),
    payment_date TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    status character varying(20) DEFAULT 'SUCCESS'::character varying,
    CONSTRAINT payments_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT payments_status_check CHECK (((status)::text = ANY ((ARRAY['SUCCESS'::character varying, 'REFUNDED'::character varying])::text[])))
);


--
-- Name: payments_payment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.payments_payment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: payments_payment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.payments_payment_id_seq OWNED BY public.payments.payment_id;


--
-- Name: tickets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tickets (
    ticket_id integer NOT NULL,
    booking_id integer NOT NULL,
    passenger_id integer NOT NULL,
    trip_id integer NOT NULL,
    seat_id integer NOT NULL,
    fare numeric(10,2) NOT NULL,
    status character varying(20) DEFAULT 'ACTIVE'::character varying,
    CONSTRAINT tickets_fare_check CHECK ((fare > (0)::numeric)),
    CONSTRAINT tickets_status_check CHECK (((status)::text = ANY ((ARRAY['ACTIVE'::character varying, 'CANCELLED'::character varying])::text[])))
);


--
-- Name: tickets_ticket_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tickets_ticket_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tickets_ticket_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tickets_ticket_id_seq OWNED BY public.tickets.ticket_id;


--
-- Name: bookings booking_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings ALTER COLUMN booking_id SET DEFAULT nextval('public.bookings_booking_id_seq'::regclass);


--
-- Name: passengers passenger_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passengers ALTER COLUMN passenger_id SET DEFAULT nextval('public.passengers_passenger_id_seq'::regclass);


--
-- Name: payments payment_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments ALTER COLUMN payment_id SET DEFAULT nextval('public.payments_payment_id_seq'::regclass);


--
-- Name: tickets ticket_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tickets ALTER COLUMN ticket_id SET DEFAULT nextval('public.tickets_ticket_id_seq'::regclass);


--
-- Name: bookings bookings_booking_id_passenger_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_booking_id_passenger_id_key UNIQUE (booking_id, passenger_id);


--
-- Name: bookings bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_pkey PRIMARY KEY (booking_id);


--
-- Name: passengers passengers_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passengers
    ADD CONSTRAINT passengers_email_key UNIQUE (email);


--
-- Name: passengers passengers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.passengers
    ADD CONSTRAINT passengers_pkey PRIMARY KEY (passenger_id);


--
-- Name: payments payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (payment_id);


--
-- Name: tickets tickets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tickets
    ADD CONSTRAINT tickets_pkey PRIMARY KEY (ticket_id);


--
-- Name: idx_bookings_passenger; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_bookings_passenger ON public.bookings USING btree (passenger_id);


--
-- Name: idx_payments_booking; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_payments_booking ON public.payments USING btree (booking_id);


--
-- Name: idx_tickets_booking; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tickets_booking ON public.tickets USING btree (booking_id);


--
-- Name: unique_active_seat; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX unique_active_seat ON public.tickets USING btree (trip_id, seat_id) WHERE ((status)::text = 'ACTIVE'::text);


--
-- Name: bookings bookings_passenger_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bookings
    ADD CONSTRAINT bookings_passenger_id_fkey FOREIGN KEY (passenger_id) REFERENCES public.passengers(passenger_id);


--
-- Name: payments payments_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.bookings(booking_id);


--
-- Name: tickets tickets_booking_id_passenger_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tickets
    ADD CONSTRAINT tickets_booking_id_passenger_id_fkey FOREIGN KEY (booking_id, passenger_id) REFERENCES public.bookings(booking_id, passenger_id);


--

ALTER TABLE public.tickets ADD CONSTRAINT fk_tickets_trip FOREIGN KEY (trip_id) REFERENCES public.flight_trip_details(trip_id);
ALTER TABLE public.tickets ADD CONSTRAINT fk_tickets_seat FOREIGN KEY (seat_id) REFERENCES public.seats(seat_id);
CREATE INDEX idx_tickets_trip ON public.tickets(trip_id);


-- Source: member1/queries.sql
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


-- Source: member3/queries.sql
\if :{?reports_only}
\else
  \set reports_only false
\endif
\if :reports_only
REFRESH MATERIALIZED VIEW mv_monthly_route_revenue;
-- =====================================================================
-- A. OPERATIONS LOOK-UPS
-- =====================================================================

-- A1. Flight status board (next 24 hours and last 3 hours)
SELECT * FROM v_flight_status_board LIMIT 15;

-- A2. Crew roster of one trip (pick any trip that has a crew)
SELECT * FROM trip_roster((SELECT trip_id FROM flight_crew ORDER BY trip_id DESC LIMIT 1));

-- A3. One person's schedule for the next 14 days (busiest person)
SELECT * FROM crew_schedule(
    (SELECT crew_id FROM flight_crew GROUP BY crew_id ORDER BY COUNT(*) DESC, crew_id LIMIT 1),
    current_date, current_date + 14);

-- A4. Trips in the next 14 days that are NOT fully staffed yet, with what is missing
SELECT s.trip_id, s.flight_number, s.planned_departure, s.status,
       s.need_captain - s.have_captain AS missing_captain,
       s.need_first_officer - s.have_first_officer AS missing_first_officer,
       s.need_purser - s.have_purser AS missing_purser,
       s.need_cabin_crew - s.have_cabin_crew AS missing_cabin_crew
FROM v_trip_staffing s
WHERE s.status IN ('Scheduled', 'Delayed') AND NOT s.crew_complete
  AND s.planned_departure BETWEEN now() AND now() + interval '20 days'
ORDER BY s.planned_departure
LIMIT 15;

-- A5. Crew utilisation: block hours in the last 30 days, top 10
SELECT c.crew_id, c.name, fc.duty,
       COUNT(*) AS trips,
       ROUND(SUM(EXTRACT(EPOCH FROM (t.planned_arrival - t.planned_departure))) / 3600, 1) AS block_hours
FROM flight_crew fc
JOIN crew c ON c.crew_id = fc.crew_id
JOIN flight_trip_details t ON t.trip_id = fc.trip_id
WHERE t.status = 'Arrived' AND t.planned_departure >= now() - interval '30 days'
GROUP BY c.crew_id, c.name, fc.duty
ORDER BY block_hours DESC
LIMIT 10;

-- =====================================================================
-- B. FINANCE / ANALYTICS REPORTS
-- =====================================================================

-- B1. Total revenue per route (last 30 days)
SELECT r.route_id,
       r.departure_airport_code || ' -> ' || r.arrival_airport_code AS route,
       COUNT(*)                        AS trips,
       SUM(l.seats_sold)               AS tickets_sold,
       ROUND(AVG(l.load_factor_pct), 1) AS avg_load_pct,
       SUM(l.ticket_revenue)           AS revenue,
       ROUND(SUM(l.ticket_revenue) / NULLIF(SUM(l.seats_sold), 0), 2) AS avg_fare
FROM v_trip_load l
JOIN routes r ON r.route_id = l.route_id
WHERE l.planned_departure >= now() - interval '30 days' AND l.planned_departure < now()
GROUP BY r.route_id
ORDER BY revenue DESC
LIMIT 10;

-- B2. Flight capacity percentage per trip (fullest flights yesterday)
SELECT l.trip_id, l.flight_number, l.trip_date, l.total_seats, l.seats_sold, l.load_factor_pct
FROM v_trip_load l
WHERE l.trip_date = current_date - 1
ORDER BY l.load_factor_pct DESC
LIMIT 10;

-- B3. Load-factor buckets: how many trips and how much revenue in each band
SELECT CASE WHEN load_factor_pct < 50 THEN '1) under 50%'
            WHEN load_factor_pct < 70 THEN '2) 50-69%'
            WHEN load_factor_pct < 90 THEN '3) 70-89%'
            ELSE '4) 90%+' END AS load_band,
       COUNT(*) AS trips, SUM(ticket_revenue) AS revenue,
       ROUND(AVG(ticket_revenue), 0) AS avg_revenue_per_trip
FROM v_trip_load
WHERE planned_departure >= now() - interval '30 days' AND planned_departure < now()
GROUP BY 1 ORDER BY 1;

-- B4. Monthly revenue by airline (this and last month) with subtotals and a grand total (ROLLUP)
SELECT COALESCE(al.name, '** ALL AIRLINES **') AS airline,
       COALESCE(to_char(date_trunc('month', l.planned_departure), 'YYYY-MM'), '** ALL MONTHS **') AS month,
       SUM(l.ticket_revenue) AS revenue, SUM(l.seats_sold) AS tickets
FROM v_trip_load l
JOIN airlines al ON al.airline_id = l.airline_id
WHERE l.planned_departure >= date_trunc('month', now()) - interval '1 month'
  AND l.planned_departure < now()
GROUP BY ROLLUP (al.name, date_trunc('month', l.planned_departure))
ORDER BY al.name NULLS LAST, 2;

-- B5. Top 3 routes of each month (window function)
SELECT month, route, revenue, rank
FROM (SELECT m.month,
             r.departure_airport_code || ' -> ' || r.arrival_airport_code AS route,
             m.revenue,
             RANK() OVER (PARTITION BY m.month ORDER BY m.revenue DESC) AS rank
      FROM mv_monthly_route_revenue m
      JOIN routes r ON r.route_id = m.route_id
      WHERE m.revenue > 0) x
WHERE rank <= 3
ORDER BY month DESC, rank
LIMIT 9;

-- B6. Revenue per seat-mile (yield) by route: revenue / (seats offered x distance)
SELECT r.departure_airport_code || ' -> ' || r.arrival_airport_code AS route, r.distance_miles,
       SUM(l.ticket_revenue) AS revenue,
       ROUND(100 * SUM(l.ticket_revenue) / NULLIF(SUM(l.total_seats) * r.distance_miles, 0), 2) AS cents_per_seat_mile
FROM v_trip_load l
JOIN routes r ON r.route_id = l.route_id
WHERE l.planned_departure >= now() - interval '30 days' AND l.planned_departure < now()
GROUP BY r.route_id
HAVING SUM(l.ticket_revenue) > 0
ORDER BY cents_per_seat_mile DESC
LIMIT 10;

-- B7. Revenue by seat class
SELECT s.class, COUNT(*) AS tickets, SUM(tk.fare) AS revenue, ROUND(AVG(tk.fare), 2) AS avg_fare,
       ROUND(100.0 * SUM(tk.fare) / SUM(SUM(tk.fare)) OVER (), 1) AS pct_of_revenue
FROM tickets tk
JOIN seats s ON s.seat_id = tk.seat_id
JOIN flight_trip_details t ON t.trip_id = tk.trip_id
WHERE tk.status = 'ACTIVE' AND t.planned_departure >= now() - interval '30 days' AND t.planned_departure < now()
GROUP BY s.class
ORDER BY revenue DESC;

-- B8. Booked ticket revenue (by month of FLIGHT) vs cash collected and refunds (by month of PAYMENT).
--     The two differ because people pay weeks before they fly.
WITH rev AS (
    SELECT date_trunc('month', t.planned_departure) AS m, SUM(tk.fare) AS ticket_revenue
    FROM tickets tk JOIN flight_trip_details t ON t.trip_id = tk.trip_id
    WHERE tk.status = 'ACTIVE' GROUP BY 1
), cash AS (
    SELECT date_trunc('month', payment_date) AS m,
           SUM(amount) FILTER (WHERE status = 'SUCCESS') AS cash_collected,
           SUM(amount) FILTER (WHERE status = 'REFUNDED')  AS refunded
    FROM payments GROUP BY 1
)
SELECT to_char(COALESCE(rev.m, cash.m), 'YYYY-MM') AS month,
       rev.ticket_revenue AS booked_revenue_by_flight_month, cash.cash_collected, cash.refunded
FROM rev FULL JOIN cash ON cash.m = rev.m
ORDER BY 1 DESC
LIMIT 6;

-- B9. On-time performance per route (departed within 15 minutes of plan), last 30 days
SELECT r.departure_airport_code || ' -> ' || r.arrival_airport_code AS route,
       COUNT(*) AS flights,
       ROUND(AVG(EXTRACT(EPOCH FROM (t.actual_departure_time - t.planned_departure)) / 60)::numeric, 1) AS avg_dep_delay_min,
       ROUND(100.0 * COUNT(*) FILTER (WHERE t.actual_departure_time <= t.planned_departure + interval '15 minutes')
                   / COUNT(*), 1) AS on_time_pct
FROM flight_trip_details t
JOIN flights f ON f.flight_number = t.flight_number
JOIN routes  r ON r.route_id = f.route_id
WHERE t.status = 'Arrived' AND t.planned_departure >= now() - interval '30 days'
GROUP BY r.route_id
HAVING COUNT(*) >= 10
ORDER BY on_time_pct
LIMIT 10;

-- B10. Cancellation rate and lost seats by airline
SELECT al.name AS airline, COUNT(*) AS trips,
       COUNT(*) FILTER (WHERE t.status = 'Cancelled') AS cancelled,
       ROUND(100.0 * COUNT(*) FILTER (WHERE t.status = 'Cancelled') / COUNT(*), 2) AS cancel_pct
FROM flight_trip_details t
JOIN flights f ON f.flight_number = t.flight_number
JOIN airlines al ON al.airline_id = f.airline_id
WHERE t.planned_departure < now()
GROUP BY al.name
ORDER BY cancel_pct DESC;

\else
-- =====================================================================
-- 03_functions_triggers.sql
-- Business rules (triggers), operations (functions), roster lookups.
--
--   RULES (triggers)
--     trg_flight_crew_rules   : on flight_crew
--         - no overlapping trips for one person (plus a rest gap)
--         - crew must be Active and work for the flight's airline
--         - duty must match the person's role / pilot rank
--         - cannot be put on a cancelled trip
--     trg_trip_time_rules     : on flight_trip_details
--         - the same aircraft cannot be on two overlapping trips
--         - moving a trip cannot create an overlap for crew already on it
--
--   OPERATIONS
--     update_flight_status()  real-time status updates (checked workflow)
--     assign_crew() / unassign_crew()
--     trip_roster(), crew_schedule(), available_crew()
--     v_trip_staffing, v_flight_status_board
-- =====================================================================

-- ---------------------------------------------------------------------
-- Settings in one place
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION crew_rest_gap() RETURNS interval
LANGUAGE sql IMMUTABLE AS $$ SELECT interval '60 minutes' $$;

CREATE OR REPLACE FUNCTION aircraft_turnaround() RETURNS interval
LANGUAGE sql IMMUTABLE AS $$ SELECT interval '30 minutes' $$;

-- ---------------------------------------------------------------------
-- RULE 1: checks every crew assignment
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_check_crew_assignment() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_trip     flight_trip_details%ROWTYPE;
    v_crew     crew%ROWTYPE;
    v_airline  INT;
    v_rank     TEXT;
    v_conflict INT;
BEGIN
    -- One lock per person. Two sessions assigning the SAME person at the same
    -- time take turns, so the second one sees the first one's committed row.
    PERFORM pg_advisory_xact_lock(1001, NEW.crew_id);

    -- check for valid a trip with a valid status
    SELECT * INTO v_trip FROM flight_trip_details WHERE trip_id = NEW.trip_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trip % does not exist', NEW.trip_id;
    END IF;
    IF v_trip.status = 'Cancelled' THEN
        RAISE EXCEPTION 'Trip % is cancelled, crew cannot be assigned', NEW.trip_id;
    END IF;

    -- check for a valid crew with valid status
    SELECT * INTO v_crew FROM crew WHERE crew_id = NEW.crew_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Crew member % does not exist', NEW.crew_id;
    END IF;
    IF v_crew.status <> 'Active' THEN
        RAISE EXCEPTION 'Crew member % is not Active (status: %)', NEW.crew_id, v_crew.status;
    END IF;

    -- check for same airline as the flight 
    SELECT f.airline_id INTO v_airline FROM flights f WHERE f.flight_number = v_trip.flight_number;
    IF v_crew.airline_id <> v_airline THEN
        RAISE EXCEPTION 'Crew member % works for airline %, but trip % belongs to airline %',
                        NEW.crew_id, v_crew.airline_id, NEW.trip_id, v_airline;
    END IF;

    -- duty must match the person's role (and pilot rank)
    IF NEW.duty IN ('Captain', 'First Officer') THEN
        SELECT p.rank INTO v_rank FROM pilots p WHERE p.crew_id = NEW.crew_id;
        IF v_rank IS DISTINCT FROM NEW.duty THEN
            RAISE EXCEPTION 'Crew member % is not a qualified % (pilot rank: %)',
                            NEW.crew_id, NEW.duty, COALESCE(v_rank, 'not a pilot');
        END IF;
    ELSIF NEW.duty = 'Purser' AND v_crew.role <> 'Purser' THEN
        RAISE EXCEPTION 'Crew member % is a %, not a Purser', NEW.crew_id, v_crew.role;
    ELSIF NEW.duty = 'Cabin Crew' AND v_crew.role <> 'Flight Attendant' THEN
        RAISE EXCEPTION 'Crew member % is a %, not a Flight Attendant', NEW.crew_id, v_crew.role;
    END IF;

    -- No overlap. Two trips conflict when
    --   existing.departure - gap < new.arrival   AND   new.departure < existing.arrival + gap
    SELECT o.trip_id INTO v_conflict
    FROM flight_crew fc
    JOIN flight_trip_details o ON o.trip_id = fc.trip_id
    WHERE fc.crew_id = NEW.crew_id
      AND fc.trip_id <> NEW.trip_id
      AND o.status <> 'Cancelled'
      AND o.planned_departure - crew_rest_gap() < v_trip.planned_arrival
      AND v_trip.planned_departure < o.planned_arrival + crew_rest_gap()
    LIMIT 1;

    IF v_conflict IS NOT NULL THEN
        RAISE EXCEPTION 'Crew member % already has overlapping trip % (needs a % rest gap)',
                        NEW.crew_id, v_conflict, crew_rest_gap();
    END IF;

    RETURN NEW;
END $$;

CREATE TRIGGER trg_flight_crew_rules
BEFORE INSERT OR UPDATE OF trip_id, crew_id, duty ON flight_crew
FOR EACH ROW EXECUTE FUNCTION trg_check_crew_assignment();

-- ---------------------------------------------------------------------
-- RULE 2: checks a trip's times and aircraft
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION trg_check_trip_times() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_conflict INT;
    v_crew     INT;
BEGIN
    IF NEW.status = 'Cancelled' THEN
        RETURN NEW;
    END IF;

    -- the same aircraft cannot be on two trips at once (plus a turnaround time)
    PERFORM pg_advisory_xact_lock(1002, NEW.aircraft_id);
    SELECT o.trip_id INTO v_conflict
    FROM flight_trip_details o
    WHERE o.aircraft_id = NEW.aircraft_id
      AND o.trip_id <> NEW.trip_id
      AND o.status <> 'Cancelled'
      AND o.planned_departure - aircraft_turnaround() < NEW.planned_arrival
      AND NEW.planned_departure < o.planned_arrival + aircraft_turnaround()
    LIMIT 1;
    IF v_conflict IS NOT NULL THEN
        RAISE EXCEPTION 'Aircraft % is already used by overlapping trip %', NEW.aircraft_id, v_conflict;
    END IF;

    -- moving a trip must not create an overlap for crew already assigned to it
    IF TG_OP = 'UPDATE' THEN
        PERFORM pg_advisory_xact_lock(1001, s.crew_id)
        FROM (SELECT crew_id FROM flight_crew WHERE trip_id = NEW.trip_id ORDER BY crew_id) s;

        SELECT fc.crew_id, o.trip_id INTO v_crew, v_conflict
        FROM flight_crew fc
        JOIN flight_crew fc2 ON fc2.crew_id = fc.crew_id AND fc2.trip_id <> fc.trip_id
        JOIN flight_trip_details o ON o.trip_id = fc2.trip_id
        WHERE fc.trip_id = NEW.trip_id
          AND o.status <> 'Cancelled'
          AND o.planned_departure - crew_rest_gap() < NEW.planned_arrival
          AND NEW.planned_departure < o.planned_arrival + crew_rest_gap()
        LIMIT 1;
        IF v_conflict IS NOT NULL THEN
            RAISE EXCEPTION 'New times of trip % overlap trip % for crew member %',
                            NEW.trip_id, v_conflict, v_crew;
        END IF;
    END IF;

    RETURN NEW;
END $$;

CREATE TRIGGER trg_trip_time_rules
BEFORE INSERT OR UPDATE OF planned_departure, planned_arrival, aircraft_id ON flight_trip_details
FOR EACH ROW EXECUTE FUNCTION trg_check_trip_times();

-- ---------------------------------------------------------------------
-- How many crew does each trip need?  (1 captain, 1 first officer,
-- 1 purser, and 1 flight attendant per 50 seats counting the purser)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_trip_staffing AS
SELECT t.trip_id, t.flight_number, t.planned_departure, t.status,
       1 AS need_captain, 1 AS need_first_officer, 1 AS need_purser,
       GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0) AS need_cabin_crew,
       COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Captain')       AS have_captain,
       COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'First Officer') AS have_first_officer,
       COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Purser')        AS have_purser,
       COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Cabin Crew')    AS have_cabin_crew,
       (COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Captain')       >= 1
    AND COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'First Officer') >= 1
    AND COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Purser')        >= 1
    AND COUNT(fc.crew_id) FILTER (WHERE fc.duty = 'Cabin Crew')    >= GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0)
       ) AS crew_complete
FROM flight_trip_details t
JOIN aircraft a ON a.aircraft_id = t.aircraft_id
LEFT JOIN flight_crew fc ON fc.trip_id = t.trip_id
GROUP BY t.trip_id, a.total_seats;

CREATE OR REPLACE FUNCTION trip_crew_complete(p_trip_id INT) RETURNS boolean
LANGUAGE sql STABLE AS $$
    SELECT crew_complete FROM v_trip_staffing WHERE trip_id = p_trip_id
$$;

-- ---------------------------------------------------------------------
-- OPERATION: real-time flight status update
-- Allowed moves:
--   Scheduled -> Delayed | Boarding | Cancelled
--   Delayed   -> Boarding | Cancelled
--   Boarding  -> Departed | Delayed | Cancelled
--   Departed  -> Arrived
-- Boarding needs a complete crew. Departed / Arrived write the actual times.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION update_flight_status(
    p_trip_id    INT,
    p_new_status TEXT,
    p_event_time TIMESTAMPTZ DEFAULT now()
) RETURNS flight_trip_details
LANGUAGE plpgsql AS $$
DECLARE
    v       flight_trip_details%ROWTYPE;
    v_legal BOOLEAN;
BEGIN
    -- lock the row so two dispatchers cannot update the same trip at once
    SELECT * INTO v FROM flight_trip_details WHERE trip_id = p_trip_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trip % does not exist', p_trip_id;
    END IF;

    v_legal := CASE v.status
        WHEN 'Scheduled' THEN p_new_status IN ('Delayed', 'Boarding', 'Cancelled')
        WHEN 'Delayed'   THEN p_new_status IN ('Boarding', 'Cancelled')
        WHEN 'Boarding'  THEN p_new_status IN ('Departed', 'Delayed', 'Cancelled')
        WHEN 'Departed'  THEN p_new_status IN ('Arrived')
        ELSE FALSE            -- Arrived and Cancelled are final
    END;
    IF NOT v_legal THEN
        RAISE EXCEPTION 'Illegal status change for trip %: % -> %', p_trip_id, v.status, p_new_status;
    END IF;

    IF p_new_status = 'Boarding' AND NOT COALESCE(trip_crew_complete(p_trip_id), FALSE) THEN
        RAISE EXCEPTION 'Trip % cannot start boarding: crew is not complete', p_trip_id;
    END IF;

    IF p_new_status = 'Departed' THEN
        UPDATE flight_trip_details
           SET status = 'Departed', actual_departure_time = p_event_time
         WHERE trip_id = p_trip_id RETURNING * INTO v;
    ELSIF p_new_status = 'Arrived' THEN
        IF p_event_time <= v.actual_departure_time THEN
            RAISE EXCEPTION 'Arrival time % is not after departure time %', p_event_time, v.actual_departure_time;
        END IF;
        UPDATE flight_trip_details
           SET status = 'Arrived', actual_arrival_time = p_event_time
         WHERE trip_id = p_trip_id RETURNING * INTO v;
    ELSE
        UPDATE flight_trip_details SET status = p_new_status
         WHERE trip_id = p_trip_id RETURNING * INTO v;
    END IF;

    RETURN v;
END $$;

-- ---------------------------------------------------------------------
-- OPERATION: assign / unassign crew (open trips only)
-- The trigger above enforces overlap, airline, role and status rules.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION assign_crew(p_trip_id INT, p_crew_id INT, p_duty TEXT)
RETURNS flight_crew
LANGUAGE plpgsql AS $$
DECLARE
    v_status TEXT;
    s        v_trip_staffing%ROWTYPE;
    r        flight_crew%ROWTYPE;
BEGIN
    SELECT status INTO v_status FROM flight_trip_details WHERE trip_id = p_trip_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trip % does not exist', p_trip_id;
    END IF;
    IF v_status NOT IN ('Scheduled', 'Delayed', 'Boarding') THEN
        RAISE EXCEPTION 'Cannot change crew of a trip that is %', v_status;
    END IF;

    -- do not over-staff a position
    SELECT * INTO s FROM v_trip_staffing WHERE trip_id = p_trip_id;
    IF (p_duty = 'Captain'       AND s.have_captain       >= s.need_captain)
    OR (p_duty = 'First Officer' AND s.have_first_officer >= s.need_first_officer)
    OR (p_duty = 'Purser'        AND s.have_purser        >= s.need_purser)
    OR (p_duty = 'Cabin Crew'    AND s.have_cabin_crew    >= s.need_cabin_crew) THEN
        RAISE EXCEPTION 'Trip % already has enough crew for duty %', p_trip_id, p_duty;
    END IF;

    BEGIN
        INSERT INTO flight_crew (trip_id, crew_id, duty)
        VALUES (p_trip_id, p_crew_id, p_duty)
        RETURNING * INTO r;
    EXCEPTION WHEN unique_violation THEN
        RAISE EXCEPTION 'Crew member % is already assigned to trip %', p_crew_id, p_trip_id;
    END;
    RETURN r;
END $$;

CREATE OR REPLACE FUNCTION unassign_crew(p_trip_id INT, p_crew_id INT) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE v_status TEXT;
BEGIN
    SELECT status INTO v_status FROM flight_trip_details WHERE trip_id = p_trip_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Trip % does not exist', p_trip_id;
    END IF;
    IF v_status NOT IN ('Scheduled', 'Delayed', 'Boarding') THEN
        RAISE EXCEPTION 'Cannot change crew of a trip that is %', v_status;
    END IF;
    DELETE FROM flight_crew WHERE trip_id = p_trip_id AND crew_id = p_crew_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Crew member % is not assigned to trip %', p_crew_id, p_trip_id;
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- LOOKUPS
-- ---------------------------------------------------------------------
-- Crew roster of one trip
CREATE OR REPLACE FUNCTION trip_roster(p_trip_id INT)
RETURNS TABLE (duty VARCHAR, crew_id INT, name VARCHAR, role VARCHAR, pilot_rank VARCHAR, license_no VARCHAR)
LANGUAGE sql STABLE AS $$
    SELECT fc.duty, c.crew_id, c.name, c.role, p.rank, p.license_no
    FROM flight_crew fc
    JOIN crew c ON c.crew_id = fc.crew_id
    LEFT JOIN pilots p ON p.crew_id = c.crew_id
    WHERE fc.trip_id = p_trip_id
    ORDER BY CASE fc.duty WHEN 'Captain' THEN 1 WHEN 'First Officer' THEN 2 WHEN 'Purser' THEN 3 ELSE 4 END, c.name
$$;

-- Lookup crew schedule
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


-- One person's schedule between two dates
CREATE OR REPLACE FUNCTION crew_schedule(p_crew_id INT, p_from DATE, p_to DATE)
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
      AND t.planned_departure >= (p_from::timestamp AT TIME ZONE 'UTC')
      AND t.planned_departure < ((p_to + 1)::timestamp AT TIME ZONE 'UTC')
    ORDER BY t.planned_departure
$$;

-- Who could still be put on this trip in this duty?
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
            ELSE FALSE END
      AND NOT EXISTS (
            SELECT 1
            FROM flight_crew fc
            JOIN flight_trip_details o ON o.trip_id = fc.trip_id
            WHERE fc.crew_id = c.crew_id
              AND o.status <> 'Cancelled'
              AND o.planned_departure - crew_rest_gap() < t.planned_arrival
              AND t.planned_departure < o.planned_arrival + crew_rest_gap())
    ORDER BY c.crew_id
$$;

-- Departure board: trips around "now" with route, status and crew check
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

CREATE OR REPLACE VIEW v_flight_schedule AS
SELECT f.flight_number,f.airline_id,f.aircraft_id,f.route_id,
       (f.scheduled_departure_time AT TIME ZONE a.timezone)::time AS dep_time,
       a.timezone AS origin_timezone,
       f.scheduled_arrival_time-f.scheduled_departure_time AS duration
FROM flights f JOIN routes r USING(route_id) JOIN airports a ON a.airport_code=r.departure_airport_code;
-- =====================================================================
-- 05_queries_reports.sql
-- Operations look-ups and finance / business-intelligence reports.
-- Revenue = Confirmed ticket fares.  Cash = Completed payments.
-- (Revenue is NOT computed by joining payments to tickets, because one
--  payment covers a whole booking and would be counted once per ticket.)
-- =====================================================================

-- ---------------------------------------------------------------------
-- Reusable views
-- ---------------------------------------------------------------------
-- One row per trip: seats, seats sold, load factor, revenue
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

-- Monthly summary for dashboards. Only flights already flown (recognised revenue).
-- Refresh with: REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_route_revenue;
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
CREATE UNIQUE INDEX ON mv_monthly_route_revenue (month, route_id); -- required for concurrent refresh


\endif


-- Source: member2/queries.sql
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

