CREATE FUNCTION public.cancel_booking(p_booking_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN

    UPDATE bookings
    SET status = 'CANCELLED'
    WHERE booking_id = p_booking_id
      AND status = 'CONFIRMED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found or already cancelled';
    END IF;

    UPDATE tickets
    SET status = 'CANCELLED'
    WHERE booking_id = p_booking_id;

    UPDATE payments
    SET status = 'REFUNDED'
    WHERE booking_id = p_booking_id
      AND status = 'SUCCESS';

END;
$$;

CREATE FUNCTION public.change_ticket_seat(p_ticket_id integer, p_new_seat_id integer) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN

    IF p_new_seat_id IS NULL OR p_new_seat_id <= 0 THEN
        RAISE EXCEPTION 'Invalid seat ID';
    END IF;

    UPDATE tickets t
    SET seat_id = p_new_seat_id
    FROM bookings b
    WHERE t.ticket_id = p_ticket_id
      AND t.booking_id = b.booking_id
      AND t.status = 'ACTIVE'
      AND b.status = 'CONFIRMED';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Active ticket not found';
    END IF;

END;
$$;

CREATE FUNCTION public.reserve_seat(p_passenger_id integer, p_trip_id integer, p_seat_id integer, p_fare numeric, p_method character varying) RETURNS integer
    LANGUAGE plpgsql
    AS $$
DECLARE
    new_booking_id INT;
BEGIN

    IF p_fare IS NULL OR p_fare <= 0 THEN
        RAISE EXCEPTION 'Invalid fare';
    END IF;

    PERFORM 1 FROM flight_trip_details WHERE trip_id=p_trip_id AND status IN ('Scheduled','Delayed','Boarding') AND planned_departure>now() FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Trip is not open for booking'; END IF;

    INSERT INTO bookings (passenger_id, status)
    VALUES (p_passenger_id, 'CONFIRMED')
    RETURNING booking_id INTO new_booking_id;

    INSERT INTO tickets (
        booking_id,
        passenger_id,
        trip_id,
        seat_id,
        fare,
        status
    )
    VALUES (
        new_booking_id,
        p_passenger_id,
        p_trip_id,
        p_seat_id,
        p_fare,
        'ACTIVE'
    );

    INSERT INTO payments (
        booking_id,
        amount,
        method,
        status
    )
    VALUES (
        new_booking_id,
        p_fare,
        p_method,
        'SUCCESS'
    );

    RETURN new_booking_id;

END;
$$;
CREATE OR REPLACE FUNCTION validate_ticket_aircraft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    PERFORM 1 FROM flight_trip_details WHERE trip_id=NEW.trip_id FOR SHARE;
    IF NOT EXISTS (SELECT 1 FROM flight_trip_details t JOIN seats s ON s.aircraft_id=t.aircraft_id WHERE t.trip_id=NEW.trip_id AND s.seat_id=NEW.seat_id) THEN
        RAISE EXCEPTION 'Seat does not belong to this flight aircraft';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER trg_ticket_aircraft BEFORE INSERT OR UPDATE OF trip_id, seat_id ON tickets FOR EACH ROW EXECUTE FUNCTION validate_ticket_aircraft();
CREATE OR REPLACE FUNCTION protect_ticket_aircraft() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM tickets t JOIN seats s USING(seat_id) WHERE t.trip_id=NEW.trip_id AND s.aircraft_id<>NEW.aircraft_id) THEN
        RAISE EXCEPTION 'Aircraft change conflicts with existing tickets';
    END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER trg_protect_ticket_aircraft BEFORE UPDATE OF aircraft_id ON flight_trip_details FOR EACH ROW EXECUTE FUNCTION protect_ticket_aircraft();
CREATE OR REPLACE VIEW v_passenger_itinerary AS
SELECT p.passenger_id,p.name,b.booking_id,b.booking_date,b.status AS booking_status,t.ticket_id,t.trip_id,t.seat_id,t.fare,t.status AS ticket_status,ft.flight_number,ft.planned_departure,ft.planned_arrival,s.seat_number
FROM passengers p JOIN bookings b USING(passenger_id) JOIN tickets t ON t.booking_id=b.booking_id AND t.passenger_id=p.passenger_id JOIN flight_trip_details ft USING(trip_id) JOIN seats s USING(seat_id);
