"""Runs every screen against the test database using the fake streamlit / psycopg in tests/fakes.

    PGHOST=... PGPORT=... PGUSER=... PGDATABASE=airport_real python tests/run_tests.py
"""
import datetime
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path[:0] = [os.path.join(ROOT, "tests", "fakes"), ROOT]

import streamlit as st  # the fake

PASS = FAIL = 0


def sql(text):
    out = subprocess.run(["psql", "-X", "-At", "-c", f"SELECT coalesce(json_agg(t),'[]') FROM ({text}) t"],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def run(render):
    try:
        render()
    except st.Rerun:
        pass


def check(name, cond, detail=""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  ok   {name}")
    else:
        FAIL += 1
        print(f"  FAIL {name} {detail}")


def fresh():
    keep = {k: v for k, v in st.session_state.items() if k in ("user", "flash")}
    st.reset()
    st.session_state.update(keep)


def exec_sql(text):
    subprocess.run(["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1", "-c", text], check=True, capture_output=True)


def go(page, tab=None):
    """Script the page's section radio, then draw the page."""
    fresh_keep = {}
    if tab:
        st.SCRIPT[f"tab_{page.TITLE}"] = tab.TITLE
    run(page.render)


def shown(kind="dataframe", minimum=1):
    return any(k == kind and int(t) >= minimum for k, t in st.LOG)


def tables():
    return len([1 for k, _ in st.LOG if k == "dataframe"])


def trip_status(trip_id):
    return sql(f"SELECT status FROM flight_trip_details WHERE trip_id={trip_id}")[0]["status"]


def reset_status(trip_id, status="Scheduled"):
    exec_sql("ALTER TABLE flight_trip_details DISABLE TRIGGER USER; "
             f"UPDATE flight_trip_details SET status='{status}' WHERE trip_id={trip_id}; ALTER TABLE flight_trip_details ENABLE TRIGGER USER")


DAY = datetime.date(2026, 12, 1)
FLIGHT = "B6247"                      # SJC -> JFK
TRIP_ID = sql(f"SELECT trip_id FROM flight_trip_details WHERE flight_number='{FLIGHT}' AND trip_date='{DAY}'")[0]["trip_id"]

print("auth")
os.environ["APP_USERS"] = ""
import auth
os.environ["APP_USERS"] = f"alice:{auth.hash_password('s3cret')},bob:{auth.hash_password('pw2')}"
check("right password", auth.verify("alice", "s3cret"))
check("wrong password", not auth.verify("alice", "nope"))
check("unknown user", not auth.verify("eve", "s3cret"))
check("empty", not auth.verify("", ""))

print("login view")
from views import login
fresh(); st.SCRIPT.update({"Username": "alice", "Password": "bad"}); st.press("submit:Log in")
run(login.render); check("bad login shows error", st.messages("error") and auth.current_user() is None)
fresh(); st.SCRIPT.update({"Username": "alice", "Password": "s3cret"}); st.press("submit:Log in")
run(login.render); check("good login sets user", auth.current_user() == "alice")

print("app routing (one shared access level)")
import app
check("six sidebar pages", list(app.PAGES) == ["Home", "Flights and Seats", "Reservations", "Flight Operations", "Crew", "Analytics"], list(app.PAGES))
for name in app.PAGES:
    st.session_state["page"] = name
    st.LOG.clear()
    run(app.main)
    check(f"{name} renders", not st.messages("error"), st.messages("error"))
st.session_state["page"] = "Home"
st.press("home_Crew"); run(app.main)
check("home shortcut opens Crew", st.session_state["page"] == "Crew")
st.press("logout"); run(app.main)
check("logout clears user", auth.current_user() is None)
fresh(); run(app.main)
check("not logged in shows login", "Sign in" in st.messages("subheader"))
st.session_state["user"] = "alice"

print("smoke: every section of every page with defaults")
for name, page in app.PAGES.items():
    if not hasattr(page, "TABS"):
        continue
    for tab in page.TABS:
        fresh()
        try:
            go(page, tab)
            check(f"{name} / {tab.TITLE}", not st.messages("error"), st.messages("error"))
        except Exception as e:
            check(f"{name} / {tab.TITLE}", False, repr(e))

import db, member2_api
import flights, reservations, flight_ops, crew, analytics
from flights import find_flight, flight_detail, schedule_board, seat_map
from reservations import new_booking, manage_booking
from flight_ops import live_board, update_status, trips, manifest
from crew import staffing_worklist, assign_remove, roster_by_trip, schedule_by_person, crew_directory
from analytics import monthly_summary, network, revenue, performance, bookings, crew_utilization

print("Flights and Seats")
fresh(); st.SCRIPT.update({"ff_from": "SJC", "ff_to": "JFK", "ff_with_date": False})
go(flights, find_flight)
check("find flight, schedule (row 2) + route", tables() == 2 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"ff_from": "SJC", "ff_to": "JFK", "ff_day": DAY})
go(flights, find_flight)
check("find flight on a date (rows 7, 10)", tables() == 2 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"ff_from": "SJC", "ff_to": "JFK", "ff_day": DAY, "ff_class": "FIRST"})
go(flights, find_flight)
check("with class filter", shown() and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"ff_from": "SJC", "ff_to": "SFO", "ff_day": DAY})
go(flights, find_flight)
check("no flights gives a message", st.messages("warning") or st.messages("info"))
fresh(); st.SCRIPT["fd_flight"] = FLIGHT
go(flights, flight_detail)
check("flight detail (rows 1, 3, 6, 4)", tables() >= 4 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"sb_airport": "SJC", "sb_day": DAY})
go(flights, schedule_board)
check("schedule board (row 5)", shown() and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"sm_flight": FLIGHT, "sm_date": DAY})
go(flights, seat_map)
check("seat map (rows 10, 8, 9)", tables() == 3 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"sm_flight": FLIGHT, "sm_date": datetime.date(2030, 1, 1)})
go(flights, seat_map)
check("date without a trip warns", st.messages("warning"))

