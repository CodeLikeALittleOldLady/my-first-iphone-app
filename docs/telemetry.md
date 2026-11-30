# Telemetry

This app keeps a record of how it behaves, so problems can be understood and fixed. It never collects anyone's data to do it.

## The rule

**Nothing leaves the phone unless the person shares it.** This holds in every build: development, TestFlight, and production.

---

## Before and after

| Before | After |
|---|---|
| Telemetry means data quietly flows from users to the developer | Telemetry is a record the person owns. The app keeps it on the phone, and the person decides whether to share it |
| More detail means collecting more | Detail appears only where something went wrong |
| Development and release builds drift apart | TestFlight and production behave the same, so testing checks what ships |

---

## What the app keeps

### The diagnostics log

An on-device log of counts and outcomes ([#58](../../../issues/58)):

- App version, iOS version, and device model
- A day finished, with the number of photos and flags (never which photos)
- Bulk actions and Undo: how many photos changed, and whether it completed
- Each cleanup batch: started, exported, verified, deleted, failed, or unknown, with counts and an error category
- Journal recoveries, and which outcome each reached
- Photo access changes: full, limited, or denied
- Crashes, hangs, and launch times from Apple's MetricKit

The log keeps a limited window, starting with the last 30 days.

### The flight recorder

The app keeps the last few minutes of detailed steps **in memory**. They are written to the log **only when something fails**: an export error, a failed verification, an unknown deletion outcome, a journal recovery ([#59](../../../issues/59)).

When everything works, the log contains only counts and outcomes. When something goes wrong, it also contains the steps that explain why.

### Never recorded, in any build

- Photos, thumbnails, or anything derived from them, including similarity results
- Photo identifiers, file names, locations, or album contents
- File paths or destination names inside error messages. These are reduced to a category, such as "destination unavailable"

The test: if a log were posted publicly by mistake, it would show how the app behaved, and nothing about whose photos were involved.

---

## What the person controls

In **Settings → About & privacy → Diagnostics** ([#60](../../../issues/60)):

- **Preview:** exactly what would be sent, in readable form
- **Share diagnostics:** opens the share sheet, so the person chooses Mail, Messages, or Files and sends it themselves
- **Delete diagnostics:** clears the log

Apple's own crash sharing is separate. It is controlled in iPhone Settings → Privacy & Security → Analytics & Improvements → Share With App Developers.

---

## Development builds

Builds run from Xcode get extra tools that are **not included** in TestFlight or App Store builds ([#61](../../../issues/61)):

- Verbose logging in Xcode's console and the Mac Console app
- Performance markers for Instruments
- A debug menu that switches the app onto the test fakes, to walk through failures such as an unknown deletion without risking a real photo

Even in development, the log never records photos, file names, or locations.

The build configuration chooses a diagnostics policy once, at launch, and the rest of the code asks that policy. Tests run both policies, and a test fails if a release build ever has development behavior.

---

## How it is tested

Telemetry follows the same test-first approach as the rest of the app ([testing.md](testing.md)):

- The log is behind an interface with an in-memory fake
- **Redaction has its own tests**, because system error messages can contain file paths and names
- A failed export writes a failure event and never a success event, and an unconfirmed step is never logged as a success
- A failed export writes the flight recorder's steps; a successful one does not

---

## Still open

- The 30-day window and the flight recorder's length are starting guesses, to check once real logs exist
- Whether the flight recorder keeps anything through a crash, since it lives in memory
- Whether Apple's opt-in crash reports need to appear in the App Store privacy label, if the app ever goes to the App Store ([#62](../../../issues/62))
