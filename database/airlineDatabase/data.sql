-- Member 1: data for airports, airlines, aircraft, seats, routes, route_stops, flights
--
-- part 1: reference data. I used real-world airport codes, names, coordinates and
--         timezones, and real airlines.
-- part 2: generated mock data. the planes, seats, routes and flight schedules are made up.
--
-- I used setseed() so everyone on the team gets the same data and the same ids.
-- this file uses psql variables, so run it with psql (not the pgAdmin query tool).
-- you can make more data with:  psql -v fleet_scale=2 -v flights_per_pair=2 -f data.sql
--
-- SMALL CLASS-PROJECT VERSION: 25 airports, 8 airlines, about 30 planes, about 70 flights,
-- trips for 12 days (today - 5 to today + 6), one captain / first officer / purser and at most
-- 2 cabin crew per trip, 1200 reservations.

\if :{?fleet_scale}
\else
  \set fleet_scale 1
\endif
\if :{?flights_per_pair}
\else
  \set flights_per_pair 1
\endif

BEGIN;

-- clear out my old data so this can be re-run.
-- I use DELETE instead of TRUNCATE ... CASCADE so I don't wipe your tables by accident.
-- if your tables already have rows pointing at mine this will error, so load mine first.
DELETE FROM seats;
DELETE FROM flights;
DELETE FROM route_stops;
DELETE FROM routes;
DELETE FROM aircraft;
DELETE FROM airlines;
DELETE FROM airports;
ALTER SEQUENCE airlines_airline_id_seq RESTART;
ALTER SEQUENCE aircraft_aircraft_id_seq RESTART;
ALTER SEQUENCE routes_route_id_seq RESTART;
ALTER SEQUENCE seats_seat_id_seq RESTART;


-- part 1: reference data -------------------------------------------------------

INSERT INTO airports (airport_code, airport_name, city, country, timezone, latitude, longitude) VALUES
('ATL','Hartsfield-Jackson Atlanta International','Atlanta','United States','America/New_York',33.6367,-84.4281),
('LAX','Los Angeles International','Los Angeles','United States','America/Los_Angeles',33.9425,-118.4081),
('ORD','Chicago O''Hare International','Chicago','United States','America/Chicago',41.9786,-87.9048),
('DFW','Dallas/Fort Worth International','Dallas','United States','America/Chicago',32.8968,-97.0380),
('DEN','Denver International','Denver','United States','America/Denver',39.8617,-104.6732),
('JFK','John F. Kennedy International','New York','United States','America/New_York',40.6398,-73.7789),
('SFO','San Francisco International','San Francisco','United States','America/Los_Angeles',37.6190,-122.3748),
('SJC','Norman Y. Mineta San Jose International','San Jose','United States','America/Los_Angeles',37.3626,-121.9290),
('SEA','Seattle-Tacoma International','Seattle','United States','America/Los_Angeles',47.4490,-122.3093),
('LAS','Harry Reid International','Las Vegas','United States','America/Los_Angeles',36.0801,-115.1522),
('MCO','Orlando International','Orlando','United States','America/New_York',28.4294,-81.3090),
('MIA','Miami International','Miami','United States','America/New_York',25.7932,-80.2906),
('CLT','Charlotte Douglas International','Charlotte','United States','America/New_York',35.2140,-80.9431),
('PHX','Phoenix Sky Harbor International','Phoenix','United States','America/Phoenix',33.4343,-112.0116),
('BOS','Boston Logan International','Boston','United States','America/New_York',42.3643,-71.0052),
('MSP','Minneapolis-Saint Paul International','Minneapolis','United States','America/Chicago',44.8820,-93.2218),
('DTW','Detroit Metropolitan Wayne County','Detroit','United States','America/Detroit',42.2124,-83.3534),
('EWR','Newark Liberty International','Newark','United States','America/New_York',40.6925,-74.1687),
('SAN','San Diego International','San Diego','United States','America/Los_Angeles',32.7336,-117.1897),
('PDX','Portland International','Portland','United States','America/Los_Angeles',45.5887,-122.5975),
('SLC','Salt Lake City International','Salt Lake City','United States','America/Denver',40.7884,-111.9778),
('AUS','Austin-Bergstrom International','Austin','United States','America/Chicago',30.1945,-97.6699),
('YYZ','Toronto Pearson International','Toronto','Canada','America/Toronto',43.6772,-79.6306),
('YVR','Vancouver International','Vancouver','Canada','America/Vancouver',49.1939,-123.1844),
('LHR','London Heathrow','London','United Kingdom','Europe/London',51.4706,-0.4619);