print("Reservations: new booking")
p = sql("SELECT passenger_id, name FROM passengers p WHERE EXISTS (SELECT 1 FROM tickets k WHERE k.passenger_id=p.passenger_id) LIMIT 1")[0]
pid = p["passenger_id"]
free = sql(f"SELECT seat_id, seat_number FROM seat_map('{FLIGHT}','{DAY}') WHERE available ORDER BY seat_id LIMIT 6")
taken = sql(f"SELECT seat_id FROM seat_map('{FLIGHT}','{DAY}') WHERE NOT available LIMIT 1")[0]
fare = float(sql(f"SELECT base_fare FROM flight_trip_details WHERE trip_id={TRIP_ID}")[0]["base_fare"])
before = sql("SELECT count(*) n FROM tickets")[0]["n"]
fresh(); st.SCRIPT.update({"nb_search": str(pid), "nb_passenger": pid, "nb_from": "SJC", "nb_to": "JFK", "nb_day": DAY,
                           "nb_flight": FLIGHT, "nb_seat": free[0]["seat_id"], "nb_method": "PAYPAL"}); st.press("nb_book")
go(reservations, new_booking)
check("booking flashes success", "flash" in st.session_state and st.session_state["flash"][0] == "success", st.messages("error"))
check("ticket row created", sql("SELECT count(*) n FROM tickets")[0]["n"] == before + 1)
booking_id = int(st.session_state["flash"][1].rstrip(".").split()[-1])
row = sql(f"SELECT k.ticket_id, k.fare, k.status, p.method, p.amount FROM tickets k JOIN payments p USING (booking_id) WHERE booking_id={booking_id}")[0]
check("fare comes from the trip (row 36), method saved", float(row["fare"]) == fare and float(row["amount"]) == fare and row["method"] == "PAYPAL", row)
t1 = row["ticket_id"]
check("fare quote function", member2_api.quote_fare(TRIP_ID, free[1]["seat_id"])["fare"] == fare)
try:
    member2_api.quote_fare(TRIP_ID, 999999); bad = None
