-- Compare plans without removing integrity constraints.
BEGIN;
SET LOCAL enable_indexscan=off;
SET LOCAL enable_indexonlyscan=off;
SET LOCAL enable_bitmapscan=off;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_passenger_itinerary WHERE passenger_id=500;
ROLLBACK;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM v_passenger_itinerary WHERE passenger_id=500;
