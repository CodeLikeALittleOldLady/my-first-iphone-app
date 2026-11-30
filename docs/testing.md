# How we test

This project is built test-first. Every checklist in an issue becomes a failing test before any code is written for it. An issue is done when its tests pass, and when any manual checks have a recorded result.

Issues that work this way carry the `test-first` label.

---

## Why test first here

Most of this app's design is rules about state, not screens:

- February 29 is its own date, in leap years and in every other year
- January 1 resets review status, but never touches flags, backups, or unfinished cleanup
- New photos on a reviewed day get a "New" marker, and the day stays reviewed
- Bulk Undo reverses only what that action changed, and lasts until the next flag change
- A resumed deletion leaves out photos unflagged since the batch was made

Rules like these can be tested before there is a single screen. Writing the test first makes each rule precise, and proves it still holds after every later change.

The rules that matter most are about failures: limited photo access, an export that stops halfway, a deletion whose outcome is unknown. Those are exactly the cases that are hard to reproduce with a real photo library, and the ones where a mistake could cost someone a photo.

---

## The four layers

| Layer | What it covers | How | Speed |
|---|---|---|---|
| **Domain** | Pure Swift rules: dates, review status, the New marker, the Undo journal, batch eligibility, result counts | Swift Testing, no photos involved | Fastest, written first |
| **Boundary** | Code that talks to Photos, iCloud, or files | Swift Testing against fakes that can be told to fail | Fast |
| **UI** | Screen flows, accessibility audits, large text | XCUITest and Xcode's accessibility audit | Slower |
| **Manual** | Things that cannot be automated honestly: VoiceOver, Voice Control, Switch Control, measured contrast, real iCloud deletion, an external drive | A person on a real device, with a recorded result | Slowest |

Most checks belong in the lower layers. Of the 26 end-to-end scenarios in the design walkthrough, 17 involve domain tests, even though many read like screen flows.

---

## Seams: what makes this possible

The app never talks to the outside world directly. It goes through small interfaces that tests can replace ([#55](../../../issues/55)):

- **Photo library.** A fake library can simulate full, limited, and denied access; photos arriving later; missing originals; and failed, cancelled, or unknown deletions
- **Review log.** An in-memory fake, so tests never touch iCloud
- **File destination.** A fake that can be unavailable, run out of space, or fail verification
- **Clock.** "Today", "a later day", and January 1 come from a clock that tests control, never straight from the system date

These seams are created with the Xcode project, because adding them later means rewriting code.

---

## Durability

Bulk Undo and cleanup progress must survive the app closing, crashing, restarting, or losing power. Power loss cannot really be tested, but a journal can: record each step before applying it, then test recovery from every point where it could stop. The journal is being designed in [#56](../../../issues/56).

A test never treats an interrupted step as a success unless the outcome can be confirmed.

---

## Manual checks

Each manual check records:

- Device
- iOS version
- Text size
- Assistive setting (for example VoiceOver, Bold Text, Reduce Motion)
- Scenario
- Result
- Failures

Concept boards and generated screenshots are design evidence only. They never count as a passed check.

---

## Where the checks come from

- [Accessibility acceptance criteria](design/ACCESSIBILITY-ACCEPTANCE.md): the testable accessibility baseline
- [End-to-end walkthrough](design/E2E-WALKTHROUGH.md): the scenarios, tracked with a layer for each in [#54](../../../issues/54)
- Each issue's own checklist

None of these checks have been run yet, because the app does not exist yet. That is the point of writing them first.
