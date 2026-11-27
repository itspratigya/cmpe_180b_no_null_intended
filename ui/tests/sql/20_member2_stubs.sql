-- TEST STAND-INS for Member 2's objects (operations.txt, section 2).
CREATE OR REPLACE FUNCTION reserve_seat(p_passenger_id INT, p_trip_id INT, p_seat_id INT, p_fare NUMERIC, p_method TEXT)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE v_booking INT; v_status TEXT;
BEGIN
    SELECT status INTO v_status FROM flight_trip_details WHERE trip_id = p_trip_id;
    IF v_status IS NULL THEN RAISE EXCEPTION 'Trip % does not exist', p_trip_id; END IF;
    IF v_status NOT IN ('Scheduled', 'Delayed') THEN RAISE EXCEPTION 'Trip is % and cannot be booked', v_status; END IF;
    INSERT INTO bookings (passenger_id) VALUES (p_passenger_id) RETURNING booking_id INTO v_booking;
    BEGIN
        INSERT INTO tickets (booking_id, passenger_id, trip_id, seat_id, fare) VALUES (v_booking, p_passenger_id, p_trip_id, p_seat_id, p_fare);
    EXCEPTION WHEN unique_violation THEN
        RAISE EXCEPTION 'Seat is already taken on this trip, please select a different seat';
    END;
    INSERT INTO payments (booking_id, amount, method) VALUES (v_booking, p_fare, p_method);
    RETURN v_booking;
END $$;

CREATE OR REPLACE FUNCTION cancel_booking(p_booking_id INT) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM bookings WHERE booking_id = p_booking_id) THEN RAISE EXCEPTION 'Booking % not found', p_booking_id; END IF;
    UPDATE bookings SET status = 'CANCELLED' WHERE booking_id = p_booking_id;
    UPDATE tickets SET status = 'CANCELLED' WHERE booking_id = p_booking_id;
    UPDATE payments SET status = 'REFUNDED' WHERE booking_id = p_booking_id;
END $$;

CREATE OR REPLACE FUNCTION change_ticket_seat(p_ticket_id INT, p_new_seat_id INT) RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    UPDATE tickets SET seat_id = p_new_seat_id WHERE ticket_id = p_ticket_id AND status = 'ACTIVE';
    IF NOT FOUND THEN RAISE EXCEPTION 'Ticket % is not active', p_ticket_id; END IF;
EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'Seat is already taken on this trip, please select a different seat';
END $$;

CREATE OR REPLACE VIEW v_passenger_itinerary AS
SELECT tk.passenger_id, tk.booking_id, tk.ticket_id, t.flight_number, t.trip_date, t.planned_departure,
       r.departure_airport_code AS origin, r.arrival_airport_code AS destination,
       s.seat_number, s.class, tk.fare, tk.status AS ticket_status, b.status AS booking_status
FROM tickets tk JOIN bookings b USING (booking_id) JOIN flight_trip_details t USING (trip_id)
JOIN flights f ON f.flight_number = t.flight_number JOIN routes r ON r.route_id = f.route_id JOIN seats s ON s.seat_id = tk.seat_id;
