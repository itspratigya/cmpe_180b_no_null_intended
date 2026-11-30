\set ON_ERROR_STOP on
\pset pager off
\set reports_only false

\ir schema.sql
\ir data_gen.sql
\ir roles.sql

\dt