except db.DatabaseError as e:
    bad = e.message
check("quote for a foreign seat is refused", bad, bad)
try:
    member2_api.reserve(pid, TRIP_ID, taken["seat_id"], "CARD"); clash = None
except db.DatabaseError as e:
    clash = e.message
check("double booking rejected with db message", clash and "already taken" in clash, clash)
fresh(); st.SCRIPT.update({"nb_search": "zzznobody"})
go(reservations, new_booking)
check("no passenger found warns", st.messages("warning"))
new_id = member2_api.create_passenger("Test Person", "test.person@example.com", "")
check("create passenger returns id, phone empty -> NULL", isinstance(new_id, int) and sql(f"SELECT phone FROM passengers WHERE passenger_id={new_id}")[0]["phone"] is None)
fresh(); st.SCRIPT.update({"nb_search": "Test Person"})
go(reservations, new_booking)
check("new passenger can be found", not st.messages("error") and "No passenger found." not in " ".join(st.messages("warning")), st.messages("warning"))

print("Reservations: manage booking")
# second ticket in the same booking (inserted directly, to have a booking with two tickets)
exec_sql(f"INSERT INTO tickets (booking_id, passenger_id, trip_id, seat_id, fare, status) VALUES ({booking_id}, {pid}, {TRIP_ID}, {free[1]['seat_id']}, {fare}, 'ACTIVE')")
t2 = sql(f"SELECT ticket_id FROM tickets WHERE booking_id={booking_id} AND seat_id={free[1]['seat_id']}")[0]["ticket_id"]
fresh(); st.SCRIPT.update({"mb_booking": booking_id})
go(reservations, manage_booking)
check("booking panel (rows 34, 35, 29)", tables() >= 3 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"mb_booking": booking_id, "mb_ticket": t1, "mb_newseat": free[2]["seat_id"]}); st.press("mb_change")
go(reservations, manage_booking)
check("seat changed (row 27)", sql(f"SELECT seat_id FROM tickets WHERE ticket_id={t1}")[0]["seat_id"] == free[2]["seat_id"], st.messages("error"))
fresh(); st.SCRIPT.update({"mb_booking": booking_id, "mb_ticket": t1, "mb_newseat": taken["seat_id"]}); st.press("mb_change")
go(reservations, manage_booking)
check("occupied seat is refused", sql(f"SELECT seat_id FROM tickets WHERE ticket_id={t1}")[0]["seat_id"] == free[2]["seat_id"])
fresh(); st.SCRIPT.update({"mb_booking": booking_id, "mb_cancel_ticket": t2}); st.press("mb_do_cancel_ticket")
go(reservations, manage_booking)
check("cancel ticket needs the confirmation box", sql(f"SELECT status FROM tickets WHERE ticket_id={t2}")[0]["status"] == "ACTIVE")
fresh(); st.SCRIPT.update({"mb_booking": booking_id, "mb_cancel_ticket": t2, "mb_sure_ticket": True}); st.press("mb_do_cancel_ticket")
go(reservations, manage_booking)
check("one ticket cancelled (row 37), booking stays", sql(f"SELECT status FROM tickets WHERE ticket_id={t2}")[0]["status"] == "CANCELLED"
      and sql(f"SELECT status FROM bookings WHERE booking_id={booking_id}")[0]["status"] == "CONFIRMED", st.messages("error"))
fresh(); st.SCRIPT.update({"mb_booking": booking_id, "mb_cancel_ticket": t1, "mb_sure_ticket": True}); st.press("mb_do_cancel_ticket")
go(reservations, manage_booking)
check("last ticket cancelled -> booking cancelled", sql(f"SELECT status FROM bookings WHERE booking_id={booking_id}")[0]["status"] == "CANCELLED", st.messages("error"))
try:
    member2_api.cancel_ticket(t2, booking_id); bad = None
