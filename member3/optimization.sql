-- Measure operational and reporting queries on integrated data.
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_flight_status_board;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_trip_load WHERE trip_date=current_date;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM mv_monthly_route_revenue ORDER BY month,route_id;
