# Revision 3 — agreed decisions

2026-11-29. Full design handoff update, covering the five-item follow-up. This document takes precedence over older review recommendations and illustrative screenshot copy. No application code, issues, commits or pushes were made here.

## No-backup warning

With ZIP protection off, each cleanup prominently shows Backup protection is off. Offer Back up and delete or Delete without backup. The latter shows Delete N photos without a backup?, states that this app has not saved a backup for those photos, and explains iCloud Photos synced-device deletion effects. Keep photos cancels with flags and selections preserved. Continue without backup opens Apple's real deletion confirmation. Cancelling that confirmation returns to the summary without changing flags. Disabling the setting alone never deletes anything. Never silently turn an export failure into no-backup deletion.

## Results and recovery

- Results separately report backed-up count, confirmed deleted-from-Photos count and still-queued count for this cleanup's scope. These are not three additive categories. Other queued photos remain outside these counts.
- Completed results have one Back to queue action, with View backup only where a verified backup exists. Partial results offer Review remaining photos, View backup when applicable, and Back to queue. No duplicate Done action.
- No-backup results explicitly say No backup created for this cleanup. Never show a nonexistent backup card.
- Recovery answers what stopped, what happened to this batch, and what to do next. Distinguish earlier completed batches from the current batch. Do not globally say nothing was deleted when earlier batches were deleted.
- Destination unavailable: retry or choose location, with Back to queue.
- Storage failure: identify phone/destination only when known; retry, choose location where appropriate, or return. Do not invent a cause.
- Unavailable originals: preserve prepared work; retry missing originals or finish later. Keep the batch together initially rather than silently splitting it.
- Verification failure: mark Not verified, prevent protected-path deletion; offer Retry backup, choose location, or return.
- An interrupted deletion with unknown outcome first checks status. It must not invent deleted/remaining counts, infer deletion from inaccessible assets, or offer a blind repeat deletion.
- If checking cannot complete, replace the spinner with We couldn’t confirm photo status, Try checking again and Back to queue. Preserve progress. The backup card in board 14 is conditional: on no-backup path omit it, state no backup was created, and promise only saved cleanup progress.
- Retry only unfinished work; preserve completed backups and confirmed outcomes. Check/retry mechanics and exact causes require engineering validation. The 180/20 result is an illustrative reconciled outcome, not a claim that a single Photos deletion transaction necessarily partly succeeds.

## End-to-end stop and return

- Same-day return resumes review position. A later-day return opens Today with an option to Continue [unfinished date] review.
- Stopping review preserves flags, position and incomplete status. Completion remains explicit and date-aware.
- Before export: preserve cleanup scope/destination; on return recheck availability and current membership.
- During export: preserve completed batches and unfinished status; Settings offers Resume cleanup. Do not interrupt daily review with forced cleanup.
- After verification: preserve backup and require a fresh explicit deletion action. Successful export does not schedule automatic deletion.
- Cancellation at either deletion confirmation leaves photos queued. Returning never restarts deletion automatically.
- Before resumed deletion recheck current flags: exclude photos unflagged since the snapshot. Newly flagged photos stay outside that batch. Recompute displayed count and ensure the confirmation covers only current eligible items.
- Unknown deletion outcome must be reconciled before further deletion of that batch.

## Large-text reflow

At accessibility sizes stack the two mode choices vertically, use two-column photo grid where appropriate, and expand calendar to a full-height scrollable sheet with fewer day columns. Month/day semantics remain unchanged; no year or weekday headings. Allow main-screen upper controls to scroll with photos, keeping Finish review reachable without obscuring content. Standard-size canonical segmented control remains unchanged. Board 15 demonstrates direction, not measured compliance or fixed point sizes/column counts at every size.

## Partial group selection

- None: empty selection circle.
- Some: minus indicator and count such as 3 of 8 selected.
- All: checkmark and 8 selected.
- Tapping a partly selected group selects the remaining members; tapping a fully selected group clears selection.
- Selection is temporary. No flags change until the explicit bulk action. Count individual photos, not tiles. This is distinct from group keeper choice and Apple Photos Favorites.

## Durable bulk Undo

- No countdown. Browsing photos or dates does not discard Undo.
- Latest bulk Undo remains until the next flag-changing action, including an individual flag change or a new bulk action. Undo itself consumes that pending operation.
- Undo reverses only changes made by that operation, never pre-existing flags. Store actual changed membership, not just requested selection.
- Both the bulk action and recovery information must survive app closure, crash, restart and power loss. Durably retain pending Undo; do not replace it with an ephemeral toast-only mechanism.
- Relaunch must make saved Undo discoverable. Exact placement across navigation still needs layout detail; availability and durability are approved requirements.
- Backend atomicity/reconciliation must be investigated. Do not claim complete success if interrupted application or restoration cannot be confirmed.

## New photos after completion

- Newly available photos, including imports or newly granted access, add a New/New photos marker without clearing the date's completed status.
- Review new photos opens only those additions. Entering that review clears the marker for the additions included, not a second Finish requirement. Persist flag/unflag choices normally; completion stays set.
- If further additions arrive after entering, show New again for those additions. Do not clear arrivals outside the opened set.
- Clearing New on entry does not claim each new item was inspected. This is explicitly the agreed lightweight behavior, even if the person leaves midway.

## Remaining open details (do not silently implement assumptions)

- Selection retention/discard when changing date or mode during selection.
- Durable Undo placement across dates/relaunch and cross-device conflicts; partially applied bulk operations and unavailable items during Undo.
- Queue viewer position counter while an unflagged current photo is temporarily retained.
- Limited-access manual completion and supported album/permission-management capabilities.
- Export verification contract, full original resource/metadata coverage, batch sizing, background constraints and temporary storage.
- Exact native layout, localization, appearance variants and accessibility verification.

## Backlog instructions

Reconcile existing issues, including #43 where relevant; do not duplicate. Add acceptance criteria from ACCESSIBILITY-ACCEPTANCE.md and scenarios from E2E-WALKTHROUGH.md. Mark recommendations from the original review as resolved only where these decisions resolve them. Optional Next queued day navigation and selection-discard behavior remain proposals. No app code requested.
