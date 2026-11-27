# Airport Database Project

PostgreSQL airport database (flights, reservations, crew, analytics) with a small Streamlit UI.

## Structure
```
database/   SQL files (run in order), tests/ and results/
ui/         Streamlit app (see ui/README.md for the screens and code map)
docs/       ER diagram, operation mapping, report
```

## How to run
1. Create a PostgreSQL database and run the SQL files from `database/` in this order:
   schema -> queries -> data -> roles
   (`psql -d <db> -f <file>` for each; the file names start with 01_ to 04_ so they sort in run order).
2. Refresh the monthly summary once as the database owner:
   `REFRESH MATERIALIZED VIEW mv_monthly_route_revenue;`
3. Start the UI:
   ```
   cd ui
   python -m venv .venv
   .venv\Scripts\activate
   python -m pip install -r requirements.txt
   pip install -r requirements.txt
   cp .env.example .env     # set DB_* and the app users
   streamlit run app.py
   ```

## Notes
- The generated data is relative to today's date (`CURRENT_DATE`), so row counts and trip dates in saved results differ slightly between runs.
- Never commit `.env`; only `ui/.env.example` belongs in git.
