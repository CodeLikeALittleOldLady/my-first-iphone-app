# End-to-end walkthrough and acceptance scenarios

Design walkthrough completed; these are future implementation checks, not tests already run.

| Scenario | Expected result |
|---|---|
| First launch, access granted, reminder enabled | Continue opens actual photo prompt; optional reminder permission; Today in Review |
| Reminder declined | Full permitted photo-review functionality remains available |
| Individual flag/unflag | Same photo/date/mode; single reversible button, no separate Undo bar |
| 30-shot group, 3 keepers | Explicitly flag other 27; keeper selection alone changes no flags |
| Partial group selection | Partial tap selects rest; full tap clears; photo count accurate |
| Leave unfinished review and return same day | Resume saved position and flags; still incomplete |
| Return later day | Open Today; offer previous unfinished review |
| Finish another date | Day reviewed rather than Done for today |
| Bulk flag with some flags pre-existing, then Undo | Restore only changed flags; preserve pre-existing flags |
| Close/crash/restart or power-loss interruption after bulk action | Saved pending Undo and recorded changes recover; no silent loss or false success |
| Browse another date before Undo | Undo still available; next flag-changing action invalidates it |
| New imports/access after completion | Completion remains; New appears; open additions clears their New marker |
| Further arrivals during new-photo review | New appears for further arrivals; no extra Finish requirement |
| Unflag in focused Queue viewer | Photo stays until navigation, with Flag again |
| Cancel bulk selection | No flag changes |
| Cancel cleanup before export | Preserve scope and choices for later; no deletion |
| Interrupt export | Completed batches preserved, Resume cleanup available; no auto deletion |
| Unflag backed-up photo before resuming | Excluded from eligible deletion and updated confirmation count |
| Flag more photos during paused cleanup | New flags outside fixed existing batch |
| Cancel warning/system deletion confirmation | Return safely, flags remain; no automatic deletion later |
| Protected export fails | Current batch not deleted; retry/reselect destination; no silent bypass |
| Explicit no-backup cleanup | Per-session warning and actual system confirmation; result says no backup created |
| Unknown deletion outcome | Status check, then actionable unknown state if unresolved; no invented count or blind retry |
| Successful or partial results | Separate backup/deletion/remaining counts scoped to session; Back to queue without duplicate Done |
| January 1 | New completion cycle; flags, backups, unfinished cleanup and reminders preserved |
| Limited/denied access | Honest access state, no automatic empty-day completion |

Run appropriate scenarios with accessibility settings specified in ACCESSIBILITY-ACCEPTANCE.md. Simulated failures must distinguish unavailable access from confirmed deletion.
