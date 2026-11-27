-- Roles and users. Run after schema.sql, queries.sql and data.sql, connected to the
-- project database as its owner / a superuser:   psql -d <your_db> -f roles.sql
-- Change the two passwords before using this anywhere but your own machine.

-- app_reader: read everything.  app_operator: read + the changes queries.sql makes.

CREATE ROLE app_reader   NOLOGIN;
CREATE ROLE app_operator NOLOGIN IN ROLE app_reader;

CREATE ROLE airline_operator1 LOGIN PASSWORD 'password1' IN ROLE app_operator;
CREATE ROLE airline_operator2 LOGIN PASSWORD 'password2' IN ROLE app_operator;

-- connect and read
DO $$ BEGIN EXECUTE format('GRANT CONNECT ON DATABASE %I TO app_reader', current_database()); END $$;
GRANT USAGE ON SCHEMA public TO app_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_reader;          -- tables, views, materialized views
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO app_reader;

-- changes (the functions in queries.sql run with the caller's rights, so the caller needs these)
GRANT INSERT, UPDATE ON passengers, bookings, tickets, payments, flight_trip_details TO app_operator;
GRANT INSERT, DELETE ON flight_crew TO app_operator;      -- assign_crew / unassign_crew
GRANT UPDATE         ON crew        TO app_operator;      -- crew status
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO app_operator;   -- ids for new rows

-- only the owner can refresh a materialized view, so hand this one to the operator role
ALTER MATERIALIZED VIEW mv_monthly_route_revenue OWNER TO app_operator;
