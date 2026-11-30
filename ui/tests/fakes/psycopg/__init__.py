"""TEST STAND-IN for psycopg 3 (the real one cannot be installed in the sandbox).

It sends each statement to the psql command-line client, after putting the parameters into the
SQL text as literals. Only enough of psycopg is imitated for db.py.
"""
import datetime
import json
import os
import re
import subprocess
from decimal import Decimal


class Error(Exception):
    def __init__(self, message):
        super().__init__(message)
        self.diag = type("Diag", (), {"message_primary": message})()


def _literal(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float, Decimal)):
        return str(v)
    if isinstance(v, (datetime.date, datetime.datetime)):
        return "'" + v.isoformat() + "'"
    if isinstance(v, (list, tuple)):
        return "ARRAY[" + ",".join(_literal(x) for x in v) + "]"
    return "'" + str(v).replace("'", "''") + "'"


def _fill(sql, params):
    if params is None:
        return sql
    return re.sub(r"%\((\w+)\)s", lambda m: _literal(params[m.group(1)]), sql)


class Cursor:
    description = None

    def __init__(self, conn):
        self._rows = []

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def execute(self, sql, params=None):
        text = _fill(sql, params).strip().rstrip(";")
        is_select = re.match(r"(?is)\s*(select|with)\b", text) is not None
        returning = (not is_select) and re.search(r"(?i)\breturning\b", text) is not None
        if is_select:
            text = f"SELECT coalesce(json_agg(t), '[]'::json) FROM ({text}) t"
        elif returning:
            text = f"WITH q AS ({text}) SELECT coalesce(json_agg(q), '[]'::json) FROM q"
            is_select = True
        env = dict(os.environ)
        done = subprocess.run(["psql", "-X", "-At", "-v", "ON_ERROR_STOP=1", "-c", text],
                              capture_output=True, text=True, env=env)
        if done.returncode != 0:
            m = re.search(r"ERROR:\s+(.*)", done.stderr)
            raise Error(m.group(1).strip() if m else done.stderr.strip())
        if is_select:
            self._rows = json.loads(done.stdout, parse_float=Decimal)
            self.description = True
        else:
            self._rows, self.description = [], None

    def fetchall(self):
        return self._rows


class Connection:
    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False

    def cursor(self, row_factory=None):
        return Cursor(self)


def connect(**kwargs):
    return Connection()
