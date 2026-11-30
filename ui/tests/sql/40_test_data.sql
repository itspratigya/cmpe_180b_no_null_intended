-- Small test data set for the real schema (6 airports, 12 flights, trips 2026-11-22 .. 2026-12-10).
INSERT INTO airports VALUES
 ('SJC','San Jose Intl','San Jose','USA','America/Los_Angeles',37.36,-121.93),
 ('SFO','San Francisco Intl','San Francisco','USA','America/Los_Angeles',37.62,-122.38),
 ('LAX','Los Angeles Intl','Los Angeles','USA','America/Los_Angeles',33.94,-118.41),
 ('SEA','Seattle-Tacoma','Seattle','USA','America/Los_Angeles',47.45,-122.31),
 ('ORD','O''Hare Intl','Chicago','USA','America/Chicago',41.98,-87.90),
 ('JFK','John F Kennedy Intl','New York','USA','America/New_York',40.64,-73.78);
INSERT INTO airlines (iata_code, name) VALUES ('AS','Alaska Airlines'),('B6','JetBlue'),('UA','United Airlines');
-- 12 aircraft, 4 per airline, 60 seats each (rows 1-2 FIRST, 3-4 BUSINESS, 5-6 PREMIUM_ECONOMY, 7-10 ECONOMY)
INSERT INTO aircraft (airline_id, registration_no, model, total_seats)
SELECT 1 + (g-1)/4, 'N' || (1000+g), CASE WHEN g % 2 = 0 THEN 'A320' ELSE 'B737-800' END, 60 FROM generate_series(1,12) g;
INSERT INTO seats (aircraft_id, seat_number, class)
SELECT a.aircraft_id, r || l,
       CASE WHEN r <= 2 THEN 'FIRST' WHEN r <= 4 THEN 'BUSINESS' WHEN r <= 6 THEN 'PREMIUM_ECONOMY' ELSE 'ECONOMY' END
FROM aircraft a, generate_series(1,10) r, unnest(ARRAY['A','B','C','D','E','F']) l;
INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES
 ('SJC','JFK',2570),('JFK','SJC',2570),('SJC','LAX',308),('LAX','SJC',308),('SFO','SEA',679),('SEA','SFO',679),
 ('SJC','ORD',1850),('ORD','SJC',1850),('SFO','JFK',2586),('JFK','SFO',2586),('LAX','SEA',954),('SEA','LAX',954);
INSERT INTO route_stops (route_id, stop_order, airport_code, stop_type, layover_minutes) VALUES (7, 1, 'SEA', 'LAYOVER', 45);
-- flights: flight i uses aircraft i; first departure 2026-12-01 (local time), different hours so nothing overlaps
INSERT INTO flights (flight_number, airline_id, aircraft_id, route_id, scheduled_departure_time, scheduled_arrival_time)
SELECT fn, ac.airline_id, ac.aircraft_id, rid,
       ((DATE '2026-12-01' + make_time(h, 0, 0)) AT TIME ZONE o.timezone),
       ((DATE '2026-12-01' + make_time(h, 0, 0)) AT TIME ZONE o.timezone) + dur * interval '1 hour'
FROM (VALUES ('B6247',1,6,5.5),('B6248',2,7,5.5),('AS310',3,8,1.0),('AS311',4,9,1.0),('AS402',5,10,2.0),('AS403',6,11,2.0),
             ('UA901',7,12,4.5),('UA902',8,13,4.5),('UA120',9,14,5.5),('UA121',10,15,5.5),('B6500',11,16,2.5),('B6501',12,17,2.5)) v(fn, rid, h, dur)
JOIN aircraft ac ON ac.aircraft_id = rid
JOIN routes r ON r.route_id = rid JOIN airports o ON o.airport_code = r.departure_airport_code;
-- the aircraft's airline must match the flight's airline (aircraft 1-4 AS, 5-8 B6, 9-12 UA): fix airline from aircraft above.
-- crew: per airline 4 captains, 4 first officers, 3 pursers, 12 flight attendants
INSERT INTO crew (airline_id, name, role)
SELECT al, 'Crew ' || al || '-' || role_name || '-' || g, role_name
FROM generate_series(1,3) al, (VALUES ('Pilot',8),('Purser',3),('Flight Attendant',12)) v(role_name, n), generate_series(1,12) g WHERE g <= n;
INSERT INTO pilots (crew_id, license_no, rank)
SELECT crew_id, 'LIC' || crew_id, CASE WHEN (row_number() OVER (PARTITION BY airline_id ORDER BY crew_id)) <= 4 THEN 'Captain' ELSE 'First Officer' END
FROM crew WHERE role = 'Pilot';
INSERT INTO passengers (name, email, phone)
SELECT 'Passenger ' || g, 'p' || g || '@example.com', '555-' || lpad(g::text, 4, '0') FROM generate_series(1,200) g;
-- trips for every flight on 19 days; past ones Arrived, future ones Scheduled
INSERT INTO flight_trip_details (flight_number, aircraft_id, trip_date, planned_departure, planned_arrival, status, base_fare,
                                 actual_departure_time, actual_arrival_time)
SELECT f.flight_number, f.aircraft_id, d::date, departure_on_date(f.flight_number, d::date),
       departure_on_date(f.flight_number, d::date) + (f.scheduled_arrival_time - f.scheduled_departure_time),
       CASE WHEN d < DATE '2026-11-25' THEN 'Arrived' ELSE 'Scheduled' END,
       100 + 20 * (ascii(right(f.flight_number, 1)) % 7),
       CASE WHEN d < DATE '2026-11-25' THEN departure_on_date(f.flight_number, d::date) END,
       CASE WHEN d < DATE '2026-11-25' THEN departure_on_date(f.flight_number, d::date) + (f.scheduled_arrival_time - f.scheduled_departure_time) END
FROM flights f, generate_series(DATE '2026-11-22', DATE '2026-12-10', interval '1 day') d;
-- tickets on ~30% of seats
CREATE TEMP TABLE tmp_sales AS
SELECT row_number() OVER () AS rn, t.trip_id, s.seat_id, 1 + (random() * 199)::int AS pid, t.base_fare, t.planned_departure
FROM flight_trip_details t JOIN seats s ON s.aircraft_id = t.aircraft_id WHERE random() < 0.3;
INSERT INTO bookings (booking_id, passenger_id, booking_date, status) SELECT rn, pid, planned_departure - interval '10 days', 'CONFIRMED' FROM tmp_sales;
INSERT INTO tickets (booking_id, passenger_id, trip_id, seat_id, fare, status) SELECT rn, pid, trip_id, seat_id, base_fare, 'ACTIVE' FROM tmp_sales;
INSERT INTO payments (booking_id, amount, method, payment_date, status) SELECT rn, base_fare, 'Card', planned_departure - interval '10 days', 'SUCCESS' FROM tmp_sales;
SELECT setval('bookings_booking_id_seq', (SELECT max(booking_id) FROM bookings));
REFRESH MATERIALIZED VIEW mv_monthly_route_revenue;
ANALYZE;