except db.DatabaseError as e:
    bad = e.message
check("cancelling an inactive ticket is refused", bad and "not active" in bad, bad)
b2 = member2_api.reserve(pid, TRIP_ID, free[3]["seat_id"], "CARD")
fresh(); st.SCRIPT.update({"mb_booking": b2, "mb_sure": True}); st.press("mb_cancel")
go(reservations, manage_booking)
check("whole booking cancelled and refunded (row 26)", sql(f"SELECT status FROM bookings WHERE booking_id={b2}")[0]["status"] == "CANCELLED"
      and sql(f"SELECT status FROM payments WHERE booking_id={b2}")[0]["status"] == "REFUNDED", st.messages("error"))
fresh(); st.SCRIPT["mb_booking"] = 999999999
go(reservations, manage_booking)
check("unknown booking warns", st.messages("warning"))
fresh(); st.SCRIPT["mb_booking"] = b2
go(reservations, manage_booking)
check("cancelled booking says so", any("already cancelled" in m for m in st.messages("info")))
print("Reservations: manage by passenger (rows 28, 29, 33)")
fresh(); st.SCRIPT.update({"mb_mode": "Passenger", "mb_text": str(pid), "mb_passenger": pid})
go(reservations, manage_booking)
check("itinerary + bookings shown", tables() >= 3 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"mb_mode": "Passenger", "mb_text": str(new_id), "mb_passenger": new_id, f"mb_phone_{new_id}": "555-7777", f"mb_name_{new_id}": "Test Renamed"})
st.press("submit:Save changes")
go(reservations, manage_booking)
check("passenger edited", sql(f"SELECT name, phone FROM passengers WHERE passenger_id={new_id}")[0] == {"name": "Test Renamed", "phone": "555-7777"}, st.messages("error"))
fresh(); st.SCRIPT.update({"mb_mode": "Passenger", "mb_text": str(new_id), "mb_passenger": new_id, f"mb_email_{new_id}": "p1@example.com"})
st.press("submit:Save changes")
go(reservations, manage_booking)
check("duplicate e-mail shows the database error", st.messages("error"), st.LOG[-5:])