INSERT INTO airlines (iata_code, name) VALUES
('AA','American Airlines'),
('DL','Delta Air Lines'),
('UA','United Airlines'),
('WN','Southwest Airlines'),
('AS','Alaska Airlines'),
('B6','JetBlue Airways'),
('AC','Air Canada'),
('BA','British Airways');

-- seat layout for each aircraft model. I only use this below to build the seat maps
-- (it's a temp table, not one of the project tables). I use max_range_mi to keep small planes off long routes
CREATE TEMP TABLE aircraft_model_layout (
    model        VARCHAR(50),
    class        VARCHAR(16),
    first_row    INT,
    last_row     INT,
    seat_letters TEXT,
    max_range_mi INT,
    PRIMARY KEY (model, class)
) ON COMMIT DROP;

INSERT INTO aircraft_model_layout VALUES
-- narrowbody
('Airbus A320neo',   'FIRST',           1,  3, 'ACDF',       3400),
('Airbus A320neo',   'ECONOMY',         7, 30, 'ABCDE',     3400),
('Boeing 737-800',   'FIRST',           1,  4, 'ACDF',       3500),
('Boeing 737-800',   'ECONOMY',         8, 33, 'ABCDE',     3500),
('Boeing 737 MAX 8', 'FIRST',           1,  4, 'ACDF',       3500),
('Boeing 737 MAX 8', 'PREMIUM_ECONOMY', 7,  9, 'ABCDE',     3500),
('Boeing 737 MAX 8', 'ECONOMY',        10, 32, 'ABCDE',     3500),
('Airbus A321neo',   'FIRST',           1,  4, 'ACDF',       4000),
('Airbus A321neo',   'PREMIUM_ECONOMY', 7,  9, 'ABCDE',     4000),
('Airbus A321neo',   'ECONOMY',        10, 36, 'ABCDE',     4000),
('Embraer E175',     'FIRST',           1,  3, 'ACD',        2200),
('Embraer E175',     'ECONOMY',         7, 22, 'ACDF',       2200),
-- widebody
('Boeing 787-9',     'BUSINESS',        1,  8, 'ADGK',       8800),
('Boeing 787-9',     'PREMIUM_ECONOMY',20, 24, 'ABCDE',   8800),
('Boeing 787-9',     'ECONOMY',        30, 59, 'ABCDE',  8800),
('Boeing 777-300ER', 'FIRST',           1,  2, 'ADGK',       9000),
('Boeing 777-300ER', 'BUSINESS',        6, 14, 'ADGK',       9000),
('Boeing 777-300ER', 'ECONOMY',        30, 70, 'ABCDE', 9000),
('Airbus A350-900',  'BUSINESS',        1,  9, 'ADGK',       9500),
('Airbus A350-900',  'PREMIUM_ECONOMY',20, 23, 'ABCDE',   9500),
('Airbus A350-900',  'ECONOMY',        30, 58, 'ABCDE',  9500);

-- part 2: generated data -------------------------------------------------------

SELECT setseed(0.18);

-- distance between two lat/long points in miles (haversine formula)
CREATE OR REPLACE FUNCTION miles_between(lat1 NUMERIC, lon1 NUMERIC, lat2 NUMERIC, lon2 NUMERIC)
RETURNS INT AS $$
    SELECT round(3958.8 * 2 * asin(sqrt(
        power(sin(radians(lat2 - lat1) / 2), 2) +
        cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)
    )))::int
$$ LANGUAGE sql IMMUTABLE;


-- temp tables I only need while generating ----------------------------------

