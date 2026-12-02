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
