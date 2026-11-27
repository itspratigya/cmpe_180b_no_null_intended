-- CMPE 180B airline project
-- Member 1 (my part): tables and indexes for airports, airlines, aircraft, routes,
-- route_stops, flights, seats
--
-- run order: schema.sql -> data.sql -> queries.sql
-- I run this before Members 2 and 3 since they have FKs into flights, aircraft, seats and airlines.
--
-- date/time convention we agreed on: every date/time column is TIMESTAMPTZ (postgres
-- stores it in UTC). to show local time I convert with the airport's timezone column
-- in the queries, never in the stored data.

BEGIN;

-- I drop the old versions first so I can re-run this script
-- (CASCADE also drops your FKs to my tables, so re-run your schema.sql after)
DROP TABLE IF EXISTS seats CASCADE;
DROP TABLE IF EXISTS flights CASCADE;
DROP TABLE IF EXISTS route_stops CASCADE;
DROP TABLE IF EXISTS routes CASCADE;
DROP TABLE IF EXISTS aircraft CASCADE;
DROP TABLE IF EXISTS airlines CASCADE;
DROP TABLE IF EXISTS airports CASCADE;


CREATE TABLE airports (
    airport_code  CHAR(3) PRIMARY KEY,
    airport_name  VARCHAR(120) NOT NULL,
    city          VARCHAR(80) NOT NULL,
    country       VARCHAR(80) NOT NULL,
    timezone      VARCHAR(64) NOT NULL,   -- ex: America/Los_Angeles. used to show local times
    latitude      NUMERIC(9,6),           -- lat/long are only used to calculate route distance
    longitude     NUMERIC(9,6),
    CHECK (airport_code ~ '^[A-Z]{3}$'),
    CHECK (latitude BETWEEN -90 AND 90),
    CHECK (longitude BETWEEN -180 AND 180)
);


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


-- flights = the regular daily schedule. scheduled_departure_time and scheduled_arrival_time
-- are the first departure and arrival, on the day the schedule starts (2026-12-01).
-- the flight repeats every day at the same LOCAL departure time (so it handles daylight
-- saving). departure_on_date() in queries.sql gives the departure for any day.
-- since these are TIMESTAMPTZ now, I can actually check that arrival is after departure.
CREATE TABLE flights (
    flight_number             VARCHAR(8) PRIMARY KEY,
    airline_id                INT NOT NULL REFERENCES airlines(airline_id),
    aircraft_id               INT NOT NULL,
    route_id                  INT NOT NULL REFERENCES routes(route_id),
    scheduled_departure_time  TIMESTAMPTZ NOT NULL,
    scheduled_arrival_time    TIMESTAMPTZ NOT NULL,
    -- the plane has to belong to the same airline as the flight
    FOREIGN KEY (aircraft_id, airline_id) REFERENCES aircraft(aircraft_id, airline_id),
    CHECK (flight_number ~ '^[A-Z0-9]{2}[0-9]{1,4}$'),
    CHECK (scheduled_arrival_time > scheduled_departure_time),
    CHECK (scheduled_arrival_time - scheduled_departure_time <= interval '30 hours')
);


CREATE TABLE seats (
    seat_id      SERIAL PRIMARY KEY,
    aircraft_id  INT NOT NULL REFERENCES aircraft(aircraft_id) ON DELETE CASCADE,
    seat_number  VARCHAR(4) NOT NULL,   -- ex: 12A
    class        VARCHAR(16) NOT NULL
                 CHECK (class IN ('FIRST', 'BUSINESS', 'PREMIUM_ECONOMY', 'ECONOMY')),
    UNIQUE (aircraft_id, seat_number),
    CHECK (seat_number ~ '^[0-9]{1,2}[A-K]$')
);



---- Crew table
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

--  crew info on a flight trip
CREATE TABLE flight_crew (
    trip_id INT         NOT NULL REFERENCES flight_trip_details(trip_id) ON DELETE CASCADE,
    crew_id INT         NOT NULL REFERENCES crew(crew_id),
    duty    VARCHAR(15) NOT NULL
            CHECK (duty IN ('Captain', 'First Officer', 'Purser', 'Cabin Crew')),
    PRIMARY KEY (trip_id, crew_id)
);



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




-- indexes ---------------------------------------------------------------------
-- already indexed because of PK/UNIQUE: airport_code, iata_code, registration_no,
-- route_stops(route_id, stop_order), route_stops(route_id, airport_code),
-- flight_number, seats(aircraft_id, seat_number)
-- postgres doesn't index foreign keys automatically so I added some for that

-- searching flights from one airport to another
CREATE INDEX idx_routes_dep_arr ON routes (departure_airport_code, arrival_airport_code);
CREATE INDEX idx_routes_arr ON routes (arrival_airport_code);

-- finding routes that stop at an airport
CREATE INDEX idx_route_stops_airport ON route_stops (airport_code, route_id);

-- flights on a route sorted by time, so the schedule doesn't need a sort
CREATE INDEX idx_flights_route_time ON flights (route_id, scheduled_departure_time);

-- foreign keys
CREATE INDEX idx_flights_aircraft ON flights (aircraft_id);
CREATE INDEX idx_flights_airline ON flights (airline_id);
CREATE INDEX idx_aircraft_airline ON aircraft (airline_id);

-- seat map filtered by class
CREATE INDEX idx_seats_aircraft_class ON seats (aircraft_id, class);



-- The PK (trip_id, crew_id) serves "who is on this trip".
-- This index serves "which trips is this person on" and the overlap trigger.
CREATE INDEX idx_flight_crew_crew ON flight_crew (crew_id);
-- Used by crew look-ups (find available crew of an airline and role).
CREATE INDEX idx_crew_airline_role ON crew (airline_id, role) WHERE status = 'Active';

CREATE INDEX idx_tickets_trip ON public.tickets(trip_id);

-- the trip-time trigger looks up other trips of the same aircraft for every insert/update.
-- without this index data.sql scans the whole table for each new trip and appears to hang.
CREATE INDEX idx_trip_aircraft_time ON flight_trip_details (aircraft_id, planned_departure);


COMMIT;

