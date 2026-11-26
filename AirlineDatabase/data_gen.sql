\set ON_ERROR_STOP on
SET TIME ZONE 'UTC';
SET search_path TO public;

-- Source: member1/data.sql
-- reference data
-- I used real-world airport codes, names, coordinates and timezones
-- the airlines are real too. everything I generate in 03 (planes, routes, flights) is made up

BEGIN;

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
('IAH','George Bush Intercontinental','Houston','United States','America/Chicago',29.9844,-95.3414),
('BOS','Boston Logan International','Boston','United States','America/New_York',42.3643,-71.0052),
('MSP','Minneapolis-Saint Paul International','Minneapolis','United States','America/Chicago',44.8820,-93.2218),
('DTW','Detroit Metropolitan Wayne County','Detroit','United States','America/Detroit',42.2124,-83.3534),
('EWR','Newark Liberty International','Newark','United States','America/New_York',40.6925,-74.1687),
('PHL','Philadelphia International','Philadelphia','United States','America/New_York',39.8719,-75.2411),
('SAN','San Diego International','San Diego','United States','America/Los_Angeles',32.7336,-117.1897),
('PDX','Portland International','Portland','United States','America/Los_Angeles',45.5887,-122.5975),
('SLC','Salt Lake City International','Salt Lake City','United States','America/Denver',40.7884,-111.9778),
('AUS','Austin-Bergstrom International','Austin','United States','America/Chicago',30.1945,-97.6699),
('HNL','Daniel K. Inouye International','Honolulu','United States','Pacific/Honolulu',21.3187,-157.9225),
('ANC','Ted Stevens Anchorage International','Anchorage','United States','America/Anchorage',61.1744,-149.9964),
('YYZ','Toronto Pearson International','Toronto','Canada','America/Toronto',43.6772,-79.6306),
('YVR','Vancouver International','Vancouver','Canada','America/Vancouver',49.1939,-123.1844),
('MEX','Mexico City International','Mexico City','Mexico','America/Mexico_City',19.4363,-99.0721),
('CUN','Cancun International','Cancun','Mexico','America/Cancun',21.0365,-86.8771),
('LHR','London Heathrow','London','United Kingdom','Europe/London',51.4706,-0.4619),
('CDG','Paris Charles de Gaulle','Paris','France','Europe/Paris',49.0128,2.5500),
('FRA','Frankfurt am Main','Frankfurt','Germany','Europe/Berlin',50.0333,8.5706),
('AMS','Amsterdam Schiphol','Amsterdam','Netherlands','Europe/Amsterdam',52.3086,4.7639),
('MAD','Adolfo Suarez Madrid-Barajas','Madrid','Spain','Europe/Madrid',40.4719,-3.5626),
('DXB','Dubai International','Dubai','United Arab Emirates','Asia/Dubai',25.2528,55.3644),
('DEL','Indira Gandhi International','Delhi','India','Asia/Kolkata',28.5665,77.1031),
('BOM','Chhatrapati Shivaji Maharaj International','Mumbai','India','Asia/Kolkata',19.0887,72.8679),
('HND','Tokyo Haneda','Tokyo','Japan','Asia/Tokyo',35.5523,139.7800),
('ICN','Incheon International','Seoul','South Korea','Asia/Seoul',37.4691,126.4510),
('SIN','Singapore Changi','Singapore','Singapore','Asia/Singapore',1.3502,103.9940),
('HKG','Hong Kong International','Hong Kong','Hong Kong','Asia/Hong_Kong',22.3089,113.9150),
('SYD','Sydney Kingsford Smith','Sydney','Australia','Australia/Sydney',-33.9461,151.1772);

INSERT INTO airlines (iata_code, name) VALUES
('AA','American Airlines'),
('DL','Delta Air Lines'),
('UA','United Airlines'),
('WN','Southwest Airlines'),
('AS','Alaska Airlines'),
('B6','JetBlue Airways'),
('AC','Air Canada'),
('BA','British Airways'),
('LH','Lufthansa'),
('EK','Emirates'),
('AI','Air India'),
('NH','All Nippon Airways');

