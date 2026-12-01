-- my tests for the constraints in 01_schema.sql
-- each test tries an insert/delete and checks if it got accepted or rejected.
-- I roll everything back at the end so the data doesn't change.
--
-- psql -d airline -f tests/test_constraints.sql

BEGIN;

CREATE TEMP TABLE test_results (test_name TEXT, should_fail BOOLEAN, failed BOOLEAN, message TEXT);

CREATE FUNCTION pg_temp.run_test(test_name TEXT, sql TEXT, should_fail BOOLEAN) RETURNS void AS $$
BEGIN
    EXECUTE sql;
    INSERT INTO test_results VALUES (test_name, should_fail, false, 'accepted');
EXCEPTION WHEN OTHERS THEN
    INSERT INTO test_results VALUES (test_name, should_fail, true, SQLERRM);
END;
$$ LANGUAGE plpgsql;

-- airports
SELECT pg_temp.run_test('bad airport code', $$INSERT INTO airports VALUES ('sj1','X','X','X','America/Los_Angeles',0,0)$$, true);
SELECT pg_temp.run_test('fake timezone', $$INSERT INTO airports VALUES ('ZZZ','X','X','X','Mars/Olympus',0,0)$$, true);
SELECT pg_temp.run_test('latitude over 90', $$INSERT INTO airports VALUES ('ZZY','X','X','X','UTC',95,0)$$, true);
SELECT pg_temp.run_test('valid airport', $$INSERT INTO airports VALUES ('OAK','Oakland International','Oakland','United States','America/Los_Angeles',37.7213,-122.2208)$$, false);

-- airlines and aircraft
SELECT pg_temp.run_test('duplicate airline code', $$INSERT INTO airlines (iata_code, name) VALUES ('UA','Fake Air')$$, true);
SELECT pg_temp.run_test('duplicate tail number', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (1,'N101AA','Boeing 737-800',160)$$, true);
SELECT pg_temp.run_test('aircraft with 0 seats', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (1,'N999ZZ','Boeing 737-800',0)$$, true);
SELECT pg_temp.run_test('aircraft for airline that does not exist', $$INSERT INTO aircraft (airline_id, registration_no, model, total_seats) VALUES (9999,'N998ZZ','Boeing 737-800',160)$$, true);
SELECT pg_temp.run_test('delete airline that has planes', $$DELETE FROM airlines WHERE airline_id = 1$$, true);

-- routes and stops
SELECT pg_temp.run_test('route to same airport', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','SJC',10)$$, true);
SELECT pg_temp.run_test('route with 0 miles', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','LAX',0)$$, true);
SELECT pg_temp.run_test('route to airport that does not exist', $$INSERT INTO routes (departure_airport_code, arrival_airport_code, distance_miles) VALUES ('SJC','QQQ',100)$$, true);
SELECT pg_temp.run_test('stop at the route origin', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' LIMIT 1), 5, 'SJC', 'LAYOVER', 60)$$, true);
SELECT pg_temp.run_test('bad stop type', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 5, 'DEN', 'NAP', 60)$$, true);
SELECT pg_temp.run_test('stop order 0', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 0, 'DEN', 'LAYOVER', 60)$$, true);
SELECT pg_temp.run_test('layover over 24 hours', $$INSERT INTO route_stops VALUES ((SELECT route_id FROM routes WHERE departure_airport_code = 'SJC' AND arrival_airport_code = 'JFK' LIMIT 1), 5, 'DEN', 'LAYOVER', 2000)$$, true);

-- flights
SELECT pg_temp.run_test('flight using another airline''s plane',
    $$INSERT INTO flights VALUES ('UA9999', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'DL' LIMIT 1), 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('flight number with wrong airline code',
    $$INSERT INTO flights VALUES ('DL9999', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'UA' LIMIT 1), 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('bad flight number format', $$INSERT INTO flights VALUES ('UA-12', 3, 1, 1, '2026-12-01 08:00+00', '2026-12-01 10:00+00')$$, true);
SELECT pg_temp.run_test('overnight flight is allowed',
    $$INSERT INTO flights VALUES ('UA9998', (SELECT airline_id FROM airlines WHERE iata_code = 'UA'),
      (SELECT aircraft_id FROM aircraft JOIN airlines USING (airline_id) WHERE iata_code = 'UA' LIMIT 1), 1, '2026-12-01 23:30+00', '2026-12-02 06:10+00')$$, false);

-- seats
SELECT pg_temp.run_test('duplicate seat on same plane', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '1A', 'FIRST')$$, true);
SELECT pg_temp.run_test('bad seat class', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '99A', 'LUXURY')$$, true);
SELECT pg_temp.run_test('bad seat number format', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, 'A12', 'ECONOMY')$$, true);
SELECT pg_temp.run_test('more seats than the plane has', $$INSERT INTO seats (aircraft_id, seat_number, class) VALUES (1, '99K', 'ECONOMY')$$, true);

SELECT test_name,
       CASE WHEN failed = should_fail THEN 'PASS' ELSE 'FAIL' END AS result,
       left(message, 70) AS message
FROM test_results;

SELECT count(*) FILTER (WHERE failed = should_fail) AS passed,
       count(*) FILTER (WHERE failed <> should_fail) AS failed
FROM test_results;

ROLLBACK;
