"""Passenger / booking calls (Member 2's part of the database), as listed in the mapping sheet:

    24 create passenger  : INSERT INTO passengers ... RETURNING passenger_id
    33 update passenger  : UPDATE passengers ... RETURNING ...
    36 fare quote        : base_fare of the trip (the trusted price)
    25 reserve seat      : reserve_seat(passenger_id, trip_id, seat_id, fare, payment_method) -> booking id
    26 cancel booking    : cancel_booking(booking_id)
    37 cancel one ticket : two UPDATEs in one transaction (needs Member 2's refund rule)
    27 change seat       : change_ticket_seat(ticket_id, new_seat_id)

The fare is NEVER typed by the user: reserve() always asks quote_fare() first.
Only this file knows these names, so a renamed function means one edit here.
"""
import db


def create_passenger(name, email, phone=""):
    rows = db.query(
        "INSERT INTO passengers(name, email, phone) VALUES (%(n)s, %(e)s, %(p)s) RETURNING passenger_id",
        {"n": name, "e": email, "p": phone or None},          # phone is optional
    )
    return rows[0]["passenger_id"]


def update_passenger(passenger_id, name, email, phone=""):
    rows = db.query(
        "UPDATE passengers SET name = %(n)s, email = %(e)s, phone = %(p)s WHERE passenger_id = %(i)s "
        "RETURNING passenger_id, name, email, phone",
        {"i": passenger_id, "n": name, "e": email, "p": phone or None},
    )
    if not rows:
        raise db.DatabaseError(f"Passenger {passenger_id} does not exist.")
    return rows[0]


def quote_fare(trip_id, seat_id):
    """Price and class of a seat. Today every class pays the trip's base_fare."""
    rows = db.query(
        "SELECT t.base_fare AS fare, s.class FROM flight_trip_details t "
        "JOIN seats s ON s.aircraft_id = t.aircraft_id WHERE t.trip_id = %(t)s AND s.seat_id = %(s)s",
        {"t": trip_id, "s": seat_id},
    )
    if not rows:
        raise db.DatabaseError("That seat does not belong to this trip's aircraft.")
    return rows[0]


def reserve(passenger_id, trip_id, seat_id, payment_method):
    """Books one seat and returns the new booking id."""
    fare = quote_fare(trip_id, seat_id)["fare"]
    rows = db.query(
        "SELECT * FROM reserve_seat(%(p)s, %(t)s, %(s)s, %(f)s::numeric, %(m)s)",
        {"p": passenger_id, "t": trip_id, "s": seat_id, "f": fare, "m": payment_method},
    )
    row = rows[0]
    return row.get("booking_id", next(iter(row.values())))     # works for a plain value or a table


def cancel_booking(booking_id):
    db.query("SELECT * FROM cancel_booking(%(b)s)", {"b": booking_id})


def change_seat(ticket_id, new_seat_id):
    db.query("SELECT * FROM change_ticket_seat(%(t)s, %(s)s)", {"t": ticket_id, "s": new_seat_id})


def cancel_ticket(ticket_id, booking_id):
    """Cancels ONE ticket. The booking is cancelled too when no active ticket is left.
    NOTE: no refund is made here (refund rule for a single ticket still has to be agreed with Member 2)."""
    db.transaction([
        ("UPDATE tickets SET status = 'CANCELLED' WHERE ticket_id = %(t)s AND status = 'ACTIVE' RETURNING booking_id",
         {"t": ticket_id}, "That ticket is not active."),
        ("UPDATE bookings SET status = 'CANCELLED' WHERE booking_id = %(b)s "
         "AND NOT EXISTS (SELECT 1 FROM tickets WHERE booking_id = %(b)s AND status = 'ACTIVE')",
         {"b": booking_id}),
    ])
