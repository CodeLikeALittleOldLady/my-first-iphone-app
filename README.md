# my-first-iphone-app

An experienced engineer builds her first iPhone app, in public, for [Code Like A Little Old Lady](https://github.com/CodeLikeALittleOldLady).

The app is small on purpose. The journey is the point: the accounts, the tools, the confusing moments, and what it feels like to come to Swift and Xcode after years of working in data engineering.

---

## What the app does

Every day, the app shows you every photo you took **on this day, across all your years**. On November 21 you see November 21, 2026, November 21, 2025, and so on back to your oldest photo. Tap the date to open a calendar and visit any other month and day, including February 29.

As you look, you flag the ones you no longer want: the twenty near-identical shots, the old screenshots, the blurry ones. Flagged photos are not deleted. They go into an album called **Cleanup Queue**.

Bursts and groups of near-identical photos taken close together appear as one stacked tile. Open it to swipe through the photos, pick your keepers, and flag the rest. A group is only a hint: nothing is flagged or deleted just because it belongs to one.

Whenever you are ready, a guided cleanup exports the flagged photos in smaller batches. By default, each batch is saved and checked before you are offered the choice to delete it, and you can stop and come back later. Year end is a suggested rhythm, not a deadline. Flags stay put until you remove them, so flagging for years without deleting anything is fine too.

A little each day, and a deliberate cleanup when you choose.

### Before and after

| Before | After |
|---|---|
| Cleanup is one huge job you face once a year, so you avoid it | Cleanup is a few minutes a day, made while you still remember the moment |
| Deleting happens in a hurry, one photo at a time | Deleting happens only when you choose, batch by batch, with the whole picture in view |
| Once it's gone, it's gone | By default, every batch is saved and verified before you can delete it, just in case |
| Miss a day and you lose track | A calendar shows which days are reviewed, in progress, or waiting. No streaks, no guilt |
| Twenty shots of the same sunset, scattered through the day | Bursts and near-identical shots shown together, so you choose the keepers |

### Why build it when apps like this exist?

There are plenty of photo cleaner apps with an "On This Day" feature. This one exists because building it is the lesson. It also has one deliberate twist: **flag freely, keep a copy, clean up deliberately.** Most cleaners delete as you swipe.

---

## How it works

The app has no server and no account. Its core state lives in two places Apple already syncs across your devices.

```mermaid
flowchart TB
    app["iPhone app<br/>review, calendar, reminders"]
    photos["iCloud Photos<br/>Cleanup Queue album:<br/>what to delete"]
    log["iCloud key-value store<br/>Review log:<br/>which days are done"]
    app <--> photos
    app <--> log
```

Each store has exactly one job:

- **The Cleanup Queue album** answers *what* to delete. It lives in your Photos library, so your flags survive even if the app is deleted.
- **The review log** answers *when* you looked. It is one entry per year, holding the set of month-days you have finished.

```
"reviewed-2027": ["01-01", "01-02", "01-04", ...]
```

### A day is reviewed once per year, not once forever

November 21 next year will include the photos you take this November 21, so it needs a fresh look. That is why the review log is keyed by year.

The January 1 reset only affects review status. Your flags, backups, unfinished cleanups, and reminder settings all carry over.

### More state, still being designed

The agreed design adds state beyond these two stores: where you left off, dates in progress, keeper choices within groups, and cleanup batch progress. Where that state lives and how it syncs is still open ([#48](../../issues/48)).

---

## Design decisions

| Decision | Why |
|---|---|
| Flag into an album instead of deleting | Safe, reversible, and syncs on its own |
| Backup before delete, on by default: originals saved, then verified | Like a shredding bag, things wait before they are destroyed. If an export fails, nothing in that batch is deleted. What "verified" means for each destination is still being investigated ([#47](../../issues/47)) |
| Backup can be turned off, but only in a Danger Zone setting with its own confirmation | It is your library. Every cleanup then says "Backup protection is off", and deleting without a backup warns you with the exact photo count and that deletion reaches every device using iCloud Photos, before Apple's confirmation. Changing the setting never deletes anything by itself, and a failed export is never quietly turned into a no-backup deletion |
| Cleanup anytime, no deadline | Year end is a suggestion. Flags stay until you remove them, with no pressure to delete |
| Export in smaller, resumable batches | A whole year at once is large and fragile. Batches can be saved, checked, and resumed |
| Delete only by explicit choice, with the system confirmation | Exporting never deletes anything on its own. Deleted photos also stay in Recently Deleted for 30 days |
| February 29 is always its own date in the calendar | Leap-day photos stay reachable every year without being mixed into February 28 |
| Show bursts and near-identical shots as one stack, with keeper selection, but never flag them automatically | Swiping through a group makes choosing easy, and the decision stays yours. How groups are detected is still being investigated ([#43](../../issues/43)) |
| Days with no photos mark themselves reviewed, but only after a complete query | A failed load or limited photo access must never look like an empty day |
| One reversible flag button per photo; Undo only for bulk actions | Flagging never jumps to another photo, mode, or date, so you always see what you just did |
| Bulk Undo has no timer and survives a restart, until your next flag change | A disappearing toast is easy to miss. Undo only reverses what that action changed, never flags you set earlier |
| A partly selected group shows a minus sign and a count, such as "3 of 8 selected" | Counts are always photos, not tiles, so you know exactly what an action will touch |
| New photos on a reviewed day get a "New" marker, and the day stays reviewed | You only look at the additions, without redoing the day |
| Stop anytime. The same day picks up where you left off; a later day opens Today and offers to continue | Leaving should never cost you progress, and it should never pressure you either |
| "Done for today" only on today's date; "Day reviewed" on any other | The words should match the day you are actually looking at |
| Cleanup results never invent numbers | Backed-up, deleted, and still-queued counts are reported separately. If a deletion was interrupted, the app checks what actually happened before offering anything else, and never offers a blind retry |
| At the largest text sizes, the layout rearranges instead of shrinking | Mode choices stack, the grid gets fewer columns, and the calendar becomes a full-height sheet |
| Diagnostics stay on the phone, and add detail only when something fails | Problems can be understood without collecting anyone's data, and TestFlight behaves exactly like the shipped app |
| A calendar instead of a catch-up list | You can visit any day, in any order, without a backlog counting against you |
| Reminders are individual dated notifications | A repeating notification cannot skip the one day you already finished |
| iPhone first | A Mac version can reuse the same core logic later |

---

## Privacy

The app has no server, no account, and no analytics service. **Nothing leaves your phone unless you send it.**

- Your photos only go where you send them: when you clean up, you choose where the exported batches are saved, such as a folder in Files or an attached drive
- Finding groups of similar photos happens on your device
- The app keeps a diagnostics log on your phone, with counts and outcomes only, never photos, file names, or locations. You can preview it, share it if you choose, or delete it, in Settings → About & privacy → Diagnostics

How diagnostics work, including the extra detail recorded only when something fails, is in [docs/telemetry.md](docs/telemetry.md).

---

## Design

The current design lives in [docs/design](docs/design). The design is on revision 3. Read it in this order:

1. [DECISIONS-v3](docs/design/DECISIONS-v3.md): the latest agreed decisions and what is still open
2. [Design handoff](docs/design/DESIGN-HANDOFF.md): the full design and all fifteen concept boards
3. [Accessibility acceptance criteria](docs/design/ACCESSIBILITY-ACCEPTANCE.md): the testable baseline
4. [End-to-end walkthrough](docs/design/E2E-WALKTHROUGH.md): scenarios, including cancelling and coming back

The fifteen boards cover the main screen, burst review, the calendar sheet, cleanup batches, onboarding, everyday states, Settings, the photo viewer, bulk selection, photo access, the no-backup warning, cleanup results, cleanup recovery, unconfirmed status, and large text. The written decisions override any text, counts, or control styling in the images. [CHANGES-v2](docs/design/CHANGES-v2.md) and [CHANGES-v3](docs/design/CHANGES-v3.md) record what changed at each revision.

A [usability, accessibility and App Review assessment](docs/design/USABILITY-ACCESSIBILITY-REVIEW.md) adds findings on destructive-action wording, large text, touch targets, VoiceOver, contrast, and submission preparation. Revision 3 settled many of its recommendations. The rest stay proposals until decided. The walkthrough scenarios are a test plan in [#54](../../issues/54); none have been run yet, because there is no app yet.

Still open: keeping or discarding a selection when you change date or mode, where bulk Undo appears after a restart, manual completion under limited photo access, where extra state is stored, export verification, and checking accessibility in the real app. See [#48](../../issues/48) and [#47](../../issues/47).

---

## How we test

This app is built **test-first**. Every checklist in an issue becomes a failing test before any code is written for it, and an issue is done when its tests pass. Issues that work this way carry the `test-first` label.

Tests come in four layers:

- **Domain:** pure Swift rules, such as dates, review status, the "New" marker, bulk Undo, and cleanup counts. Fast, and written first
- **Boundary:** code that talks to Photos, iCloud, or files, tested against fakes that can be told to fail
- **UI:** screen flows, accessibility audits, and the largest text sizes
- **Manual:** checks on a real device that cannot be automated honestly, such as VoiceOver and real iCloud deletion

The fakes and an injectable clock ([#55](../../issues/55)) let the hardest rules be tested first: limited photo access, an export that stops halfway, a deletion whose outcome is unknown, and January 1. The details are in [docs/testing.md](docs/testing.md), telemetry is covered in [docs/telemetry.md](docs/telemetry.md), and the end-to-end scenarios, each tagged with its layer, are tracked in [#54](../../issues/54).

---

## Follow along

The work is tracked in this repo, one milestone per episode of the series:

1. The idea, and the twenty apps that beat me to it
2. Designing before coding
3. Hello, Xcode
4. The core logic, test first
5. My first SwiftUI screen
6. Reminders
7. Day one, January 1

Issue labels:

- `build`: work on the app
- `journey`: setup, accounts, tools, and confusing moments worth writing about
- `episode`: writing and publishing a post
- `side-quest`: optional deep dives into the code
- `later`: after January 1, such as sharing with friends and family through TestFlight

---

## Status

Building. The Xcode project exists, with three test targets (Domain, Boundary and UI) and placeholder tests. The app itself still shows only "Hello, world!". Xcode Cloud builds and tests every push to `dev` and every pull request into it, and reports coverage to Codecov. Next is the core logic, test first (Episode 4).

## License

[MIT](LICENSE)
