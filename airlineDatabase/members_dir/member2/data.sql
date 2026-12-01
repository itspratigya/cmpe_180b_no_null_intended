-- Synthetic integrated reservations; never load old mock trip/seat IDs.
\if :{?reservation_count}
\else
  \set reservation_count 1000
\endif
BEGIN;
INSERT INTO passengers(name,email,phone)
SELECT 'Passenger '||n,'passenger'||n||'@example.com',NULL FROM generate_series(1,:reservation_count) n;
WITH chosen AS (
 SELECT t.trip_id,s.seat_id,t.base_fare,row_number() OVER(ORDER BY t.trip_id,s.seat_id) AS n
 FROM flight_trip_details t JOIN seats s USING(aircraft_id)
 WHERE t.status IN ('Scheduled','Delayed','Boarding') AND t.planned_departure>now() AND t.base_fare>0
 ORDER BY t.trip_id,s.seat_id LIMIT :reservation_count
), people AS (SELECT passenger_id,row_number() OVER(ORDER BY passenger_id) n FROM passengers)
SELECT reserve_seat(p.passenger_id,c.trip_id,c.seat_id,c.base_fare,'CARD'::varchar) FROM chosen c JOIN people p USING(n);
-- Historical bookings for reporting; use actual arrived trips, not mock keys.
CREATE TEMP TABLE history_sales ON COMMIT DROP AS
SELECT t.trip_id,s.seat_id,t.base_fare,t.planned_departure - interval '7 days' AS sold_at,
       (SELECT min(passenger_id) FROM passengers) AS passenger_id,
       nextval('bookings_booking_id_seq')::int AS booking_id
FROM flight_trip_details t JOIN seats s USING(aircraft_id)
WHERE t.status='Arrived' AND t.base_fare>0 ORDER BY t.trip_id,s.seat_id LIMIT :reservation_count;
INSERT INTO bookings(booking_id,passenger_id,booking_date,status) SELECT booking_id,passenger_id,sold_at,'CONFIRMED' FROM history_sales;
INSERT INTO tickets(booking_id,passenger_id,trip_id,seat_id,fare,status) SELECT booking_id,passenger_id,trip_id,seat_id,base_fare,'ACTIVE' FROM history_sales;
INSERT INTO payments(booking_id,amount,method,payment_date,status) SELECT booking_id,base_fare,'CARD',sold_at,'SUCCESS' FROM history_sales;
COMMIT;
ANALYZE passengers,bookings,tickets,payments;
