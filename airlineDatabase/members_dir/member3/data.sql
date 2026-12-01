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
