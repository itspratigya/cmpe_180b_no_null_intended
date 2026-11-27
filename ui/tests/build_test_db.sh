#!/bin/bash
# Builds a throw-away test database from the real schema.sql + stand-ins + test data.
#   PGHOST=... PGPORT=... PGUSER=... bash tests/build_test_db.sh airport_real
set -e
DB=${1:-airport_real}
cd "$(dirname "$0")/sql"
psql -X -q -d postgres -c "DROP DATABASE IF EXISTS $DB" -c "CREATE DATABASE $DB"
for f in 00_schema.sql 10_member1_stubs.sql 20_member2_stubs.sql 30_member3_objects.sql 40_test_data.sql; do
  echo "loading $f"; psql -X -q -v ON_ERROR_STOP=1 -d $DB -f $f >/dev/null
done
