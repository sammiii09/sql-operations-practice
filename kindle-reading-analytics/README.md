# Kindle reading behavior & completion evidence | SQL case study

## Business question

How can event-level usage and imperfect completion signals be transformed into trustworthy engagement reporting? In this single-reader case study, I used a personal Amazon Kindle export as an analogue for product-usage and customer-retention analytics.

**The most important finding:** absence of a completion signal is not proof of abandonment. Automatic and manual status updates must be considered together without double-counting the same book and date. Manual dates may reflect when a reader corrected a status rather than when they actually finished the book.

## Source and quality checks

The workflow validates session intervals, excludes noncatalog records, preserves zero-duration telemetry, and deduplicates multiple status records for the same book and date. The workflow is intended to reconcile source records to retained fact rows and quantify completion evidence by capture method.

To protect the account owner's privacy, all source exports, actual counts, individual reading history, book titles, device metadata, personal document identifiers, and project identifiers are intentionally excluded from this public case study. The demo CSV and all published example results are entirely synthetic.

## Model

One compact activity fact table supports both usage and completion analysis. The reading-session grain is a distinct catalog book/start/end/duration tuple; the completion grain is one catalog book and recorded date, with both capture methods retained as `BOTH` when applicable. Dates are UTC calendar days; source timestamps are used only for session validation and deduplication. The book title is a canonical nullable label derived from available source metadata, and the book ID is the join key.

| Column | BigQuery type | Definition |
|---|---|---|
| `book_id` | STRING | Catalog ASIN; synthetic IDs in demo |
| `book_title` | STRING | Canonical book title; nullable |
| `event_date` | DATE | Session start date UTC or recorded completion date |
| `event_type` | STRING | `reading_session` or `completion` |
| `reading_milliseconds` | INT64 | Recorded session duration; null for completion events |
| `completion_method` | STRING | `AUTOMATIC`, `MANUAL`, `BOTH`; null for sessions |

### Reproduce the pipeline

1. Use Python 3.10+ and run `python build_dataset.py --input-dir /path/to/private/exports --output reading_activity.csv`. Required source files: `Kindle.reading-insights-sessions_with_adjustments.csv` and `Kindle.UserUniqueTitlesCompleted.csv`. Optional title fallback: `BookRelation.csv`. The builder excludes noncatalog IDs, validates session intervals, collapses duplicate session records and combines completion signals.
2. In BigQuery, create a **private** dataset named `kindle_portfolio`, then load the output CSV as table `reading_activity`. Use the schema above, skip one header row, and keep all fields nullable. For a public/reproducible test, use `demo_reading_activity.csv` instead; never upload the real personal dataset to a public repository.
3. In the BigQuery editor, select the project containing the dataset and execute individual statements in [`analysis.sql`](analysis.sql). The queries are written in GoogleSQL.

### Analysis exercises

- **Data quality:** reconcile event rows, distinct books, zero-duration telemetry and invalid field combinations.
- **Monthly engagement:** calculate recorded reading hours, active days and distinct catalog books; compare previous observed month with `LAG`.
- **Completion evidence:** compare automatic-only, manual-only and both-method events by year using conditional aggregation and `SAFE_DIVIDE`.
- **Book-level behavior:** aggregate reading and completion events, rank observed duration using `DENSE_RANK`, and calculate an observed time-to-first-completion proxy with date arithmetic.
- **Coverage:** distinguish the share of books with completion evidence from a true completion rate.

The synthetic demo should return 8 event rows, 4 books, 5 sessions (4 positive-duration sessions), 3 completion book-day events, and zero invalid event rows. January has 3.50 recorded reading hours; February has 0.75. Two of three books with positive-duration reading have completion evidence (66.7%).

## Limitations

- One reader is not a representative cohort; this demonstrates analytical methods, not conclusions about the Kindle customer population.
- The export has observation boundaries, missing titles and zero-duration telemetry. A book without recorded completion evidence may still have been finished. Observed reading-to-completion duration is not necessarily elapsed time to finish a book.
- Recorded reading duration is the exported telemetry measure, not a guarantee of uninterrupted active reading; overlapping or adjusted sessions can occur.
- Series-level churn is outside this case study; it would require a trustworthy book-to-series key and installment order. No series membership or installment order is fabricated.
- The preparation script was tested locally; BigQuery execution is a separate verification step.

