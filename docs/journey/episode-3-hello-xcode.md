# Episode 3 working notes: Hello, Xcode

Raw notes kept while building, to support the essay. Written as things happened, so the order is the order of events. Nothing here is polished, and corrections are marked as corrections.

Started 2026-11-30. Covers issues #8 (name and bundle ID), #9 (create the project) and the start of #10 (run on device).

---

## Where we are

| Step | State |
|---|---|
| #8 Bundle ID | Decided: `net.sailawaystudios.photocleanup` |
| #8 Display name | Working name "Another Look", subtitle "Your photos, day by day." Not yet reserved in App Store Connect |
| #9 Project created | Done, on branch `feat/create-xcode-project` (local, not pushed) |
| #9 Structure | `UI/` folder committed. `Domain/` and `Boundary/` are planned, and will be tracked once they hold a file. Three test targets. All placeholder tests pass |
| #9 Display name set in project | Done: "Another Look" |
| #10 Run on device | Not started. Signing says the team has no registered devices |

---

## The shape of what we built

One app target, organized by the four layers in [testing.md](../testing.md). Dependencies point inward: UI and Boundary depend on Domain, never the reverse.

```mermaid
flowchart TB
    ui["UI<br/>SwiftUI screens"]
    domain["Domain<br/>pure Swift rules<br/>+ the four seam protocols"]
    boundary["Boundary<br/>real Photos, iCloud, Files, clock"]
    fakes["Fakes (test only)"]
    ui --> domain
    boundary --> domain
    fakes --> domain
```

| Layer | Folder | Test target | Tool |
|---|---|---|---|
| Domain | `Domain/` (planned) | DomainTests | Swift Testing |
| Boundary | `Boundary/` (planned) | BoundaryTests | Swift Testing, against fakes |
| UI | `UI/` | UITests | XCUITest |

Before and after: before, any code could call `Date()` or the photo library directly, which made rules like "January 1" untestable. After, those calls only exist behind a seam, and tests control them.

---

## Hiccups, in order

### 1. Xcode was not the version the instructions assumed

The step-by-step I gave described the older New Project flow: a form asking for Product Name, Team, Organization Identifier, Interface, Language and Storage.

This Xcode (27.2) has no such form. File > New > Project shows a short list (App, Command Line Tool, Package, Playground, Choose Template). Choosing App creates an "Untitled Project" with a target called `MyApp`, straight away, with no questions. Name, team and bundle ID are set afterwards in the project settings.

The instructions had hedged ("the exact wording may differ") but the whole shape was different, not just the wording. Lesson for the essay: instructions written from memory of an older Xcode will confuse you, and the confusion is not your fault.

### 2. The project's bundle ID started as a placeholder

After the rename the Bundle Identifier read `devplaceholder.FZC6E889.photocleanup`. The ID is built as `<prefix>.<product name>`. With no organization identifier supplied, the new flow fills in a stand-in prefix. We have not confirmed where the `FZC6E889` part comes from.

Later, after picking the team, the field briefly showed `com.sailawaystudiosllc.photocleanup`, most likely a suggestion built from the team name. What was saved in the project file was the value typed by hand: `net.sailawaystudios.photocleanup`. That was checked in the file on disk, not just on screen.

### 3. Having a repo already did not mean the project joined it

The repo existed before the project did. Xcode did not notice. It created the project in a folder called `Untitled Project` inside the repo, and quietly ran `git init` inside that folder, on a branch called `main`, with one "Initial Commit" of template files.

Result: a git repository nested inside a git repository. The outer repo treated the inner folder as untracked, and the Xcode window showed the inner repo's branch (`main`) instead of the real branch.

Fix: moved the inner `.git` aside (kept in `/tmp`, not deleted) and renamed the folder from `Untitled Project` to `photocleanup`. Lesson: in this version of Xcode, a new project does not ask whether to create a git repo and does not look at the folder it is in.

Second consequence: renaming the project in Xcode did not rename the folder on disk. The folder stayed `Untitled Project` until fixed by hand.

### 4. Two Xcode windows, two different "workspaces"

At one point there were two Xcode sessions open, and moving between them caused confusion.

- One window is the `Files` workspace, which holds the whole repo as a folder and hosts the coding assistant.
- The other is the `photocleanup` project itself.

The assistant's Xcode tools only see the workspace they are attached to. In the `Files` workspace the target list was empty, so the assistant could not add the test targets and the clicks had to be done in the project window. It could still create folders and move files on disk, because the project's source entry is the whole `photocleanup` folder, so Xcode picked up new folders without any project-file edits.

Related: the `Files` view of the repo showed `docs` with no expand arrow, as if empty, though it had content on disk. The files were fine. The view was stale or incomplete.

### 5. The template did not include the tests we wanted

The template created no test targets. The design needs three (DomainTests, BoundaryTests, UITests), so all three were added through File > New > Target. The target template asks for an Organization Identifier and pre-filled it with the app's own bundle ID, so each test bundle ID is the app ID plus a suffix, for example `net.sailawaystudios.photocleanup.DomainTests`. That is fine.

### 6. Signing complains about devices

On the Signing & Capabilities tab: "Your team has no devices from which to generate a provisioning profile." Expected: a new developer account has no registered devices, and Xcode cannot make a development profile until one exists. Connecting an iPhone fixes it, and that is the work of #10.

### 7. A small one: the project file is not the usual one

The project file is `project.xcproj` and not the familiar `project.pbxproj`. This looks like a newer format. Not confirmed, but worth knowing if you grep the project for settings.

### 8. A stray Xcode Cloud file appeared

After adding the test targets, git showed a new untracked folder, `xcodeproj/xcshareddata/xcodecloud/`, holding one `manifest.json` (a project ID and the app target's ID). The first guess was build schemes, which was wrong. It turned out to be a side effect of trying out Xcode Cloud, Apple's hosted build service. Not part of the plan for this episode, so it was left out of the commit. If Xcode Cloud is turned on later, Xcode will recreate the file.

### 9. Empty folders do not exist as far as git is concerned

`Domain/` and `Boundary/` were created on disk, but git only stores files, so neither made it into the commit. Two reviewers (Rowan and Copilot) caught this on the PR: a fresh clone would show only `UI/`. It had been noticed during the work and not written down, which is how it slipped through. The fix chosen here was to describe the folders as planned and let them appear with their first source file in Episode 4. The common alternative is a `.gitkeep` placeholder in each.

---

## Decisions made

- Single app target, no local Swift package, for now.
- Code names follow the neutral name: the app struct is `PhotoCleanupApp`, not `AnotherLookApp`, so a display-name change touches no Swift code.
- Commits for this work are authored by Lovelace's GitHub identity, per the repo's agent instructions.
- Domain code must never `import Photos`. Possible side quest: enforce that with an import check.

---

## Evidence

- Branch: `feat/create-xcode-project`
- Commits: `0e28fbf` (project), `700414b` (UI folder and test targets)
- Tests: all placeholder tests pass in Xcode (Cmd+U). They prove the layers are wired up, not any behavior.

---

## Open threads

- Add the iCloud key-value capability (the rest of #9).
- Reserve the name in App Store Connect. Optionally check the USPTO database (Class 9 and 42).
- #10: connect an iPhone, turn on Developer Mode, register the device, run the app.
- Decide where the project commits belong in the issue list, and which branch PRs target (assumed `dev`).
- The two-windows setup: decide which window is the working one, so the assistant and Xcode are looking at the same thing.
