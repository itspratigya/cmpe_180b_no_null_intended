\set ON_ERROR_STOP on
\pset pager off
SET TIME ZONE 'UTC';
SET search_path TO public;
-- Run in a NEW empty database only. Do not wrap in a transaction.
\ir member1/schema.sql
\ir member3/schema.sql
\ir member2/schema.sql
\ir member1/queries.sql
\ir member3/queries.sql
\ir member2/queries.sql
\ir member1/data.sql
\ir member3/data.sql
\ir member2/data.sql
\set reports_only true
\ir member3/queries.sql
\unset reports_only
\dt
