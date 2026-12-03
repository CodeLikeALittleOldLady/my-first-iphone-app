# Episode 3 working notes: Hello, Xcode

Raw notes kept while building, to support the essay. Written as things happened, so the order is the order of events. Nothing here is polished, and corrections are marked as corrections.

Started 2026-11-30. Covers issues #8 (name and bundle ID), #9 (create the project) and the start of #10 (run on device).

---

## Where we are

| Step | State |
|---|---|
| #8 Bundle ID | Decided: `net.sailawaystudios.photocleanup` |
| #8 Display name | Reserved 2026-12-02 in App Store Connect as "Another Look: Daily Photos" (plain "Another Look" was already taken, hiccup 12). The name under the icon stays "Another Look" |
| #9 Project created | Done, merged into `dev` in PR #66 |
| #9 Structure | `UI/` folder committed. `Domain/` and `Boundary/` are planned, and will be tracked once they hold a file. Three test targets. All placeholder tests pass |
| #9 Display name set in project | Done: "Another Look" |
| #9 iCloud key-value capability | Done: entitlement merged in PR #67. Permission only: nothing is stored or synced yet. Signing accepted it on the first device build (2026-12-02): the provisioning profile grants it and the signed app carries it (hiccup 11) |
| #10 Run on device | Done 2026-12-02: the app ran on a real iPhone (iOS 27.2.1), signed with a development profile for the team. The author has a photo of it |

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

The same is true of every assistant session: each assistant's Xcode tools only reach the workspace its session is attached to. A session attached to the `Files` workspace cannot see the project's targets, and a session attached to the project window cannot see the rest of the repo. When a tool result looks empty or wrong, check which workspace the session is attached to before suspecting the tool.

Related: the `Files` view of the repo showed `docs` with no expand arrow, as if empty, though it had content on disk. The files were fine. The view was stale or incomplete.

### 5. The template did not include the tests we wanted

The template created no test targets. The design needs three (DomainTests, BoundaryTests, UITests), so all three were added through File > New > Target. The target template asks for an Organization Identifier and pre-filled it with the app's own bundle ID, so each test bundle ID is the app ID plus a suffix, for example `net.sailawaystudios.photocleanup.DomainTests`. That is fine.

### 6. Signing complains about devices

On the Signing & Capabilities tab: "Your team has no devices from which to generate a provisioning profile." Expected: a new developer account has no registered devices, and Xcode cannot make a development profile until one exists. Connecting an iPhone fixes it, and that is the work of #10.

Resolved on 2026-12-02: with the iPhone connected, the profile exists and lists one device (hiccup 11).

### 7. A small one: the project file is not the usual one

The project file is `project.xcproj` and not the familiar `project.pbxproj`. This looks like a newer format. Not confirmed, but worth knowing if you grep the project for settings.

### 8. A stray Xcode Cloud file appeared

