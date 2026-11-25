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
