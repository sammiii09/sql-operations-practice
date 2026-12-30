"""Build a privacy-minimized Kindle activity fact table from an Amazon export.

Run locally; never commit the source exports or the generated real activity file.
Python 3.10+, standard library only.
"""
import argparse
import csv
import re
from collections import Counter, defaultdict
from datetime import date, datetime, timezone
from pathlib import Path

ASIN = re.compile(r"[A-Z0-9]{10}\Z")
COMPLETION = re.compile(r"([A-Z0-9]{10})_(\d{4}-\d{2}-\d{2})_(AUTOMATIC|MANUAL)\Z")
FIELDS = ["book_id", "book_title", "event_date", "event_type", "reading_milliseconds", "completion_method"]
SESSION_FILE = "Kindle.reading-insights-sessions_with_adjustments.csv"
COMPLETION_FILE = "Kindle.UserUniqueTitlesCompleted.csv"


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as f:
        yield from csv.DictReader(f)


def utc_time(value):
    dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if dt.tzinfo is None:
        raise ValueError("Timestamp has no offset")
    return dt.astimezone(timezone.utc)


def valid_title(title):
    return title.strip().lower() not in {"", "not available", "n/a", "unknown", "none", "null"}


def build(source, target):
    stats = Counter()
    seen_sessions = set()
    titles = {}
    events = []
    completions = defaultdict(set)

    def record_title(book_id, title, priority, observed):
        if valid_title(title):
            candidate = (priority, observed, title.strip())
            if candidate > titles.get(book_id, (-1, "", "")):
                titles[book_id] = candidate

    for row in rows(source / SESSION_FILE):
        stats["source_session_rows"] += 1
        book_id = row["ASIN"].strip()
        if not ASIN.fullmatch(book_id):
            stats["excluded_non_catalog_session_rows"] += 1
            continue
        key = (book_id, row["start_time"], row["end_time"], row["total_reading_milliseconds"])
        # Collapse duplicate representations of the same book/start/end/duration, not distinct daily sessions.
        if key in seen_sessions:
            stats["duplicate_session_rows"] += 1
            continue
        seen_sessions.add(key)
        try:
            start = utc_time(row["start_time"])
            end = utc_time(row["end_time"])
            duration = int(row["total_reading_milliseconds"])
            if end < start or duration < 0:
                raise ValueError("Invalid interval/duration")
        except (ValueError, TypeError):
            stats["invalid_session_rows"] += 1
            continue
        record_title(book_id, row["product_name"], 3, start.isoformat())
        events.append((book_id, start.date().isoformat(), "reading_session", duration, ""))
        stats["retained_session_rows"] += 1
        if duration == 0:
            stats["zero_duration_sessions"] += 1

    for row in rows(source / COMPLETION_FILE):
        stats["source_completion_rows"] += 1
        match = COMPLETION.fullmatch(row["asin_date_and_content_type"].strip())
        if not match:
            stats["excluded_non_catalog_or_unparsed_completion_rows"] += 1
            continue
        book_id, day, method = match.groups()
        try:
            date.fromisoformat(day)
        except ValueError:
            stats["invalid_completion_dates"] += 1
            continue
        completions[(book_id, day)].add(method)
        stats[f"source_completion_{method.lower()}"] += 1
        record_title(book_id, row["product_name"], 2, day)

    # Optional title fallback: membership in this export does not establish a series ID.
    relation = source / "BookRelation.csv"
    if relation.exists():
        for row in rows(relation):
            book_id = row["ASIN"].strip()
            if ASIN.fullmatch(book_id):
                record_title(book_id, row["Product Name"], 1, row["Creation Date"])

    for (book_id, day), methods in completions.items():
        method = "BOTH" if methods == {"AUTOMATIC", "MANUAL"} else next(iter(methods))
        events.append((book_id, day, "completion", "", method))
        stats[f"completion_events_{method.lower()}"] += 1
    stats["retained_completion_events"] = len(completions)
    stats["output_rows"] = len(events)
    stats["distinct_books"] = len({event[0] for event in events})
    stats["books_without_title"] = len({event[0] for event in events} - titles.keys())

    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(FIELDS)
        for book_id, day, event_type, duration, method in sorted(events, key=lambda e: (e[1], e[0], e[2], str(e[3]))):
            writer.writerow([book_id, titles.get(book_id, (0, "", ""))[2], day, event_type, duration, method])
    assert stats["output_rows"] == stats["retained_session_rows"] + stats["retained_completion_events"]
    return dict(sorted(stats.items()))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    for metric, value in build(args.input_dir, args.output).items():
        print(f"{metric}: {value:,}")
