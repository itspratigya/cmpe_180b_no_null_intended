-- Run as postgres after schema.sql and data_gen.sql.
-- Existing login passwords are preserved.

\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'app_reader'
    ) THEN
        CREATE ROLE app_reader NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'app_operator'
    ) THEN
        CREATE ROLE app_operator NOLOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'airline_operator1'
    ) THEN
        CREATE ROLE airline_operator1 LOGIN;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_roles
        WHERE rolname = 'airline_operator2'
    ) THEN
        CREATE ROLE airline_operator2 LOGIN;
    END IF;
END $$;

GRANT app_reader TO app_operator;

GRANT app_operator TO airline_operator1,
    airline_operator2;

-- Database connection permissions

DO $$
BEGIN
    EXECUTE format(
        'GRANT CONNECT ON DATABASE %I TO app_reader',
        current_database()
    );
END $$;

-- Reader permissions

GRANT USAGE ON SCHEMA public TO app_reader;

GRANT SELECT ON ALL TABLES
IN SCHEMA public TO app_reader;

GRANT EXECUTE ON ALL FUNCTIONS
IN SCHEMA public TO app_reader;

-- Operator permissions

GRANT INSERT, UPDATE ON
    passengers,
    bookings,
    tickets,
    payments,
    flight_trip_details
TO app_operator;

GRANT INSERT, DELETE ON flight_crew
TO app_operator;

GRANT UPDATE ON crew
TO app_operator;

GRANT USAGE ON ALL SEQUENCES
IN SCHEMA public TO app_operator;

-- Allow operator to refresh the revenue report

ALTER MATERIALIZED VIEW mv_monthly_route_revenue
OWNER TO app_operator;

COMMIT;