print("Flight Operations")
fresh(); go(flight_ops, live_board)
check("live board (row 20)", not st.messages("error") and any(k == "metric" for k, _ in st.LOG))
T2 = sql("SELECT trip_id FROM flight_trip_details WHERE flight_number='AS310' AND trip_date='2026-12-05'")[0]["trip_id"]
D2 = datetime.date(2026, 12, 5)
fresh(); st.SCRIPT.update({"su_flight": "AS310", "su_date": D2, "su_status": "Delayed"}); st.press("su_go")
go(flight_ops, update_status)
check("status Delayed (row 14)", trip_status(T2) == "Delayed", st.messages("error"))
fresh(); st.SCRIPT.update({"su_flight": "AS310", "su_date": D2})
go(flight_ops, update_status)
check("'Scheduled' is not offered as a new status", not any("New status" in t and "Scheduled" in t for _, t in st.LOG))
fresh(); st.SCRIPT.update({"su_flight": "AS310", "su_date": D2, "su_status": "Cancelled"}); st.press("su_go")
go(flight_ops, update_status)
check("Cancelled needs the confirmation box", trip_status(T2) == "Delayed")
fresh(); st.SCRIPT.update({"su_flight": "AS310", "su_date": D2, "su_status": "Cancelled", "su_sure": True}); st.press("su_go")
go(flight_ops, update_status)
check("status Cancelled with confirmation", trip_status(T2) == "Cancelled", st.messages("error"))
reset_status(T2)
fresh(); st.SCRIPT.update({"tr_d1": DAY, "tr_d2": DAY + datetime.timedelta(days=2), "tr_status": "Scheduled", "tr_airport": "SJC"})
go(flight_ops, trips)
check("trip search (row 31)", shown() and not st.messages("error"), st.messages("error"))
n0 = sql("SELECT count(*) n FROM flight_trip_details")[0]["n"]
fresh(); st.SCRIPT.update({"tr_scope": "One flight", "tr_flight": "B6247", "tr_new_d1": datetime.date(2026, 12, 25), "tr_new_d2": datetime.date(2026, 12, 26), "tr_fare": 249.5}); st.press("tr_create")
go(flight_ops, trips)
check("create trips for one flight (row 42)", sql("SELECT count(*) n FROM flight_trip_details")[0]["n"] == n0 + 2, st.messages("error"))
new_trip = sql("SELECT base_fare, planned_arrival - planned_departure AS dur FROM flight_trip_details WHERE flight_number='B6247' AND trip_date='2026-12-25'")[0]
check("new trip has fare and flight time", float(new_trip["base_fare"]) == 249.5 and new_trip["dur"].startswith("05:30"), new_trip)
fresh(); st.SCRIPT.update({"tr_scope": "All flights", "tr_new_d1": datetime.date(2026, 12, 27), "tr_new_d2": datetime.date(2026, 12, 27)}); st.press("tr_create")
go(flight_ops, trips)
check("create trips for all flights (row 43)", sql("SELECT count(*) n FROM flight_trip_details")[0]["n"] == n0 + 14, st.messages("error"))
fresh(); st.SCRIPT.update({"tr_scope": "All flights", "tr_new_d1": datetime.date(2026, 12, 27), "tr_new_d2": datetime.date(2026, 12, 27)}); st.press("tr_create")
go(flight_ops, trips)
check("re-running skips existing trips", sql("SELECT count(*) n FROM flight_trip_details")[0]["n"] == n0 + 14, st.messages("error"))
fresh(); st.SCRIPT.update({"mf_flight": FLIGHT, "mf_date": DAY})
go(flight_ops, manifest)
check("manifest (row 38) with CSV", shown() and any(k == "download" for k, _ in st.LOG) and not st.messages("error"), st.messages("error"))

print("Crew")
fresh(); st.SCRIPT["sw_days"] = 10; st.press("sw_open")
go(crew, staffing_worklist)
check("worklist (row 40)", shown() and not st.messages("error"), st.messages("error"))
check("worklist button opens Assign / remove with the trip filled in",
      st.session_state.get("page") == "Crew" and st.session_state.get("tab_Crew") == "Assign / remove" and "ca_flight" in st.session_state, dict(st.session_state))
t3 = sql("SELECT t.trip_id, t.flight_number, t.trip_date FROM flight_trip_details t WHERE t.status='Scheduled' AND t.trip_date = '2026-12-09' "
         "AND NOT EXISTS (SELECT 1 FROM flight_crew c WHERE c.trip_id=t.trip_id) ORDER BY trip_id LIMIT 1")[0]
d3 = datetime.date.fromisoformat(t3["trip_date"])
fresh(); st.SCRIPT.update({"ca_flight": t3["flight_number"], "ca_date": d3, "ca_duty": "Captain"})
go(crew, assign_remove)
check("assign tab renders with staffing (row 21)", tables() >= 1 and not st.messages("error"), (tables(), st.LOG[-8:]))
cand = sql(f"SELECT crew_id FROM available_crew({t3['trip_id']}, 'Captain') LIMIT 1")[0]["crew_id"]
fresh(); st.SCRIPT.update({"ca_flight": t3["flight_number"], "ca_date": d3, "ca_duty": "Captain", "ca_person": cand}); st.press("ca_assign")
go(crew, assign_remove)
check("captain assigned (rows 19, 15)", sql(f"SELECT count(*) n FROM flight_crew WHERE trip_id={t3['trip_id']} AND duty='Captain'")[0]["n"] == 1, st.messages("error"))
fresh(); st.SCRIPT.update({"cr_flight": t3["flight_number"], "cr_date": d3})
go(crew, roster_by_trip)
check("roster by trip (row 17)", shown() and not st.messages("error"), st.LOG[-4:])
fresh(); st.SCRIPT.update({"sp_search": str(cand), "sp_person": cand, "sp_d1": d3, "sp_d2": d3})
go(crew, schedule_by_person)
check("schedule by person includes the last day (row 18)", tables() == 2 and not st.messages("error"), st.LOG[-4:])
fresh(); st.SCRIPT.update({"ca_flight": t3["flight_number"], "ca_date": d3, "ca_remove": cand}); st.press("ca_unassign")
go(crew, assign_remove)
check("removal needs the confirmation box", sql(f"SELECT count(*) n FROM flight_crew WHERE trip_id={t3['trip_id']}")[0]["n"] == 1)
fresh(); st.SCRIPT.update({"ca_flight": t3["flight_number"], "ca_date": d3, "ca_remove": cand, "ca_sure": True}); st.press("ca_unassign")
go(crew, assign_remove)
check("captain removed (row 16)", sql(f"SELECT count(*) n FROM flight_crew WHERE trip_id={t3['trip_id']} AND duty='Captain'")[0]["n"] == 0, st.messages("error"))
try:
    db.query("SELECT * FROM assign_crew(%(t)s,%(c)s,'Purser')", {"t": t3["trip_id"], "c": cand}); bad = None
