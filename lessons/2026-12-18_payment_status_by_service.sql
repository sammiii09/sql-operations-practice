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

WITH CTE AS (
  SELECT
    service_type,
    COUNT(*) AS total_rows,
    SUM(CASE WHEN payment_status = 'Outstanding'
             THEN 1 ELSE 0 END) AS outstanding,
    SUM(CASE WHEN payment_status <> 'Needs review'
             THEN 1 ELSE 0 END) AS known_status_bookings
  FROM `booking_payment_summary`
  GROUP BY service_type
)
SELECT
  service_type,
  total_rows,
  known_status_bookings,
  100.0 * outstanding / NULLIF(known_status_bookings, 0)
    AS pct_outstanding_known_status
FROM CTE;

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