-- hub airports for each airline. I only let an airline fly routes that touch one of its hubs
CREATE TEMP TABLE hubs (iata CHAR(2), airport_code CHAR(3)) ON COMMIT DROP;
INSERT INTO hubs VALUES
('AA','DFW'),('AA','CLT'),('AA','ORD'),('AA','MIA'),('AA','PHX'),('AA','JFK'),('AA','LAX'),
('DL','ATL'),('DL','MSP'),('DL','DTW'),('DL','SLC'),('DL','SEA'),('DL','JFK'),('DL','LAX'),('DL','BOS'),
('UA','SFO'),('UA','ORD'),('UA','DEN'),('UA','EWR'),('UA','LAX'),
('WN','LAS'),('WN','DEN'),('WN','PHX'),('WN','SJC'),('WN','AUS'),('WN','MCO'),('WN','SAN'),
('AS','SEA'),('AS','PDX'),('AS','SFO'),('AS','SJC'),
('B6','JFK'),('B6','BOS'),('B6','MCO'),
('AC','YYZ'),('AC','YVR'),
('BA','LHR');

-- these airlines only fly inside north america
CREATE TEMP TABLE domestic_only (iata CHAR(2)) ON COMMIT DROP;
INSERT INTO domestic_only VALUES ('WN'),('AS'),('B6');

CREATE TEMP TABLE north_america ON COMMIT DROP AS
SELECT airport_code FROM airports WHERE country IN ('United States', 'Canada', 'Mexico');

-- how many of each plane model each airline has
CREATE TEMP TABLE fleet (iata CHAR(2), model VARCHAR(50), num_planes INT) ON COMMIT DROP;
INSERT INTO fleet VALUES
('AA','Airbus A321neo',1),('AA','Boeing 737-800',2),('AA','Embraer E175',1),('AA','Boeing 787-9',1),
('DL','Airbus A321neo',2),('DL','Boeing 737-800',1),('DL','Embraer E175',1),
('UA','Boeing 737 MAX 8',2),('UA','Airbus A320neo',1),('UA','Embraer E175',1),('UA','Boeing 787-9',1),
('WN','Boeing 737-800',2),('WN','Boeing 737 MAX 8',2),
('AS','Boeing 737 MAX 8',2),('AS','Embraer E175',1),
('B6','Airbus A320neo',2),('B6','Airbus A321neo',1),
('AC','Airbus A320neo',2),('AC','Boeing 787-9',1),
('BA','Boeing 777-300ER',1);

-- tail number format by country (US planes are N + number + letters)
CREATE TEMP TABLE tail_format (iata CHAR(2), prefix TEXT, suffix TEXT) ON COMMIT DROP;
INSERT INTO tail_format VALUES
('AA','N','AA'),('DL','N','DL'),('UA','N','UA'),('WN','N','WN'),('AS','N','AS'),('B6','N','JB'),
('AC','C-F',''),('BA','G-X',''),('LH','D-A',''),('EK','A6-E',''),('AI','VT-A',''),('NH','JA','A');

CREATE TEMP TABLE model_info ON COMMIT DROP AS
SELECT model,
       max(max_range_mi) AS range_mi,
       sum((last_row - first_row + 1) * length(seat_letters))::int AS seat_count
FROM aircraft_model_layout
GROUP BY model;


-- aircraft ------------------------------------------------------------------
-- n = 1, 2, 3... within each airline, used to make the tail numbers
INSERT INTO aircraft (airline_id, registration_no, model, total_seats)
SELECT airline_id,
       CASE WHEN prefix = 'N' THEN 'N' || (100 + n) || suffix
            ELSE prefix || chr(65 + ((n - 1) / 26) % 26) || chr(65 + (n - 1) % 26) || suffix
       END,
       model,
       seat_count
FROM (
    SELECT a.airline_id, t.prefix, t.suffix, f.model, m.seat_count,
           row_number() OVER (PARTITION BY f.iata ORDER BY f.model, g)::int AS n
    FROM fleet f
    JOIN airlines a ON a.iata_code = f.iata
    JOIN tail_format t ON t.iata = f.iata
    JOIN model_info m ON m.model = f.model
    CROSS JOIN generate_series(1, f.num_planes * :fleet_scale) g
) x;


