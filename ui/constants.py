"""Fixed lists used by several screens (they must match the database)."""
FLIGHT_STATUSES = ["Scheduled", "Delayed", "Boarding", "Departed", "Arrived", "Cancelled"]
STATUS_TARGETS = ["Delayed", "Boarding", "Departed", "Arrived", "Cancelled"]   # update_flight_status never sets 'Scheduled'
SEAT_CLASSES = ["FIRST", "BUSINESS", "PREMIUM_ECONOMY", "ECONOMY"]
DUTIES = ["Captain", "First Officer", "Purser", "Cabin Crew"]
CREW_ROLES = ["Pilot", "Purser", "Flight Attendant"]
CREW_STATUSES = ["Active", "On Leave", "Retired"]
PAYMENT_METHODS = ["CARD", "PAYPAL", "APPLE_PAY", "BANK_TRANSFER"]
