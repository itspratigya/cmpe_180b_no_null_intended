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