-- seats -----------------------------------------------------------------------
-- one seat for every row/letter in the layout. I skip row 13 like most airlines do
INSERT INTO seats (aircraft_id, seat_number, class)
SELECT ac.aircraft_id, r || substr(l.seat_letters, i, 1), l.class
FROM aircraft ac
JOIN aircraft_model_layout l ON l.model = ac.model
CROSS JOIN generate_series(l.first_row, l.last_row) r
CROSS JOIN generate_series(1, length(l.seat_letters)) i
WHERE r <> 13
ORDER BY ac.aircraft_id, r, i;

-- fixing total_seats since I skipped row 13
UPDATE aircraft ac
SET total_seats = (SELECT count(*) FROM seats s WHERE s.aircraft_id = ac.aircraft_id);


-- nonstop routes ----------------------------------------------------------------
-- every pair of airports where one end is a hub, as long as both are in north america
-- or both are hubs (so I don't get stuff like ANC to SYD)
INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles)
SELECT o.airport_code, d.airport_code,
       miles_between(o.latitude, o.longitude, d.latitude, d.longitude)
FROM airports o
JOIN airports d ON d.airport_code <> o.airport_code
WHERE (o.airport_code IN (SELECT airport_code FROM hubs) OR d.airport_code IN (SELECT airport_code FROM hubs))
  AND miles_between(o.latitude, o.longitude, d.latitude, d.longitude) BETWEEN 150 AND 8600
  AND ((o.airport_code IN (SELECT airport_code FROM north_america) AND d.airport_code IN (SELECT airport_code FROM north_america))
       OR (o.airport_code IN (SELECT airport_code FROM hubs) AND d.airport_code IN (SELECT airport_code FROM hubs)))
ORDER BY o.airport_code, d.airport_code;


-- one-stop routes ---------------------------------------------------------------
-- for longer trips (900+ miles), I find the hub that adds the least extra distance.
-- I only allow it if the detour is less than 20% longer than going direct
CREATE TEMP TABLE one_stop ON COMMIT DROP AS
SELECT DISTINCT ON (origin, dest) origin, dest, via, total_miles
FROM (
    SELECT o.airport_code AS origin, d.airport_code AS dest, h.airport_code AS via,
           miles_between(o.latitude, o.longitude, d.latitude, d.longitude) AS direct_miles,
           miles_between(o.latitude, o.longitude, h.latitude, h.longitude) AS leg1,
           miles_between(h.latitude, h.longitude, d.latitude, d.longitude) AS leg2,
           miles_between(o.latitude, o.longitude, h.latitude, h.longitude)
         + miles_between(h.latitude, h.longitude, d.latitude, d.longitude) AS total_miles
    FROM airports o
    JOIN airports d ON d.airport_code <> o.airport_code
    JOIN airports h ON h.airport_code NOT IN (o.airport_code, d.airport_code)
    WHERE h.airport_code IN (SELECT airport_code FROM hubs)
) c
WHERE direct_miles >= 900
  AND leg1 BETWEEN 250 AND 8600
  AND leg2 BETWEEN 250 AND 8600
  AND total_miles <= 1.2 * direct_miles
ORDER BY origin, dest, total_miles;

-- I only keep about a third of them so not every pair has a one-stop option
DELETE FROM one_stop WHERE random() > 0.35;

INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles)
SELECT origin, dest, total_miles FROM one_stop ORDER BY origin, dest;

