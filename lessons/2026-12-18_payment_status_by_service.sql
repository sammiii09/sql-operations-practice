/*
12/22/26: Added Percentages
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

--12/22/26 Practice
--Add runnable sample data and verify service-level percentages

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
SUM (CASE WHEN payment_status = 'Outstanding' THEN 1 ELSE 0 END) as Outstanding_Bookings,
SUM(CASE WHEN payment_status != 'Needs review'
         THEN 1 ELSE 0 END) AS Known_Status_Bookings
FROM booking_payment_summary
GROUP BY service_type
)
SELECT
  service_type,
  Total_Bookings,
  Outstanding_Bookings,
  Known_Status_Bookings,
  100.0 * Outstanding_Bookings / NULLIF(Known_Status_Bookings, 0)
    AS pct_outstanding_known_status
FROM service_counts;
--no known-status bookings means the percentage is unavailable, not zero.

/*
What percentage would Training return—and how does that differ from Boarding’s result?

Exactly. That denominator difference changes the result:
- Boarding: 100 × 0 / 1 = 0%—we have an eligible booking, and it isn’t outstanding.
- Training: 100 × 0 / NULLIF(0, 0) = NULL—there are no eligible bookings, so the rate is unavailable.
Final interpretation check: would it be accurate to say “Boarding has no outstanding bookings,” or should we qualify that given its Needs review row?
Yes—with “confirmed” making the claim precise:
“Boarding has no confirmed outstanding bookings: its one known-status booking is paid in full, while one other booking needs review.”

We can’t yet say that neither booking owes money.
*/
