/*
One row per booking in booking_payment_summary:
booking_id	service_type	payment_status
101	Camp	Paid in full
102	Camp	Outstanding
103	Boarding	Needs review
104	Boarding	Paid in full
105	Training	Needs review

Write a query returning one row per service_type with:
- Total booking count.
- Outstanding booking count.
- Known-status booking count—excluding Needs review.
*/

--12/22/26: Add runnable sample data and verify service-level percentages

--12/23/26: show both the metric and how much data remains unresolved

WITH booking_payment_summary AS (
  SELECT 101 AS booking_id, 'Camp' AS service_type,
         'Paid in full' AS payment_status
  UNION ALL
  SELECT 102, 'Camp', 'Outstanding'
  UNION ALL
  SELECT 103, 'Boarding', 'Needs review'
  UNION ALL
  SELECT 104, 'Boarding', 'Paid in full'
  UNION ALL
  SELECT 105, 'Training', 'Needs review'
)
, service_counts AS (
SELECT service_type, count(*) as Total_Bookings, 
SUM (CASE WHEN payment_status = 'Outstanding'
        THEN 1 ELSE 0 END) as Outstanding_Bookings,
SUM(CASE WHEN payment_status != 'Needs review'
         THEN 1 ELSE 0 END) AS Known_Status_Bookings,
SUM(CASE WHEN payment_status = 'Needs review'
          THEN 1 ELSE 0 END) AS Needs_Review_Bookings
FROM booking_payment_summary
GROUP BY service_type
)
SELECT
  service_type,
  Total_Bookings,
  Outstanding_Bookings,
  Known_Status_Bookings,
  100.0 * Outstanding_Bookings / NULLIF(Known_Status_Bookings, 0)
    AS pct_outstanding_known_status,
  Needs_Review_Bookings,
  100.0 * Needs_Review_Bookings / NULLIF(Total_Bookings, 0)
    AS pct_needs_review
FROM service_counts;

/*