-- add the stop. the one-stop route is the newest route for that pair
-- (if there's a nonstop it was inserted earlier, so it has a lower id)
INSERT INTO route_stops (route_id, stop_order, airport_code, stop_type, layover_minutes)
SELECT r.route_id, 1, s.via,
       CASE WHEN random() < 0.1 THEN 'TECHNICAL' ELSE 'LAYOVER' END,
       45 + floor(random() * 10)::int * 10      -- 45 to 135 min
FROM one_stop s
JOIN routes r ON r.route_id = (SELECT max(route_id) FROM routes
                               WHERE departure_airport_code = s.origin AND arrival_airport_code = s.dest);


-- flights -----------------------------------------------------------------------

-- longest leg of each route. a plane needs enough range for the longest leg, not the whole trip
CREATE TEMP TABLE longest_leg ON COMMIT DROP AS
WITH points AS (
    SELECT route_id, 0 AS ord, departure_airport_code AS code FROM routes
    UNION ALL
    SELECT route_id, stop_order, airport_code FROM route_stops
    UNION ALL
    SELECT route_id, 999, arrival_airport_code FROM routes
),
legs AS (
    SELECT route_id, code, lead(code) OVER (PARTITION BY route_id ORDER BY ord) AS next_code
    FROM points
)
SELECT l.route_id, max(miles_between(a.latitude, a.longitude, b.latitude, b.longitude)) AS miles
FROM legs l
JOIN airports a ON a.airport_code = l.code
JOIN airports b ON b.airport_code = l.next_code
GROUP BY l.route_id;

-- which airline can fly which route
CREATE TEMP TABLE airline_routes ON COMMIT DROP AS
SELECT al.airline_id, al.iata_code, r.route_id, ll.miles AS longest_leg
FROM routes r
JOIN longest_leg ll ON ll.route_id = r.route_id
JOIN airlines al ON EXISTS (
        SELECT 1 FROM hubs h
        WHERE h.iata = al.iata_code
          AND h.airport_code IN (r.departure_airport_code, r.arrival_airport_code))
WHERE (al.iata_code NOT IN (SELECT iata FROM domestic_only)
       OR (r.departure_airport_code IN (SELECT airport_code FROM north_america)
           AND r.arrival_airport_code IN (SELECT airport_code FROM north_america)))
  -- airline needs at least one plane that can make it
  AND EXISTS (SELECT 1 FROM aircraft ac JOIN model_info m ON m.model = ac.model
              WHERE ac.airline_id = al.airline_id AND m.range_mi >= ll.miles);

-- keep 10 random routes per airline so the schedule stays small
DELETE FROM airline_routes ar
USING (SELECT airline_id, route_id,
              row_number() OVER (PARTITION BY airline_id ORDER BY random()) AS rn
       FROM airline_routes) x
WHERE ar.airline_id = x.airline_id AND ar.route_id = x.route_id AND x.rn > 10;

-- each airline/route gets 1 to flights_per_pair departures a day, at a random time
-- between 5:00 and 23:25 local
CREATE TEMP TABLE new_flights ON COMMIT DROP AS
SELECT row_number() OVER () AS id, ar.airline_id, ar.iata_code, ar.route_id, ar.longest_leg,
       time '05:00' + floor(random() * 222)::int * interval '5 minutes' AS dep_time,
       NULL::int AS aircraft_id
FROM airline_routes ar
CROSS JOIN LATERAL generate_series(1, 1 + floor(random() * :flights_per_pair)::int) g;

-- flight time = distance / 500 mph, plus 30 min per leg for taxi/takeoff, plus layovers
ALTER TABLE new_flights ADD COLUMN block_min INT, ADD COLUMN dep_utc_min INT;
UPDATE new_flights nf
SET block_min = round(r.distance_miles / 500.0 * 60
                      + 30 * (1 + coalesce(st.num_stops, 0))
                      + coalesce(st.layover, 0)),
    -- departure as minutes after midnight UTC
    dep_utc_min = extract(hour FROM ((date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone) AT TIME ZONE 'UTC') * 60
                + extract(minute FROM ((date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone) AT TIME ZONE 'UTC')
FROM routes r
JOIN airports o ON o.airport_code = r.departure_airport_code
LEFT JOIN (SELECT route_id, count(*) AS num_stops, sum(layover_minutes) AS layover
           FROM route_stops GROUP BY route_id) st ON st.route_id = r.route_id
WHERE r.route_id = nf.route_id;

-- I assign planes so the same plane never has two flights at once.
-- I go through flights in order of departure (UTC) and give each one a plane that has
-- landed at least 45 min ago. since the schedule repeats every day, a plane's last
-- flight also has to land 45 min before its first flight the next day.
-- if no plane is free the flight gets dropped.
-- (I don't track where the plane is, just that the times don't overlap)
CREATE TEMP TABLE plane_day ON COMMIT DROP AS
SELECT ac.aircraft_id, ac.airline_id, m.range_mi,
       NULL::int AS first_dep, -1000 AS free_at   -- -1000 = free all day
FROM aircraft ac JOIN model_info m ON m.model = ac.model;

DO $$
DECLARE
    fl RECORD;
    plane INT;
BEGIN
    FOR fl IN SELECT * FROM new_flights ORDER BY dep_utc_min, random() LOOP
        SELECT p.aircraft_id INTO plane
        FROM plane_day p
        WHERE p.airline_id = fl.airline_id
          AND p.range_mi >= fl.longest_leg
          AND p.free_at + 45 <= fl.dep_utc_min
          AND fl.dep_utc_min + fl.block_min + 45 <= coalesce(p.first_dep, fl.dep_utc_min) + 1440
        -- I use a narrowbody for short flights if there is one, then the plane that's been waiting longest
        ORDER BY (fl.longest_leg < 2500 AND p.range_mi >= 5000), p.free_at
        LIMIT 1;

        IF plane IS NOT NULL THEN
            UPDATE new_flights SET aircraft_id = plane WHERE id = fl.id;
            UPDATE plane_day
            SET free_at = fl.dep_utc_min + fl.block_min,
                first_dep = coalesce(first_dep, fl.dep_utc_min)
            WHERE aircraft_id = plane;
        END IF;
    END LOOP;
END $$;

DELETE FROM new_flights WHERE aircraft_id IS NULL;

-- departure = the local departure time on 2026-12-01 (the day the schedule starts),
-- converted to TIMESTAMPTZ with the origin airport's timezone. arrival = departure + flight time
INSERT INTO flights (flight_number, airline_id, aircraft_id, route_id,
                     scheduled_departure_time, scheduled_arrival_time)
SELECT nf.iata_code || (100 + row_number() OVER (PARTITION BY nf.iata_code ORDER BY nf.route_id, nf.dep_time)),
       nf.airline_id,
       nf.aircraft_id,
       nf.route_id,
       (date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone,
       (date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone + nf.block_min * interval '1 minute'
FROM new_flights nf
JOIN routes r ON r.route_id = nf.route_id
JOIN airports o ON o.airport_code = r.departure_airport_code;

-- routes nobody flies are not useful for a small project (route_stops go with them)
DELETE FROM routes WHERE route_id NOT IN (SELECT route_id FROM flights);

COMMIT;

ANALYZE airports, airlines, aircraft, seats, routes, route_stops, flights;

SELECT 'airports' AS table_name, count(*) FROM airports
UNION ALL SELECT 'airlines', count(*) FROM airlines
UNION ALL SELECT 'aircraft', count(*) FROM aircraft
UNION ALL SELECT 'seats', count(*) FROM seats
UNION ALL SELECT 'routes', count(*) FROM routes
UNION ALL SELECT 'route_stops', count(*) FROM route_stops
UNION ALL SELECT 'flights', count(*) FROM flights;



-- ===========================================================================
-- DATA GENERATION FOR CREW, PILOTS, FLIGHT_CREW, and FLIGHT_CREW_DETAILS
-- ===========================================================================

-- 1. Base Flight Schedule View
CREATE OR REPLACE VIEW v_flight_schedule AS
SELECT flight_number, 
       airline_id, 
       aircraft_id, 
       route_id,
       scheduled_departure_time AS dep_time,
       scheduled_arrival_time - scheduled_departure_time AS duration
FROM flights;



-- 2. Generate Crew & Pilots (matches exact role/rank rules)
WITH airline_needs AS (
    SELECT f.airline_id,
           CEIL(COUNT(*) * 1.5)::int AS needed_pilots,   -- 1.5 x flights (some slack for On Leave)
           CEIL(SUM(LEAST(GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0), 2)) * 1.5)::int AS needed_cabin
    FROM flights f
    JOIN aircraft a ON a.aircraft_id = f.aircraft_id
    GROUP BY f.airline_id
),
roster_plan AS (
    SELECT airline_id, 'Pilot' AS role, 'Captain' AS rank, needed_pilots AS qty FROM airline_needs
    UNION ALL
    SELECT airline_id, 'Pilot', 'First Officer', needed_pilots FROM airline_needs
    UNION ALL
    SELECT airline_id, 'Purser', NULL, needed_pilots FROM airline_needs
    UNION ALL
    SELECT airline_id, 'Flight Attendant', NULL, GREATEST(needed_cabin, 2) FROM airline_needs
),
inserted_crew AS (
    INSERT INTO crew (airline_id, name, role, status)
    SELECT rp.airline_id,
           (ARRAY['James','Maria','Wei','Aisha','Carlos','Priya','Liam','Sofia','Noah','Mei'])[1 + floor(random() * 10)::int] || ' ' ||
           (ARRAY['Anderson','Nguyen','Patel','Garcia','Kim','Johnson','Martinez','Chen','Brown','Singh'])[1 + floor(random() * 10)::int],
           rp.role,
           CASE WHEN random() < 0.94 THEN 'Active' ELSE 'On Leave' END
    FROM roster_plan rp
    CROSS JOIN generate_series(1, rp.qty)
    RETURNING crew_id, role
)
INSERT INTO pilots (crew_id, license_no, rank)
SELECT crew_id,
       'ATP-' || lpad(crew_id::text, 7, '0'),
       CASE WHEN crew_id % 2 = 0 THEN 'Captain' ELSE 'First Officer' END
FROM inserted_crew
WHERE role = 'Pilot';



-- 3. Generate Daily Trips (pure TIMESTAMPTZ arithmetic)
INSERT INTO flight_trip_details (
    flight_number, aircraft_id, trip_date, planned_departure, planned_arrival, status, base_fare
)
SELECT s.flight_number,
       s.aircraft_id,
       d.day::date AS trip_date,
       s.dep_time + ((d.day::date - (s.dep_time AT TIME ZONE 'UTC')::date) * INTERVAL '1 day') AS planned_departure,
       s.dep_time + ((d.day::date - (s.dep_time AT TIME ZONE 'UTC')::date) * INTERVAL '1 day') + s.duration AS planned_arrival,
       'Scheduled',
       ROUND((60 + r.distance_miles * 0.11 + random() * 35)::numeric, 2)
FROM v_flight_schedule s
JOIN routes r ON r.route_id = s.route_id
CROSS JOIN generate_series(
    CURRENT_DATE - INTERVAL '5 days',
    CURRENT_DATE + INTERVAL '6 days',
    INTERVAL '1 day'
) AS d(day);




-- 4. Assign Realistic Statuses & Actual Times
UPDATE flight_trip_details 
SET status = 'Cancelled' 
WHERE random() < 0.03;

UPDATE flight_trip_details
SET status = 'Arrived',
    actual_departure_time = planned_departure + (floor(random() * 45) * INTERVAL '1 minute'),
    actual_arrival_time   = planned_arrival   + (floor(random() * 45) * INTERVAL '1 minute')
WHERE status = 'Scheduled' 
  AND planned_arrival <= NOW();

UPDATE flight_trip_details
SET status = 'Departed',
    actual_departure_time = planned_departure
WHERE status = 'Scheduled'
  AND planned_departure <= NOW() 
  AND planned_arrival > NOW();

UPDATE flight_trip_details
SET status = 'Boarding'
WHERE status = 'Scheduled'
  AND planned_departure BETWEEN NOW() AND NOW() + INTERVAL '45 minutes';




-- 5. Assign Exact Crew Quotas per Flight (satisfies trg_flight_crew_rules & v_trip_staffing)
DO $$
DECLARE
    trip RECORD;
    rest_gap INTERVAL := crew_rest_gap();
BEGIN
    FOR trip IN 
        SELECT t.trip_id, t.planned_departure, t.planned_arrival, f.airline_id,
               LEAST(GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0), 2) AS need_cabin
        FROM flight_trip_details t
        JOIN flights f ON f.flight_number = t.flight_number
        JOIN aircraft a ON a.aircraft_id = t.aircraft_id
        WHERE t.status <> 'Cancelled' 
          AND t.planned_departure < NOW() + INTERVAL '14 days'
        ORDER BY t.planned_departure
    LOOP
        WITH required_roles(duty, qty) AS (
            VALUES ('Captain', 1),
                   ('First Officer', 1),
                   ('Purser', 1),
                   ('Cabin Crew', trip.need_cabin)
        )
        INSERT INTO flight_crew (trip_id, crew_id, duty)
        SELECT trip.trip_id, picked.crew_id, req.duty
        FROM required_roles req
        CROSS JOIN LATERAL (
            SELECT c.crew_id
            FROM crew c
            LEFT JOIN pilots p ON p.crew_id = c.crew_id
            WHERE c.airline_id = trip.airline_id
              AND c.status = 'Active'
              AND CASE req.duty
                    WHEN 'Captain'       THEN c.role = 'Pilot' AND p.rank = 'Captain'
                    WHEN 'First Officer' THEN c.role = 'Pilot' AND p.rank = 'First Officer'
                    WHEN 'Purser'        THEN c.role = 'Purser'
                    WHEN 'Cabin Crew'    THEN c.role = 'Flight Attendant'
                  END
              AND NOT EXISTS (
                  SELECT 1 FROM flight_crew fc
                  JOIN flight_trip_details existing ON existing.trip_id = fc.trip_id
                  WHERE fc.crew_id = c.crew_id
                    AND existing.status <> 'Cancelled'
                    AND existing.planned_departure - rest_gap < trip.planned_arrival
                    AND trip.planned_departure < existing.planned_arrival + rest_gap
              )
            ORDER BY random()
            LIMIT req.qty
        ) picked;
    END LOOP;
END $$;




-- 6. Verify 100% of active staffed trips pass v_trip_staffing
SELECT status, crew_complete, COUNT(*) AS trips
FROM v_trip_staffing
WHERE planned_departure < NOW() + INTERVAL '14 days'
GROUP BY status, crew_complete
ORDER BY status;




-- Synthetic integrated reservations; never load old mock trip/seat IDs.
\if :{?reservation_count}
\else
  \set reservation_count 1200
\endif
BEGIN;
INSERT INTO passengers(name,email,phone)
SELECT 'Passenger '||n,'passenger'||n||'@example.com',NULL FROM generate_series(1,:reservation_count) n;
WITH chosen AS (
 SELECT t.trip_id,s.seat_id,t.base_fare,row_number() OVER(ORDER BY random()) AS n
 FROM flight_trip_details t JOIN seats s USING(aircraft_id)
 WHERE t.status IN ('Scheduled','Delayed','Boarding') AND t.planned_departure>now() AND t.base_fare>0
 ORDER BY n LIMIT :reservation_count
), people AS (SELECT passenger_id,row_number() OVER(ORDER BY passenger_id) n FROM passengers)
SELECT reserve_seat(p.passenger_id,c.trip_id,c.seat_id,c.base_fare,'CARD'::varchar) FROM chosen c JOIN people p USING(n);
-- Historical bookings for reporting; use actual arrived trips, not mock keys.
CREATE TEMP TABLE history_sales ON COMMIT DROP AS
SELECT t.trip_id,s.seat_id,t.base_fare,t.planned_departure - interval '7 days' AS sold_at,
       (SELECT min(passenger_id) FROM passengers) + (row_number() OVER (ORDER BY random()) - 1) % :reservation_count AS passenger_id,   -- spread over all passengers
       nextval('bookings_booking_id_seq')::int AS booking_id
FROM flight_trip_details t JOIN seats s USING(aircraft_id)
WHERE t.status='Arrived' AND t.base_fare>0 ORDER BY random() LIMIT :reservation_count;
INSERT INTO bookings(booking_id,passenger_id,booking_date,status) SELECT booking_id,passenger_id,sold_at,'CONFIRMED' FROM history_sales;
INSERT INTO tickets(booking_id,passenger_id,trip_id,seat_id,fare,status) SELECT booking_id,passenger_id,trip_id,seat_id,base_fare,'ACTIVE' FROM history_sales;
INSERT INTO payments(booking_id,amount,method,payment_date,status) SELECT booking_id,base_fare,'CARD',sold_at,'SUCCESS' FROM history_sales;
COMMIT;
ANALYZE passengers,bookings,tickets,payments;



