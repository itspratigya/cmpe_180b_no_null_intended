"""SQL that several screens share: dropdown lists, one trip (row 30), its seats, passenger / crew search."""
import db

# Row 30 "find trip by flight + date": one trip with the route / aircraft / airline details people want to see.
_TRIP_SQL = """
    SELECT t.trip_id, t.flight_number, al.name AS airline, t.trip_date,
           r.departure_airport_code AS origin, r.arrival_airport_code AS destination,
           t.planned_departure, t.planned_arrival, t.status, t.base_fare,
           a.model AS aircraft, a.total_seats
    FROM flight_trip_details t
    JOIN flights f   ON f.flight_number = t.flight_number
    JOIN airlines al ON al.airline_id   = f.airline_id
    JOIN routes r    ON r.route_id      = f.route_id
    JOIN aircraft a  ON a.aircraft_id   = t.aircraft_id
"""


# ---- dropdown lists (row 13) ------------------------------------------------------------------
def airports():
    return db.query("SELECT airport_code, airport_name, city, country FROM airports ORDER BY city")


def airport_labels():
    """{'SJC': 'SJC - San Jose (San Jose Intl)', ...} for selectbox format_func."""
    return {a["airport_code"]: f"{a['airport_code']} - {a['city']} ({a['airport_name']})" for a in airports()}


def airlines():
    return db.query("SELECT airline_id, iata_code, name FROM airlines ORDER BY name")


def flight_numbers():
    return [r["flight_number"] for r in db.query("SELECT flight_number FROM flights ORDER BY flight_number")]


# ---- trips and seats ---------------------------------------------------------------------------
def find_trip(flight_number, day):
    rows = db.query(_TRIP_SQL + " WHERE t.flight_number = %(f)s AND t.trip_date = %(d)s", {"f": flight_number, "d": day})
    return rows[0] if rows else None


def trip_seats(flight_number, day):
    """Every seat of the trip (row 8, seat_map). 'taken' is True when the seat is not available."""
    rows = db.query("SELECT * FROM seat_map(%(f)s, %(d)s::date)", {"f": flight_number, "d": day})
    return [{"trip_id": r["trip_id"], "seat_id": r["seat_id"], "seat_number": r["seat_number"],
             "seat_row": r["seat_row"], "seat_letter": r["seat_letter"], "class": r["class"],
             "taken": not r["available"]} for r in rows]


# ---- people --------------------------------------------------------------------------------------
def search_passengers(text):
    """Row 32: find passengers by name, e-mail, phone or (if the text is a number) passenger id."""
    text = text.strip()
    params = {"q": f"%{text}%", "id": int(text) if text.isdigit() else -1}
    return db.query(
        """
        SELECT passenger_id, name, email, phone FROM passengers
        WHERE name ILIKE %(q)s OR email ILIKE %(q)s OR phone ILIKE %(q)s OR passenger_id = %(id)s
        ORDER BY name, passenger_id LIMIT 50
        """,
        params,
    )


def search_crew(text, airline_id=None, role=None, status=None):
    """Row 39: crew directory. The optional filters are added only when they were chosen."""
    text = text.strip()
    sql = """
        SELECT c.crew_id, c.name, c.role, c.status, a.name AS airline, p.rank AS pilot_rank, p.license_no
        FROM crew c
        JOIN airlines a ON a.airline_id = c.airline_id
        LEFT JOIN pilots p ON p.crew_id = c.crew_id
        WHERE (c.name ILIKE %(q)s OR c.crew_id = %(id)s)
    """
    params = {"q": f"%{text}%", "id": int(text) if text.isdigit() else -1}
    if airline_id:
        sql += " AND c.airline_id = %(airline)s"
        params["airline"] = airline_id
    if role:
        sql += " AND c.role = %(role)s"
        params["role"] = role
    if status:
        sql += " AND c.status = %(status)s"
        params["status"] = status
    return db.query(sql + " ORDER BY c.name, c.crew_id LIMIT 100", params)
