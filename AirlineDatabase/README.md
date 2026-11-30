# Unified small airline database

Use a fresh database. Main's schema and tests are retained. The smaller data generator uses 25 airports, 8 airlines, 28 aircraft, up to 10 route candidates per airline, 12 trip days, and 1200 passengers by default. Actual flight and booking counts depend on scheduling and eligible seats. Main's capacity-based staffing rules remain in force. The supplied roles are applied after generation; existing login passwords are preserved. For new accounts, set passwords interactively using psql `\password airline_operator1` and `\password airline_operator2` as postgres. Do not commit passwords.

Run from repository root in PowerShell:

```powershell
& "C:\Program Files\PostgreSQL\18\bin\createdb.exe" -U postgres airline_small_test
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_small_test -f AirlineDatabase/run_all.sql
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_small_test -f AirlineDatabase/tests.sql
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_small_test -f AirlineDatabase/database_counts.sql
& "C:\Program Files\PostgreSQL\18\bin\psql.exe" -U postgres -d airline_small_test -f AirlineDatabase/optimization.sql
```

Static review only; PostgreSQL runtime tests must be performed locally. The separate functions.sql is not executed because main's unified schema already installs functions and views. Do not run the older member scripts against this database.
