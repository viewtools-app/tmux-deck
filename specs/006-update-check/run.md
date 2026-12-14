# 006 run

Status: built, review fixes in progress

## Decisions
- 2026-12-14: opt-in GitHub Releases check, off by default (owner).
- 2026-12-14: the check time is saved whenever GitHub answered, whatever the status, so a missing or blocked Release is not polled hourly (review M1). Only a request without an HTTP response is retried hourly.
- 2026-12-14: a found update is not persisted across relaunch (review M2); the next due check finds it again. Accepted for 1.1.
- 2026-12-14: the deploy steps now include publishing a GitHub Release, because `releases/latest` ignores bare tags (review M3).