-- seat layout for each aircraft model. I only use this in 03 to build the seat maps
-- (it's not one of the project tables). I use max_range_mi to keep small planes off long routes



INSERT INTO aircraft_model_layout VALUES
-- narrowbody
('Airbus A320neo',   'FIRST',           1,  3, 'ACDF',       3400),
('Airbus A320neo',   'ECONOMY',         7, 30, 'ABCDEF',     3400),
('Boeing 737-800',   'FIRST',           1,  4, 'ACDF',       3500),
('Boeing 737-800',   'ECONOMY',         8, 33, 'ABCDEF',     3500),
('Boeing 737 MAX 8', 'FIRST',           1,  4, 'ACDF',       3500),
('Boeing 737 MAX 8', 'PREMIUM_ECONOMY', 7,  9, 'ABCDEF',     3500),
('Boeing 737 MAX 8', 'ECONOMY',        10, 32, 'ABCDEF',     3500),
('Airbus A321neo',   'FIRST',           1,  4, 'ACDF',       4000),
('Airbus A321neo',   'PREMIUM_ECONOMY', 7,  9, 'ABCDEF',     4000),
('Airbus A321neo',   'ECONOMY',        10, 36, 'ABCDEF',     4000),
('Embraer E175',     'FIRST',           1,  3, 'ACD',        2200),
('Embraer E175',     'ECONOMY',         7, 22, 'ACDF',       2200),
-- widebody
('Boeing 787-9',     'BUSINESS',        1,  8, 'ADGK',       8800),
('Boeing 787-9',     'PREMIUM_ECONOMY',20, 24, 'ABCDEFGH',   8800),
('Boeing 787-9',     'ECONOMY',        30, 59, 'ABCDEFGHJ',  8800),
('Boeing 777-300ER', 'FIRST',           1,  2, 'ADGK',       9000),
('Boeing 777-300ER', 'BUSINESS',        6, 14, 'ADGK',       9000),
('Boeing 777-300ER', 'ECONOMY',        30, 70, 'ABCDEFGHJK', 9000),
('Airbus A350-900',  'BUSINESS',        1,  9, 'ADGK',       9500),
('Airbus A350-900',  'PREMIUM_ECONOMY',20, 23, 'ABCDEFGH',   9500),
('Airbus A350-900',  'ECONOMY',        30, 58, 'ABCDEFGHJ',  9500);

COMMIT;

-- this is how I generate the mock data for my tables
-- aircraft, seats, routes, route_stops, flights
--
-- I used setseed() so everyone on the team gets the same data and the same ids.
-- you can make more data with:  psql -v fleet_scale=2 -v flights_per_pair=3 -f 03_generate_data.sql

\if :{?fleet_scale}
\else
  \set fleet_scale 3
\endif
\if :{?flights_per_pair}
\else
  \set flights_per_pair 2
\endif

BEGIN;

TRUNCATE seats, flights, route_stops, routes, aircraft RESTART IDENTITY CASCADE;
SELECT setseed(0.18);

-- distance between two lat/long points in miles (haversine formula)



-- temp tables I only need while generating ----------------------------------

-- hub airports for each airline. I only let an airline fly routes that touch one of its hubs
CREATE TEMP TABLE hubs (iata CHAR(2), airport_code CHAR(3)) ON COMMIT DROP;
INSERT INTO hubs VALUES
('AA','DFW'),('AA','CLT'),('AA','ORD'),('AA','MIA'),('AA','PHX'),('AA','PHL'),('AA','JFK'),('AA','LAX'),
('DL','ATL'),('DL','MSP'),('DL','DTW'),('DL','SLC'),('DL','SEA'),('DL','JFK'),('DL','LAX'),('DL','BOS'),
('UA','SFO'),('UA','ORD'),('UA','DEN'),('UA','IAH'),('UA','EWR'),('UA','LAX'),
('WN','LAS'),('WN','DEN'),('WN','PHX'),('WN','SJC'),('WN','AUS'),('WN','MCO'),('WN','SAN'),
('AS','SEA'),('AS','PDX'),('AS','SFO'),('AS','ANC'),('AS','SJC'),
('B6','JFK'),('B6','BOS'),('B6','MCO'),
('AC','YYZ'),('AC','YVR'),
('BA','LHR'),('LH','FRA'),('EK','DXB'),('AI','DEL'),('AI','BOM'),('NH','HND');

-- these airlines only fly inside north america
CREATE TEMP TABLE domestic_only (iata CHAR(2)) ON COMMIT DROP;
INSERT INTO domestic_only VALUES ('WN'),('AS'),('B6');

CREATE TEMP TABLE north_america ON COMMIT DROP AS
SELECT airport_code FROM airports WHERE country IN ('United States', 'Canada', 'Mexico');

-- how many of each plane model each airline has
CREATE TEMP TABLE fleet (iata CHAR(2), model VARCHAR(50), num_planes INT) ON COMMIT DROP;
INSERT INTO fleet VALUES
('AA','Airbus A321neo',14),('AA','Boeing 737-800',18),('AA','Embraer E175',8),('AA','Boeing 787-9',8),('AA','Boeing 777-300ER',4),
('DL','Airbus A321neo',16),('DL','Boeing 737-800',14),('DL','Embraer E175',8),('DL','Airbus A350-900',8),
('UA','Boeing 737 MAX 8',18),('UA','Airbus A320neo',12),('UA','Embraer E175',8),('UA','Boeing 787-9',10),('UA','Boeing 777-300ER',4),
('WN','Boeing 737-800',20),('WN','Boeing 737 MAX 8',16),
('AS','Boeing 737 MAX 8',14),('AS','Embraer E175',6),
('B6','Airbus A320neo',10),('B6','Airbus A321neo',8),
('AC','Airbus A320neo',6),('AC','Boeing 787-9',4),
('BA','Boeing 777-300ER',4),('BA','Airbus A350-900',4),
('LH','Airbus A350-900',6),('LH','Boeing 787-9',2),
('EK','Boeing 777-300ER',8),
('AI','Boeing 787-9',4),('AI','Boeing 777-300ER',3),
('NH','Boeing 787-9',4),('NH','Boeing 777-300ER',3);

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

-- I keep about 60% so not every airline flies every possible route
DELETE FROM airline_routes WHERE random() > 0.6;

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

-- Store reference departure and arrival instants using December 2026 timezone rules
-- (the date matters because of daylight saving and timezone rule changes)
INSERT INTO flights (flight_number, airline_id, aircraft_id, route_id,
                     scheduled_departure_time, scheduled_arrival_time)
SELECT nf.iata_code || (100 + row_number() OVER (PARTITION BY nf.iata_code ORDER BY nf.route_id, nf.dep_time)),
       nf.airline_id,
       nf.aircraft_id,
       nf.route_id,
       (date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone,
       ((date '2026-12-01' + nf.dep_time) AT TIME ZONE o.timezone)
          + nf.block_min * interval '1 minute'
FROM new_flights nf
JOIN routes r ON r.route_id = nf.route_id
JOIN airports o ON o.airport_code = r.departure_airport_code
JOIN airports d ON d.airport_code = r.arrival_airport_code;

COMMIT;

ANALYZE airports, airlines, aircraft, seats, routes, route_stops, flights;

SELECT 'airports' AS table_name, count(*) FROM airports
UNION ALL SELECT 'airlines', count(*) FROM airlines
UNION ALL SELECT 'aircraft', count(*) FROM aircraft
UNION ALL SELECT 'seats', count(*) FROM seats
UNION ALL SELECT 'routes', count(*) FROM routes
UNION ALL SELECT 'route_stops', count(*) FROM route_stops
UNION ALL SELECT 'flights', count(*) FROM flights;


-- Source: member3/data.sql
-- =====================================================================
-- 04_generate_data.sql
-- Generates: crew, pilots (with licence numbers), flight_trip_details
-- (history, live and upcoming), flight_crew rosters.
-- Pure SQL, repeatable (fixed random seed).
--
-- Options (psql variables), all optional:
--   -v past_days=200    days of history before "now"
--   -v future_days=30   days of upcoming trips after "now"
--   -v staff_days=14    only trips departing within this many days after "now"
--                       get a crew roster (rosters are published ~2 weeks ahead)
--   -v crew_factor=2.0  crew pool size relative to the daily need
--   -v as_of=now        the "current moment" used for statuses
--   -v reset=1          wipe my 4 tables first (CASCADE: also empties tickets!)
-- =====================================================================
\if :{?past_days}   \else \set past_days 200  \endif
\if :{?future_days} \else \set future_days 30 \endif
\if :{?staff_days}  \else \set staff_days 14  \endif
\if :{?crew_factor} \else \set crew_factor 2.0 \endif
\if :{?as_of}       \else \set as_of now      \endif
\if :{?reset}       \else \set reset 0        \endif

SELECT setseed(0.42);
SELECT set_config('gen.past_days',   :'past_days',   false),
       set_config('gen.future_days', :'future_days', false),
       set_config('gen.staff_days',  :'staff_days',  false),
       set_config('gen.crew_factor', :'crew_factor', false),
       set_config('gen.as_of',       (:'as_of'::timestamptz)::text, false),
       set_config('gen.reset',       :'reset',       false) \gset

\echo '== 1. Checking / resetting tables'
DO $$
BEGIN
    IF current_setting('gen.reset') = '1' THEN
        TRUNCATE flight_crew, pilots, crew, flight_trip_details RESTART IDENTITY CASCADE;
        RAISE NOTICE 'My four tables were truncated (CASCADE).';
    ELSIF EXISTS (SELECT 1 FROM crew) OR EXISTS (SELECT 1 FROM flight_trip_details) THEN
        RAISE EXCEPTION 'crew / flight_trip_details are not empty. Re-run with -v reset=1 to wipe and regenerate.';
    END IF;
END $$;

-- ---------------------------------------------------------------------
-- The ONE place that knows how Member 1 stores flight times.
-- If their flights table uses other column types, change only this view.
-- ---------------------------------------------------------------------
-- v_flight_schedule is installed by queries.sql.

-- ---------------------------------------------------------------------
-- 2. Crew and pilots
-- Pool sizes follow the daily need of each airline
--   (1 captain, 1 first officer, 1 purser, and ceil(seats/50)-1 cabin crew per flight)
-- ---------------------------------------------------------------------
\echo '== 2. Crew and pilots'
CREATE TEMP TABLE gen_plan AS
SELECT s.airline_id, p.role, p.rank,
       CEIL(CASE p.kind WHEN 'cabin' THEN s.cabin_per_day ELSE s.flights_per_day END
            * current_setting('gen.crew_factor')::numeric * 1.1)::int + 2 AS n
FROM (SELECT f.airline_id, COUNT(*) AS flights_per_day,
             SUM(GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0)) AS cabin_per_day
      FROM flights f JOIN aircraft a ON a.aircraft_id = f.aircraft_id
      GROUP BY f.airline_id) s
CROSS JOIN (VALUES ('Pilot', 'Captain', 'pilot'), ('Pilot', 'First Officer', 'pilot'),
                   ('Purser', NULL, 'pilot'), ('Flight Attendant', NULL, 'cabin')) AS p(role, rank, kind);

CREATE TEMP TABLE gen_crew AS
SELECT nextval(pg_get_serial_sequence('crew', 'crew_id'))::int AS crew_id,
       pl.airline_id, pl.role, pl.rank, g AS k
FROM gen_plan pl
CROSS JOIN LATERAL generate_series(1, pl.n) g
ORDER BY pl.airline_id, pl.role, pl.rank, g;

INSERT INTO crew (crew_id, airline_id, name, role, status)
SELECT gc.crew_id, gc.airline_id,
       (ARRAY['James','Maria','Wei','Aisha','Carlos','Priya','Liam','Sofia','Noah','Mei','Omar','Elena','Ethan',
              'Fatima','Lucas','Yuki','Daniel','Amara','Mateo','Hana','Samuel','Isabel','Ravi','Chloe','Andre',
              'Nina','Victor','Layla','Hugo','Zara','Kenji','Olivia','Tariq','Anna','Diego','Leila','Felix',
              'Grace','Ivan','Rosa'])[1 + floor(random() * 40)::int] || ' ' ||
       (ARRAY['Anderson','Nguyen','Patel','Garcia','Kim','Johnson','Martinez','Chen','Brown','Singh','Lopez',
              'Wilson','Tanaka','Ahmed','Davis','Moore','Rossi','Silva','Cohen','Okafor','Lee','Walker','Perez',
              'Khan','Young','Hughes','Baker','Reyes','Ito','Novak','Dubois','Kowalski','Haddad','Murphy',
              'Santos','Park','Fischer','Costa','Rao','Bennett'])[1 + floor(random() * 40)::int],
       gc.role,
       CASE WHEN random() < 0.94 THEN 'Active' WHEN random() < 0.67 THEN 'On Leave' ELSE 'Retired' END
FROM gen_crew gc
ORDER BY gc.crew_id;

INSERT INTO pilots (crew_id, license_no, rank)
SELECT crew_id, 'ATP-' || lpad(crew_id::text, 7, '0'), rank
FROM gen_crew WHERE role = 'Pilot' ORDER BY crew_id;

-- ---------------------------------------------------------------------
-- 3. Trips: every flight, every day from (as_of - past_days) to (as_of + future_days)
--    The overlap trigger on trips is switched off for the bulk load and the
--    result is audited at the end instead (much faster).
-- ---------------------------------------------------------------------
\echo '== 3. Trips'
ALTER TABLE flight_trip_details DISABLE TRIGGER trg_trip_time_rules;

INSERT INTO flight_trip_details
       (flight_number, aircraft_id, trip_date, planned_departure, planned_arrival, status, base_fare)
SELECT s.flight_number, s.aircraft_id, d.day,
       (d.day + s.dep_time) AT TIME ZONE s.origin_timezone,
       ((d.day + s.dep_time) AT TIME ZONE s.origin_timezone) + s.duration,
       'Scheduled',
       ROUND((59 + r.distance_miles * 0.11 + random() * 35)::numeric, 2)
FROM v_flight_schedule s
JOIN routes r ON r.route_id = s.route_id
CROSS JOIN LATERAL (
    SELECT ((current_setting('gen.as_of')::timestamptz AT TIME ZONE 'UTC')::date
            - current_setting('gen.past_days')::int + g) AS day
    FROM generate_series(0, current_setting('gen.past_days')::int + current_setting('gen.future_days')::int) g
) d
ORDER BY d.day, s.flight_number;

-- ---------------------------------------------------------------------
-- 4. Status and actual times (what is "real" relative to as_of)
-- ---------------------------------------------------------------------
\echo '== 4. Status history, live flights and upcoming flights'
-- 3% of trips are cancelled
UPDATE flight_trip_details SET status = 'Cancelled' WHERE random() < 0.03;
-- Local schedules can shift UTC times during DST. Cancel later conflicting trips.
WITH conflicts AS (
 SELECT DISTINCT b.trip_id FROM flight_trip_details a JOIN flight_trip_details b
 ON a.aircraft_id=b.aircraft_id AND (a.planned_departure,a.trip_id)<(b.planned_departure,b.trip_id)
 WHERE a.status<>'Cancelled' AND b.status<>'Cancelled'
 AND b.planned_departure<a.planned_arrival+aircraft_turnaround()
)
UPDATE flight_trip_details t SET status='Cancelled' FROM conflicts c WHERE t.trip_id=c.trip_id;

-- finished trips: 70% on time or early, 25% delayed 10-89 min, 5% badly delayed 90-239 min
WITH d AS (
    SELECT trip_id, random() AS r1, random() AS r2
    FROM flight_trip_details
    WHERE status <> 'Cancelled' AND planned_arrival <= current_setting('gen.as_of')::timestamptz
), dl AS (
    SELECT trip_id,
           CASE WHEN r1 < 0.70 THEN (-5 + floor(r2 * 15))::int
                WHEN r1 < 0.95 THEN (10 + floor(r2 * 80))::int
                ELSE (90 + floor(r2 * 150))::int END AS delay_min,
           (-10 + floor(random() * 20))::int AS arr_noise
    FROM d
)
UPDATE flight_trip_details t
   SET status = 'Arrived',
       actual_departure_time = t.planned_departure + make_interval(mins => dl.delay_min),
       actual_arrival_time   = t.planned_arrival   + make_interval(mins => dl.delay_min + dl.arr_noise)
  FROM dl WHERE t.trip_id = dl.trip_id;

-- in the air right now
UPDATE flight_trip_details
   SET status = 'Departed',
       actual_departure_time = LEAST(planned_departure + make_interval(mins => floor(random() * 10)::int),
                                     current_setting('gen.as_of')::timestamptz)
 WHERE status <> 'Cancelled'
   AND planned_departure <= current_setting('gen.as_of')::timestamptz
   AND planned_arrival   >  current_setting('gen.as_of')::timestamptz;

-- boarding: leaving within 45 minutes
UPDATE flight_trip_details SET status = 'Boarding'
 WHERE status = 'Scheduled'
   AND planned_departure >  current_setting('gen.as_of')::timestamptz
   AND planned_departure <= current_setting('gen.as_of')::timestamptz + interval '45 minutes';

-- some upcoming trips are already known to be delayed
UPDATE flight_trip_details SET status = 'Delayed'
 WHERE status = 'Scheduled'
   AND planned_departure >  current_setting('gen.as_of')::timestamptz + interval '45 minutes'
   AND planned_departure <= current_setting('gen.as_of')::timestamptz + interval '2 days'
   AND random() < 0.04;

ALTER TABLE flight_trip_details ENABLE TRIGGER trg_trip_time_rules;

-- ---------------------------------------------------------------------
-- 5. Crew rosters. Walk through the trips in time order; for each position pick
--    the Active crew member of the right airline who has been idle the longest and is
--    free (previous trip ended at least the rest gap before this one departs).
--    Because that rule is the same as the trigger's rule, no overlap can occur.
-- ---------------------------------------------------------------------
\echo '== 5. Crew rosters (this is the slow step)'
ALTER TABLE flight_crew DISABLE TRIGGER trg_flight_crew_rules;

-- fillfactor 50 + no index on free_at lets PostgreSQL update rows in place cheaply
CREATE TEMP TABLE crew_free WITH (fillfactor = 50) AS
SELECT c.crew_id, c.airline_id,
       CASE WHEN c.role = 'Pilot' THEN p.rank
            WHEN c.role = 'Purser' THEN 'Purser'
            ELSE 'Cabin Crew' END AS kind,
       '-infinity'::timestamptz AS free_at
FROM crew c LEFT JOIN pilots p ON p.crew_id = c.crew_id
WHERE c.status = 'Active';
CREATE INDEX ON crew_free (airline_id, kind);
CREATE INDEX ON crew_free (crew_id);
ANALYZE crew_free;

DO $$
DECLARE
    t RECORD;
    v_gap interval := crew_rest_gap();
    v_cutoff timestamptz := current_setting('gen.as_of')::timestamptz
                            + make_interval(days => current_setting('gen.staff_days')::int);
    v_done INT := 0;
BEGIN
    FOR t IN
        SELECT tr.trip_id, tr.planned_departure AS dep, tr.planned_arrival AS arr, f.airline_id,
               GREATEST(CEIL(a.total_seats / 50.0)::int - 1, 0) AS need_cabin
        FROM flight_trip_details tr
        JOIN flights f  ON f.flight_number = tr.flight_number
        JOIN aircraft a ON a.aircraft_id = tr.aircraft_id
        WHERE tr.status <> 'Cancelled' AND tr.planned_departure < v_cutoff
        ORDER BY tr.planned_departure, tr.trip_id
    LOOP
        WITH need(kind, n) AS (
            VALUES ('Captain', 1), ('First Officer', 1), ('Purser', 1), ('Cabin Crew', t.need_cabin)
        ), picked AS (
            SELECT cf.crew_id, cf.kind
            FROM need nd
            CROSS JOIN LATERAL (
                SELECT x.crew_id, x.kind FROM crew_free x
                WHERE x.airline_id = t.airline_id AND x.kind = nd.kind AND x.free_at <= t.dep - v_gap
                ORDER BY x.free_at, x.crew_id
                LIMIT nd.n) cf
        ), ins AS (
            INSERT INTO flight_crew (trip_id, crew_id, duty)
            SELECT t.trip_id, crew_id, kind FROM picked
            RETURNING crew_id
        )
        UPDATE crew_free SET free_at = t.arr WHERE crew_id IN (SELECT crew_id FROM ins);

        -- commit now and then so old row versions of crew_free can be cleaned up
        -- (this needs psql -f; it does not work if the script is wrapped in BEGIN ... COMMIT)
        v_done := v_done + 1;
        IF v_done % 1000 = 0 THEN
            COMMIT;
        END IF;
    END LOOP;
END $$;

ALTER TABLE flight_crew ENABLE TRIGGER trg_flight_crew_rules;

-- ---------------------------------------------------------------------
-- 6. Audit the generated data with the same rules the triggers enforce
-- ---------------------------------------------------------------------
\echo '== 6. Audit'
DO $$
DECLARE n_overlap BIGINT; n_aircraft BIGINT; n_airline BIGINT; n_short BIGINT;
BEGIN
    SELECT COUNT(*) INTO n_overlap
    FROM flight_crew a
    JOIN flight_crew b ON b.crew_id = a.crew_id AND b.trip_id > a.trip_id
    JOIN flight_trip_details ta ON ta.trip_id = a.trip_id AND ta.status <> 'Cancelled'
    JOIN flight_trip_details tb ON tb.trip_id = b.trip_id AND tb.status <> 'Cancelled'
    WHERE ta.planned_departure - crew_rest_gap() < tb.planned_arrival
      AND tb.planned_departure < ta.planned_arrival + crew_rest_gap();

    SELECT COUNT(*) INTO n_aircraft
    FROM flight_trip_details a
    JOIN flight_trip_details b ON b.aircraft_id = a.aircraft_id AND b.trip_id > a.trip_id
    WHERE a.status <> 'Cancelled' AND b.status <> 'Cancelled'
      AND a.planned_departure - aircraft_turnaround() < b.planned_arrival
      AND b.planned_departure < a.planned_arrival + aircraft_turnaround();

    SELECT COUNT(*) INTO n_airline
    FROM flight_crew fc
    JOIN crew c ON c.crew_id = fc.crew_id
    JOIN flight_trip_details t ON t.trip_id = fc.trip_id
    JOIN flights f ON f.flight_number = t.flight_number
    WHERE c.airline_id <> f.airline_id;

    SELECT COUNT(*) INTO n_short
    FROM v_trip_staffing s
    WHERE s.status <> 'Cancelled'
      AND s.planned_departure < current_setting('gen.as_of')::timestamptz
                                + make_interval(days => current_setting('gen.staff_days')::int)
      AND NOT s.crew_complete;

    RAISE NOTICE 'crew overlaps: %, aircraft overlaps: %, airline mismatches: %, understaffed trips: %',
                 n_overlap, n_aircraft, n_airline, n_short;
    IF n_overlap + n_aircraft + n_airline + n_short > 0 THEN
        RAISE EXCEPTION 'Audit failed. Increase -v crew_factor or check the schedule data.';
    END IF;
END $$;

ANALYZE crew; ANALYZE pilots; ANALYZE flight_trip_details; ANALYZE flight_crew;

SELECT 'crew' AS table_name, COUNT(*) AS rows FROM crew
UNION ALL SELECT 'pilots', COUNT(*) FROM pilots
UNION ALL SELECT 'flight_trip_details', COUNT(*) FROM flight_trip_details
UNION ALL SELECT 'flight_crew', COUNT(*) FROM flight_crew;

SELECT status, COUNT(*) AS trips FROM flight_trip_details GROUP BY status ORDER BY trips DESC;


-- Source: member2/data.sql
-- Synthetic integrated reservations; never load old mock trip/seat IDs.
\if :{?reservation_count}
\else
  \set reservation_count 1000
\endif
BEGIN;
INSERT INTO passengers(name,email,phone)
SELECT 'Passenger '||n,'passenger'||n||'@example.com',NULL FROM generate_series(1,:reservation_count) n;
WITH chosen AS (
 SELECT t.trip_id,s.seat_id,t.base_fare,row_number() OVER(ORDER BY t.trip_id,s.seat_id) AS n
 FROM flight_trip_details t JOIN seats s USING(aircraft_id)
 WHERE t.status IN ('Scheduled','Delayed','Boarding') AND t.planned_departure>now() AND t.base_fare>0
 ORDER BY t.trip_id,s.seat_id LIMIT :reservation_count
), people AS (SELECT passenger_id,row_number() OVER(ORDER BY passenger_id) n FROM passengers)
SELECT reserve_seat(p.passenger_id,c.trip_id,c.seat_id,c.base_fare,'CARD'::varchar) FROM chosen c JOIN people p USING(n);
-- Historical bookings for reporting; use actual arrived trips, not mock keys.
CREATE TEMP TABLE history_sales ON COMMIT DROP AS
SELECT t.trip_id,s.seat_id,t.base_fare,t.planned_departure - interval '7 days' AS sold_at,
       (SELECT min(passenger_id) FROM passengers) AS passenger_id,
       nextval('bookings_booking_id_seq')::int AS booking_id
FROM flight_trip_details t JOIN seats s USING(aircraft_id)
WHERE t.status='Arrived' AND t.base_fare>0 ORDER BY t.trip_id,s.seat_id LIMIT :reservation_count;
INSERT INTO bookings(booking_id,passenger_id,booking_date,status) SELECT booking_id,passenger_id,sold_at,'CONFIRMED' FROM history_sales;
INSERT INTO tickets(booking_id,passenger_id,trip_id,seat_id,fare,status) SELECT booking_id,passenger_id,trip_id,seat_id,base_fare,'ACTIVE' FROM history_sales;
INSERT INTO payments(booking_id,amount,method,payment_date,status) SELECT booking_id,base_fare,'CARD',sold_at,'SUCCESS' FROM history_sales;
COMMIT;
ANALYZE passengers,bookings,tickets,payments;

\set reports_only true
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

\unset reports_only