except db.DatabaseError as e:
    bad = e.message
check("wrong duty rejected by db", bad, bad)
cm = sql("SELECT crew_id, name FROM crew WHERE status='Active' AND role='Pilot' ORDER BY crew_id LIMIT 1")[0]
fresh(); st.SCRIPT.update({"cd_search": cm["name"], "cd_airline": 1, "cd_role": "Pilot", "cd_status": "Active", "cd_person": cm["crew_id"], "cd_new_status": "On Leave"}); st.press("cd_change")
go(crew, crew_directory)
check("crew status changed (rows 39, 41)", sql(f"SELECT status FROM crew WHERE crew_id={cm['crew_id']}")[0]["status"] == "On Leave", st.messages("error"))
exec_sql(f"UPDATE crew SET status='Active' WHERE crew_id={cm['crew_id']}")
fresh(); go(crew, crew_directory)
check("directory with no search lists crew", shown(minimum=10) and not st.messages("error"), st.messages("error"))

print("Analytics")
fresh(); go(analytics, monthly_summary)
check("monthly dashboard (row 23)", any(k == "bar_chart" for k, _ in st.LOG) and any(k == "line_chart" for k, _ in st.LOG) and not st.messages("error"), st.messages("error"))
check("trips of the month table (row 22 merged) + CSV", any(k == "download" for k, _ in st.LOG), st.LOG[-5:])
fresh(); st.SCRIPT["ms_month"] = "2026-12"
go(analytics, monthly_summary)
check("another month", not st.messages("error"), st.messages("error"))
fresh(); st.press("ms_refresh"); go(analytics, monthly_summary)
check("refresh works", st.session_state.get("flash", ("",))[0] == "success", st.messages("error"))
fresh(); go(analytics, network)
check("network (row 11)", tables() == 2 and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"rv_d1": datetime.date(2026, 11, 1), "rv_d2": datetime.date(2026, 12, 31)})
go(analytics, revenue)
check("revenue by class and airline (rows 46, 47)", tables() == 2 and any(k == "bar_chart" for k, _ in st.LOG) and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"pf_d1": datetime.date(2026, 11, 1), "pf_d2": datetime.date(2026, 12, 31)})
go(analytics, performance)
check("on-time performance (row 45)", not st.messages("error"), st.messages("error"))
fresh(); go(analytics, bookings)
check("cancellation rate (row 48)", shown() and not st.messages("error"), st.messages("error"))
fresh(); st.SCRIPT.update({"cu_d1": datetime.date(2026, 11, 1), "cu_d2": datetime.date(2026, 12, 31)})
go(analytics, crew_utilization)
check("crew utilization (row 49)", shown() and not st.messages("error"), st.messages("error"))

print(f"\n{PASS} passed, {FAIL} failed")
sys.exit(1 if FAIL else 0)
