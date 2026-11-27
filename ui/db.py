"""The ONLY file that talks to PostgreSQL.

Everything else calls query() / query_df() / execute() with a SQL string and a
dictionary of parameters, for example:

    db.query("SELECT * FROM crew WHERE crew_id = %(id)s", {"id": 5})

Always pass values as parameters. Never build SQL by gluing user text into the
string (that is how SQL injection happens).
"""
from decimal import Decimal

import pandas as pd
import psycopg
from psycopg.rows import dict_row

import config


class DatabaseError(Exception):
    """A short message that is safe to show on the page."""

    def __init__(self, message):
        super().__init__(message)
        self.message = message


def _message(error):
    # For errors raised by our triggers/functions (RAISE EXCEPTION) this is exactly
    # the sentence we wrote, without the long CONTEXT lines.
    diag = getattr(error, "diag", None)
    primary = getattr(diag, "message_primary", None)
    return primary or str(error).strip()


def _plain(value):
    # numeric columns come back as Decimal; floats are easier for tables and charts
    return float(value) if isinstance(value, Decimal) else value


def query(sql, params=None):
    """Run SQL and return the rows as a list of dictionaries (empty list if none)."""
    try:
        # "with connect()" commits when the block ends well and rolls back on an error
        with psycopg.connect(**config.db_settings(), connect_timeout=5) as conn:
            with conn.cursor(row_factory=dict_row) as cur:
                cur.execute(sql, params)
                rows = cur.fetchall() if cur.description else []
    except psycopg.Error as error:
        raise DatabaseError(_message(error)) from error
    return [{key: _plain(value) for key, value in row.items()} for row in rows]


def transaction(steps):
    """Run several statements as ONE all-or-nothing unit.

    steps = [(sql, params), ...] or [(sql, params, "message if this step changes no row"), ...]
    Returns the rows of every step. If any step fails, nothing is saved.
    """
    results = []
    try:
        with psycopg.connect(**config.db_settings(), connect_timeout=5) as conn:
            with conn.cursor(row_factory=dict_row) as cur:
                for step in steps:
                    sql, params = step[0], step[1]
                    cur.execute(sql, params)
                    rows = cur.fetchall() if cur.description else []
                    if len(step) > 2 and not rows:
                        raise DatabaseError(step[2])          # leaving the block rolls everything back
                    results.append([{k: _plain(v) for k, v in row.items()} for row in rows])
    except psycopg.Error as error:
        raise DatabaseError(_message(error)) from error
    return results


def query_df(sql, params=None):
    """Same as query() but returns a pandas DataFrame (what Streamlit tables like)."""
    return pd.DataFrame(query(sql, params))


def execute(sql, params=None):
    """Run SQL that returns nothing (for example REFRESH MATERIALIZED VIEW)."""
    query(sql, params)


def check_connection():
    """Returns None if the database answers, otherwise a message to show the user."""
    try:
        query("SELECT 1")
    except DatabaseError as error:
        return error.message
    return None