After adding the test targets, git showed a new untracked folder, `xcodeproj/xcshareddata/xcodecloud/`, holding one `manifest.json` (a project ID and the app target's ID). The first guess was build schemes, which was wrong. It turned out to be a side effect of trying out Xcode Cloud, Apple's hosted build service. Not part of the plan for this episode, so it was left out of the commit.

Correction: the next sentence here used to say "if Xcode Cloud is turned on later". It was already on. After PR #66 merged, Xcode Cloud ran its Default workflow on `dev` and emailed a passing "Build - iOS" result. The file is a trace of a workflow that really exists, not a leftover from a trial. That build ran from a checkout without `manifest.json` and still succeeded, so the build does not depend on the file being committed. Decision: leave it uncommitted. If Xcode Cloud ever needs it in the repo, a build failure will say so. Lesson: an untracked file you do not understand may be evidence of something that is already running.

### 9. Empty folders do not exist as far as git is concerned

`Domain/` and `Boundary/` were created on disk, but git only stores files, so neither made it into the commit. Two reviewers (Rowan and Copilot) caught this on the PR: a fresh clone would show only `UI/`. It had been noticed during the work and not written down, which is how it slipped through. The fix chosen here was to describe the folders as planned and let them appear with their first source file in Episode 4. The common alternative is a `.gitkeep` placeholder in each.

### 10. The iCloud capability: what it is, and a tool that said yes and did nothing

**What it is.** The iCloud key-value store is a small synced dictionary that Apple keeps in step across a person's devices. It holds a few kilobytes of simple values, with no server of ours and no account. Turning it on means adding one entitlement, `com.apple.developer.ubiquity-kvstore-identifier`, set to `$(TeamIdentifierPrefix)$(CFBundleIdentifier)`. In plain terms, the entitlement is the app's signed permission slip to read and write its own corner of that store. Only the key-value store is enabled. There is no CloudKit and no iCloud Documents.

**Why this app needs it.** The review log answers "which days have I finished?" It is one entry per year, holding the set of finished month-days (`"reviewed-2027": ["01-01", "01-02", ...]`). It is keyed by year because November 21 next year needs a fresh look. It is small, it must follow the person across devices, and it must not need a server. That is exactly what the key-value store is for. The photos themselves stay in the Photos library, and the flags stay in the Cleanup Queue album.

Nothing is stored or synced yet. The app still only shows "Hello, world!" and makes no `NSUbiquitousKeyValueStore` calls. The entitlement only grants the permission. Writing the review log, and testing that it syncs, is Episode 4 work.

Before and after: before, the app had no permission to use the store, so a synced review log was impossible. After, the permission is signed in, and the app can use the store once the review log is written, with still no server and no account.

**Signing hiccups.**

- The first call to add the entitlement returned success and left an empty entitlements file, with no `CODE_SIGN_ENTITLEMENTS` setting in the project. Nothing flagged it. It was only found by reading the file on disk. The retry worked: the file held the key and the project pointed at it. We do not know why the first attempt did nothing. A closed window is one possibility, but that is a guess. The lesson is to check the file, not the tool's answer.
- The tool also wrote an empty `com.apple.developer.icloud-container-identifiers` array. That key is the container list for CloudKit and iCloud Documents. Empty means no containers, so it grants nothing, and we expect it is what Xcode writes when only key-value storage is ticked. We have not confirmed that. It was kept on purpose.
- The Xcode Cloud `manifest.json` from hiccup 8 reappeared and was left out of the commit again.
- Simulator builds do not prove signing. The build and all four tests pass, but a simulator build signs with "Sign to Run Locally" and keeps capability entitlements out of the real signature. The resolved value is visible in `Entitlements-Simulated.plist` (`M6R5CX69V6.net.sailawaystudios.photocleanup`). Whether the team can register the iCloud capability on the App ID is not known yet. That check happens with the first device build in #10. Resolved on 2026-12-02: see hiccup 11.
- Xcode Cloud's build is not a signing check either. Its log shows `-destination generic/platform=iOS` (a real device target) with `Using codesigning identity override: -`, so every step signed ad hoc with "Sign to Run Locally" and no provisioning profile was requested. A green "Build - iOS" proves the app compiles for a phone, not that signing works. I first guessed the cloud build might be a stronger signing test, and the log showed otherwise.

### 11. The first run on a real phone, and the proof that signing accepted iCloud

Before and after: before, the project had only been built for simulators or signed ad hoc, and Xcode listed 12 simulators and no device. After, Xcode listed the author's iPhone as an eligible run destination, and the app ran on it.

Author's account: what had to be done on the phone (Developer Mode, trust prompts, anything unexpected), and how it felt to see it run. To be filled in by the author.

What the build shows, read from the built app and its provisioning profile on 2026-12-02:
- It is a real device build: the `Debug-iphoneos` products folder, one architecture (arm64), signed with an Apple Development certificate.
- The signed app carries `com.apple.developer.ubiquity-kvstore-identifier = M6R5CX69V6.net.sailawaystudios.photocleanup`, an empty container list, and `get-task-allow`, which is what lets Xcode debug a development build.
- The embedded provisioning profile is named "iOS Team Provisioning Profile: net.sailawaystudios.photocleanup" and belongs to Sail Away Studios LLC. Among the entitlements it lists as granted is `com.apple.developer.ubiquity-kvstore-identifier = M6R5CX69V6.*`. That settles the question hiccup 10 left open: Apple's portal accepted the capability. The name of the profile suggests Xcode's automatic signing created it. That is an inference.
- The profile expires on 2027-12-03, so this one lasts about a year, and it lists one device. The profile also lists device identifiers, which are deliberately not recorded here.

What it does not show: that sync works. Nothing in the app uses the key-value store yet, so what is proven is the permission, not the behaviour.

Lesson for the essay: a simulator build and a cloud build both signed ad hoc and could not answer the signing question. Only a device build asks the portal. And the evidence was in the signed app and its profile, which can be read, and not in the absence of an error.

### 12. The name was already taken

Before and after: before, "Another Look" had passed a web search for conflicting apps and trademarks, and the notes called it the working name. After, App Store Connect's New App form refused it: "The app name you entered is already being used. If you have trademark rights to this name and would like it released for your use, submit a claim."

- Nothing was created by the refusal, and the other fields (bundle ID, platform, company name) were accepted.
- The web search had been flagged as weak evidence, and it was. The store's own uniqueness check is the only authoritative one, and it can only be asked by trying to create the record.
- Fix: Rowan suggested "Another Look: Daily Photos". It went through on the first try, and the author confirmed the app is listed in App Store Connect under that name with the bundle ID `net.sailawaystudios.photocleanup`.
- The SKU is an internal label that users never see. We suggested `photocleanup`. The author has not yet confirmed what was entered. Whether it can be changed later is a guess from how the field is described, not something we checked.
- The store name is not the icon name. The name under the icon is still "Another Look", set in the project. The two are separate settings, and the store name can still be edited until the app is submitted for review.
- Apple's list of Xcode Cloud products was still empty right after the record was created, so the API did not confirm it. The author's own look at App Store Connect did.

Lesson for the essay: a name is only reserved by the system that owns the namespace. Checking everywhere else first is useful, but it is not the same check.

---

## Decisions made

- Single app target, no local Swift package, for now.
- Code names follow the neutral name: the app struct is `PhotoCleanupApp`, not `AnotherLookApp`, so a display-name change touches no Swift code.
- Commits for this work are authored by Lovelace's GitHub identity, per the repo's agent instructions.
- Domain code must never `import Photos`. Possible side quest: enforce that with an import check.

---

## Evidence

- Project: branch `feat/create-xcode-project`, merged into `dev` as PR #66 (merge commit `118884a`). Commits `0e28fbf` (project) and `700414b` (UI folder and test targets)
- iCloud capability: branch `feat/icloud-key-value`, PR #67 (open). Commit `b5d3e83` adds the entitlement and the notes. A later commit corrects hiccup 8 and updates this section
- Tests: all four placeholder tests pass, in Xcode and again on the capability branch. They prove the layers are wired up, not any behavior.
- Builds: Xcode Cloud built `dev` after #66 and passed. It signs ad hoc, so it is not a signing check.
- First device build (2026-12-02): signed with an Apple Development certificate, entitlements as in hiccup 11, profile granting the key-value store, expiring 2027-12-03.

---

## Open threads

- Optionally check the USPTO database (Class 9 and 42). The name conflict in hiccup 12 shows the earlier search missed something, so this is worth doing before the name is final.
- The author's account of the on-device steps and the photo of the app running (hiccup 11).
- The development profile expires on 2027-12-03. Remember it before then, and the separate 90-day clock for TestFlight builds (#36).
- Open decisions in #77: hardened runtime, inheriting the team, and the iOS deployment target.
- Decide where the project commits belong in the issue list, and which branch PRs target (assumed `dev`).
- The two-windows setup: decide which window is the working one, so the assistant and Xcode are looking at the same thing.
