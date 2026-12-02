-- Member 2 Database Test Cases

-- Test 1: Verify table records
SELECT 'passengers' AS table_name, COUNT(*) FROM passengers
UNION ALL
SELECT 'bookings', COUNT(*) FROM bookings
UNION ALL
SELECT 'tickets', COUNT(*) FROM tickets
UNION ALL
SELECT 'payments', COUNT(*) FROM payments;


-- Test 2: Passenger itinerary lookup
SELECT
    p.name,
    b.booking_id,
    t.ticket_id,
    t.trip_id,
    t.seat_id
FROM passengers p
JOIN bookings b ON p.passenger_id = b.passenger_id
JOIN tickets t ON b.booking_id = t.booking_id
WHERE p.passenger_id = 500;


-- Test 3: Check duplicate active seats
SELECT trip_id, seat_id, COUNT(*)
FROM tickets
WHERE status = 'ACTIVE'
GROUP BY trip_id, seat_id
HAVING COUNT(*) > 1;


-- Test 4: Verify cancelled bookings
SELECT
    b.booking_id,
    b.status AS booking_status,
    t.status AS ticket_status
FROM bookings b
JOIN tickets t ON b.booking_id = t.booking_id
WHERE b.status = 'CANCELLED';


-- Test 5: Verify payment statuses
SELECT status, COUNT(*), SUM(amount)
FROM payments
GROUP BY status;


-- Test 6: reserve and cancel using a real available seat; rollback afterward.
BEGIN;
SELECT t.trip_id,s.seat_id,t.base_fare FROM flight_trip_details t JOIN seats s USING(aircraft_id)
WHERE t.status IN ('Scheduled','Delayed','Boarding') AND t.planned_departure>now() AND t.base_fare>0
AND NOT EXISTS (SELECT 1 FROM tickets k WHERE k.trip_id=t.trip_id AND k.seat_id=s.seat_id AND k.status='ACTIVE')
ORDER BY t.trip_id,s.seat_id LIMIT 1 \gset
SELECT reserve_seat((SELECT min(passenger_id) FROM passengers),:trip_id,:seat_id,:base_fare,'CARD') AS test_booking \gset
SELECT cancel_booking(:test_booking);
SELECT b.status='CANCELLED' AND t.status='CANCELLED' AND p.status='REFUNDED' AS cancellation_pass
FROM bookings b JOIN tickets t USING(booking_id) JOIN payments p USING(booking_id) WHERE b.booking_id=:test_booking;
ROLLBACK;

-- Test 7: Verify active seats remain unique
SELECT COUNT(*) = 0 AS no_double_bookings
FROM (
    SELECT trip_id, seat_id
    FROM tickets
    WHERE status = 'ACTIVE'
    GROUP BY trip_id, seat_id
    HAVING COUNT(*) > 1
) duplicates;
