-- GoogleSQL (BigQuery). Create dataset kindle_portfolio and load reading_activity.csv
-- into table reading_activity using the schema in README.md. Select/run one query at a time.
-- The default query project must be the project containing that dataset.

-- 1. QA: reconcile events, missing fields, positive reading, and completion evidence.
SELECT
  COUNT(*) AS event_rows,
  COUNT(DISTINCT book_id) AS distinct_books,
  COUNTIF(event_type = 'reading_session') AS session_rows,
  COUNTIF(event_type = 'reading_session' AND reading_milliseconds > 0) AS positive_sessions,
  COUNTIF(event_type = 'completion') AS completion_book_day_events,
  COUNTIF(book_id IS NULL OR event_date IS NULL OR event_type IS NULL
    OR event_type NOT IN ('reading_session', 'completion')
    OR (event_type = 'reading_session' AND (reading_milliseconds IS NULL OR reading_milliseconds < 0 OR completion_method IS NOT NULL))
    OR (event_type = 'completion' AND (reading_milliseconds IS NOT NULL OR completion_method IS NULL OR completion_method NOT IN ('AUTOMATIC', 'MANUAL', 'BOTH')))) AS invalid_event_rows
FROM `kindle_portfolio.reading_activity`;

-- 2. Monthly activity with a window function. Missing months are not invented as zeros.
WITH monthly AS (
  SELECT
    DATE_TRUNC(event_date, MONTH) AS month,
    ROUND(SUM(IF(event_type = 'reading_session', reading_milliseconds, 0)) / 3600000.0, 2) AS recorded_reading_hours,
    COUNT(DISTINCT IF(event_type = 'reading_session' AND reading_milliseconds > 0, event_date, NULL)) AS active_reading_days,
    COUNT(DISTINCT IF(event_type = 'reading_session' AND reading_milliseconds > 0, book_id, NULL)) AS books_with_positive_reading,
    COUNT(DISTINCT IF(event_type = 'completion', book_id, NULL)) AS books_with_completion_evidence
  FROM `kindle_portfolio.reading_activity`
  GROUP BY month
)
SELECT *, LAG(recorded_reading_hours) OVER (ORDER BY month) AS prior_observed_month_hours
FROM monthly
ORDER BY month;

-- 3. Completion capture: compare automatically and manually recorded book-day events.
-- BOTH counts once in the denominator, and counts as evidence of both capture methods.
SELECT
  EXTRACT(YEAR FROM event_date) AS completion_year,
  COUNT(*) AS completion_book_day_events,
  COUNTIF(completion_method = 'AUTOMATIC') AS automatic_only,
  COUNTIF(completion_method = 'MANUAL') AS manual_only,
  COUNTIF(completion_method = 'BOTH') AS both_methods,
  ROUND(SAFE_DIVIDE(COUNTIF(completion_method IN ('MANUAL', 'BOTH')), COUNT(*)) * 100, 1) AS pct_with_manual_evidence
FROM `kindle_portfolio.reading_activity`
WHERE event_type = 'completion'
GROUP BY completion_year
ORDER BY completion_year;

-- 4. Book-level behavior. Completion absence is unknown, not abandonment.
WITH book_summary AS (
  SELECT
    book_id,
    MAX(book_title) AS book_title,
    MIN(IF(event_type = 'reading_session' AND reading_milliseconds > 0, event_date, NULL)) AS first_observed_reading_day,
    MAX(IF(event_type = 'reading_session' AND reading_milliseconds > 0, event_date, NULL)) AS last_observed_reading_day,
    MIN(IF(event_type = 'completion', event_date, NULL)) AS first_observed_completion_day,
    COUNT(DISTINCT IF(event_type = 'reading_session' AND reading_milliseconds > 0, event_date, NULL)) AS active_reading_days,
    ROUND(SUM(IF(event_type = 'reading_session', reading_milliseconds, 0)) / 3600000.0, 2) AS recorded_reading_hours
  FROM `kindle_portfolio.reading_activity`
  GROUP BY book_id
)
SELECT *,
  IF(first_observed_completion_day IS NULL, 'No completion evidence', 'Completion evidence recorded') AS completion_evidence,
  IF(first_observed_completion_day >= first_observed_reading_day,
    DATE_DIFF(first_observed_completion_day, first_observed_reading_day, DAY), NULL) AS observed_days_to_first_completion,
  DENSE_RANK() OVER (ORDER BY recorded_reading_hours DESC) AS reading_hours_rank
FROM book_summary
ORDER BY reading_hours_rank, book_id;

-- 5. Capture coverage among books with positive observed reading (not true completion rate).
WITH book_flags AS (
  SELECT book_id,
    LOGICAL_OR(event_type = 'reading_session' AND COALESCE(reading_milliseconds, 0) > 0) AS has_reading,
    LOGICAL_OR(event_type = 'completion') AS has_completion_evidence
  FROM `kindle_portfolio.reading_activity`
  GROUP BY book_id
)
SELECT COUNTIF(has_reading) AS books_with_positive_reading,
  COUNTIF(has_reading AND has_completion_evidence) AS books_with_completion_evidence,
  ROUND(SAFE_DIVIDE(COUNTIF(has_reading AND has_completion_evidence), COUNTIF(has_reading)) * 100, 1) AS completion_evidence_coverage_pct
FROM book_flags;
