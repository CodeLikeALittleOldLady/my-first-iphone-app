# Side quest working notes: Codecov from Xcode Cloud

Raw notes kept while building, to support a side quest article. Written as things happened, so the order is the order of events. Nothing here is polished, and corrections are marked as corrections. Issues: #69 (the side quest), #71 (cleanup), #68 (the main path, GitHub Actions).

Started 2026-12-01. State when these notes were last updated: coverage from Xcode Cloud reaches Codecov, with a workaround, and Codecov lists the repo as active. Pull requests #72 to #76 and #78 are merged, including the upload from one simulator only.

---

## The question

Xcode Cloud already runs the tests and shows a coverage tab in App Store Connect. Can the same coverage reach Codecov, so that build, tests and coverage live next to the code on GitHub? The main plan is GitHub Actions (#68). This side quest tries the other route, so the choice rests on what happened and not on a guess.

Before and after: before, coverage was visible only inside App Store Connect. After, it is in Codecov, with the test files left out of the number.

---

## The shape of the problem

A test action runs in two phases, on separate machines. The post-build script runs on the second one.

```mermaid
flowchart LR
    subgraph A["Machine A: build"]
        a1["Full repo checkout"]
        a2["build-for-testing"]
    end
    subgraph B["Machine B: test, one per simulator"]
        b1["test-without-building"]
        b2["ci_post_xcodebuild.sh"]
        b3["Only ci_scripts/ is there"]
    end
    cc["Codecov"]
    gh["GitHub: source files, codecov.yml"]
    a2 --> b1 --> b2 --> cc
    gh -.-> cc
```

Apple documents this: "The source code isn't available when Xcode Cloud runs your tests in the second phase." We found it the hard way, by experiment, before reading it. Lesson for the essay: read the environment reference before debugging, not after.

The logs show how little the test machine gets. The script runs as `/Volumes/workspace/repository/ci_scripts/ci_post_xcodebuild.sh`, with `ci_scripts/` at the root of the checkout folder. In our repository it lives at `photocleanup/ci_scripts/`, next to the Xcode project. Xcode Cloud copies it to the root on the test machine, and that one file is the "1 files visible" from the early uploads.

What an upload contains, and which part was missing:

| Piece | Xcode Cloud (rejected) | A Mac with the repo (accepted) |
|---|---|---|
| Coverage report | Valid | Same shape, valid |
| Commit, branch, repo slug, token | Passed explicitly | Passed explicitly |
| **File list the CLI sends** | **1 file** (the script) | **49 to 51 files** |
| Source code | Not uploaded. Codecov reads it from GitHub | Same |
| `codecov.yml` | Codecov reads it from GitHub | Same |

---

## Hiccups, in order

### 1. A claim that was only true "as of Build 1"

The first Xcode Cloud email showed a single "Build - iOS" result, so I said the workflow only builds and runs no tests. By Build 3, a "Test - iOS" action existed and App Store Connect showed coverage (100% of 12 executable lines of template code). The workflow had changed in between.

Correction, kept on purpose: "currently" was the wrong word. The evidence was from one build, and the claim should have said "as of Build 1". Both issues that repeated it had to be edited.

### 2. A flaky UI test failed Build 4

`UITests/testExample()` failed with "Failed to get background assertion for target app", which made `xcodebuild` exit 65. A rebuild passed. The app is a single "Hello, world!" screen, and `testLaunchPerformance` launched it fine in the same run, so this looked like the environment, not our code. That is an inference. Build 3 also had four crash log artifacts on a passing build, which are still unexplained (#71).

### 3. Codecov said "unusable report" and gave no detail

The first upload showed 0.00% and "8 upload errors". The message lists four possible causes: source code unavailability, path mismatch, empty report, incorrect data format. It also says the page will not reflect later uploads for that commit, so a rejected commit stays rejected. Every test of a fix needed a new merge to `dev` until the experiments moved to a Mac.

The 8 errors were most likely two runs of four uploads (the failed Build 4 and its rebuild), because the workflow tests on four simulators. That is an inference from the counts.

### 4. The report was valid, but its paths were absolute

Downloading the rejected upload from Codecov's page showed valid Cobertura XML (51 lines) whose file names were `/Volumes/workspace/repository/photocleanup/...`, which match no file in the repo. A `fixes` rule in `codecov.yml` with an empty replacement was tried first. PR #72 rewrote the paths in the script with `sed` instead. Result: still rejected. The rewrite was correct but not the cause. We never confirmed whether the `fixes` rule had been.

The uploaded file has a wrapper around the report: a list of files, a `# path=` line, then the XML. At one point I was asked whether that wrapper was part of the report. It is not. It is added by the CLI.

### 5. Running from the repo root did not help, and my explanation was wrong

PR #73 ran the CLI from the repo root, on the theory that it was running from the wrong folder. Codecov's commit list later showed that merge's upload as failed too. PR #74 added verbose logging, and the run after it was still rejected, and the log showed why: `running from /Volumes/workspace/repository, 1 files visible`, `NoVersioningSystem`, `Found 1 network files to report`.

Correction, kept on purpose: I had said the checkout was clearly present "because the script ran from it". It was not. Only `ci_scripts/` is copied to the test machine. That claim went into a PR description and a script comment, and both were wrong.

### 6. Separating two differences, off Xcode Cloud

Uploading from a Mac with the CLI let us test without burning commits. The accepted and rejected runs differed in two ways, the file list and a local `codecov.yml`, and I had called the second harmless without evidence. Alison pointed out that a `codecov.yml` does sit in the repo root, which made the gap visible. Three uploads of the same report, token and slug:

| Folder the CLI ran from | File list | Local `codecov.yml` | Result |
|---|---|---|---|
| Repo root (`86bd163`) | 51 | yes | Accepted |
| Config only (`d30ed9c`) | 1 | yes | Rejected |
| Repo files only (`326e640`) | 49 | no | Accepted |

So the file list changes the outcome, and the local config does not. The files-only upload had no `codecov.yml` and still had the test files dropped, so Codecov reads the `ignore` rules from GitHub. We still do not know how Codecov uses the file list. The one-file list is the only difference we found.

Side effects worth remembering:
- The CLI's default plugins wrote five `*.coverage.txt` files into the repo root on my Mac. `--plugin noop` stops that.
- The token did not appear in the verbose logs we read. A dry run had suggested that, but a dry run is not offline: it still contacts Codecov to create the commit (with dummy values it was refused) and only skips the final upload. So the first real log needed reading to be sure. An earlier note and pull request description said a dry run makes no network request. That was wrong.

### 7. The fix: stand-in files

PR #75 creates an empty file for each path in the report and uploads from that folder, so the file list holds the right names. Real source is not needed, since Codecov reads it from GitHub. A guard refuses report file names containing `..`, because without it a name like `photocleanup/../../escape.swift` writes outside the folder (tested). First accepted Xcode Cloud upload: `dev`, `f42d96b`, 100.00%, with the test files dropped.

### 8. A wrong prediction: 9 lines, not 6

I said Codecov would show the two app files at 6 of 6 lines, because uploads from the Mac showed 6 (it drops brace-only lines). The Xcode Cloud upload shows 9 of 9. Likely reason, not confirmed: the CLI's "file fixes" step reads the local file contents to find brace-only lines, and the stand-ins are empty. Consequence: tracked-line counts can differ between upload routes (#76).

### 9. Four simulators, four uploads

I told the issue that the workflow now tested on one simulator. The Codecov pages said otherwise: 8, 4 and 4 uploads for three commits. The Build 4 log I read showed one device, which was one of four. PR #78 uploads from one device only, chosen by `CI_TEST_DESTINATION_DEVICE_TYPE`. If that value is not what we expect, nothing uploads for that commit, so the device type is always logged.

Result: the first merge to `dev` after the guard that was checked on Codecov (`d8bb1b9`, the merge of #80) shows "1 merged" under Coverage reports history, where earlier commits showed 4 or 8. CI passed. The Xcode Cloud logs then showed the guard working on real values. The variable reads `iPhone 16` and the runtime `iOS 27.2`, so the default matched exactly. The `iPhone 16` run logged "is the uploading device" and went on to install the converter. The `iPhone 16 Pro` run logged "skipping device 'iPhone 16 Pro' (iOS 27.2). Only 'iPhone 16' uploads." and finished successfully.

Per-file counts on that commit: `ContentView.swift` 4 of 4 and `PhotoCleanupApp.swift` 5 of 5. These match the report's own counts, which fits the explanation for 9 lines against 6 (hiccup 8). That explanation is still unconfirmed.

### 10. Uploads were accepted, but Codecov listed the repo as "Deactivated"

After the upload worked, the org's repo list in Codecov showed `my-first-iphone-app` as "Deactivated" in the Tracked lines column, though the repo page showed `dev` at 100.00% with a recent update. Other repos showed their line counts. The repo is public, so I first guessed at plan or seat limits. That guess was wrong, or at least unneeded.

Alison found the cause. Under Configuration, then General, the Branch Context setting read `main`, while the repo's real branch is `dev` and `main` has never had an upload. She changed it to `dev`, and the repo showed as active. The before and after is observed. The mechanism is not confirmed. A likely reading is that Codecov judged the repo by activity on `main`, but I have not seen that stated anywhere.

A wrong turn worth keeping: I first read the dropdown as Codecov's default branch. Then the Yaml page said "Current default branch: dev", and I told Alison the dropdown was probably not what mattered. She was right, and I was not. The same words, "default branch", appeared in two places with different values.

Where `main` came from is unknown. This is a Codecov setting and not an Xcode Cloud problem, so a GitHub Actions upload would have shown the same label until the setting was changed.

### 11. "YAML: Get Started", though `codecov.yml` was in the repo

The Configuration Manager prompted "Get Started" for YAML, yet the `ignore` rules in the committed `codecov.yml` clearly worked. The Yaml page explains how both can be true: it shows a repository-level YAML stored in Codecov, which was empty, and says a commit's own YAML overrides it. So there are two YAMLs, and the prompt was about the empty one. That fits the evidence. I have not confirmed it in Codecov's documentation.

A small lesson from the same pages: Codecov's General settings page shows the repository upload token in plain text. Crop screenshots before sharing them.

### 12. Did skipping the Homebrew update help, and what does all this cost?

The converter install logged "Auto-updating Homebrew..." on every run, so PR #82 skips it (Build 14). The first reaction was that it "definitely made a difference". The numbers say something more specific.

Matching builds to commits: Builds 10 and 11 show 0s of usage because GitHub marks them cancelled. They were the merges of #76 and #78, which Xcode Cloud dropped when #79 landed seconds later.

| Build | Change | Compute usage (App Store Connect) | Wall-clock (GitHub check) |
|---|---|---|---|
| 4 to 9 | four uploads each | 13m18s to 13m37s | `#75`, before the guard: 5m08s |
| 12 (#79) | one-simulator guard, update still on | 12m19s | 4m48s |
| 13 (#80) | same | 12m59s | 7m33s |
| 14 (#82) | no Homebrew auto-update | 12m29s | 4m30s |

What I read from that:
- The clear drop, about a minute of usage, came with the one-simulator guard (#78), which removed three converter installs and uploads.
- #82's own effect looks small in these figures. Against #79 the wall-clock is 18 seconds shorter. Against Build 13 the usage is 30 seconds lower, but Build 12 was 10 seconds lower than Build 14. Each figure is one sample, and #80's 7m33s shows how far a build can vary by itself.
- To isolate it, I measured the script itself, once the logs could be read directly (hiccup 13).

The script's own time, from the first to the last timestamp in `ci_post_xcodebuild.log`, in the `iPhone 16` run:

| Build | Change | Script time |
|---|---|---|
| 12 (#79) | one-simulator guard, Homebrew update on | 17.4 s |
| 13 (#80) | same | 16.9 s |
| 14 (#82) | Homebrew update skipped | 15.3 s |
| 15 (#83) | Codecov CLI pinned | 16.6 s |
| 16 (#84) | `xcresultparser` pinned, no Homebrew | 9.9 s |

- #82 saved about 1.6 to 2 seconds. #84 saved about 5.5 to 7.5 seconds, roughly 40%. The CLI pin cost nothing measurable (1.3 s more is within the noise).
- The script takes 10 to 17 seconds inside a build of about 4 to 5 minutes, so these changes are more about tidiness and a known toolchain than about total time.
- The drop of about a minute of compute usage with the guard (#78) fits three fewer runs of the script at about 15 seconds each, roughly 45 seconds. That is my inference.
- Each figure is one sample.

Usage and wall-clock measure different things. Usage is billed compute, added up across the machines a build uses. Wall-clock is how long the check took, including any wait.

What the Xcode Cloud Usage page shows (2026-12-01): an allowance of 25 hours, resetting on Dec 30 at 11:06 PM. 2h 12m used, which is 9%, over 14 builds. 22h 48m available. At about 12.5 minutes a build, that is roughly 109 more builds this period. That figure is my arithmetic, not Apple's. Every merge to `dev` costs a build, and a dozen builds in a day, as on this one, would use the allowance in under ten days.

Lesson for the essay: one number per build is not a measurement. Look for the narrow thing that changed, and a step's own duration, before saying a change made a difference.

### 13. The crash logs were never ours, and I could not read any log until Build 16

For sixteen builds the logs lived behind App Store Connect pages, and the work went on from screenshots and downloaded bundles. Four "crash log" artifacts showed up from Build 3 on and stayed unread. Author's note: access for the assistant was set up at Build 16, and it was the crash logs that made the case for it. Looking at them, it occurred to the author that reading dozens of crash reports by hand made no sense, when the assistant could read them.

How access works: an App Store Connect API key (a team key, with the least powerful role that appeared to fit; which role was used is not recorded here). The private key sits outside every repository, readable only by its owner, and is never pasted anywhere. A small helper signs a token that lasts ten minutes and sends only GET requests. The Issuer ID and Key ID are not secrets. The private key is.

Finding a build: GitHub's check run for an Xcode Cloud build links to it, and the link holds the build run's ID (`.../ci/builds/<id>/action/<id>`). The commit gives the check run, the check run gives the ID, and the ID gives the logs. The API's own product list came back empty, and so did its app list. The same link shows `apps//`, an empty app ID, which fits there being no App Store Connect app record yet. That cause is a guess. Reading by ID works regardless.

Two small mistakes of mine worth keeping, because both hide the thing you want:
- A listing returns only its first page. The first request showed six artifacts and left out the `iPhone 16` log, which was the one we needed. Ask for more per page.
- `curl` treats square brackets in a URL as a pattern, so a query like `fields[apps]=name` fails with no useful message unless you pass `-g`.

What the crash logs said. 80 to 103 reports per build, in four bundles (one per simulator), from Builds 3, 5 and 16:

| Build | Reports | Mention our app or tests | Largest group |
|---|---|---|---|
| 3 | 87 | 0 | `KonaSynthesizer`, 77 |
| 5 | 103 | 0 | `KonaSynthesizer`, 88 |
| 16 | 80 | 0 | `KonaSynthesizer`, 69 |

- `KonaSynthesizer` aborts at start with "Library missing". The next groups are traps in `AppIntentsLiveEntityService` and `SettingsSearchReindexService`, and a few system services killed because they took too long to stop at shutdown.
- All of it is the simulator's own system services on Apple's machine. It was present from Build 3, before any of our script changes, so it is the environment's noise and not our code. I checked three builds, not all sixteen.
- None of the 80 to 103 reports in each build contains the app's name, the test targets, or the bundle ID.

### 14. Closing an item on documentation is not testing it

The open question was whether `$CI_COMMIT` is the pull request's head commit. Apple's Environment variable reference answers it: `CI_PULL_REQUEST_SOURCE_COMMIT` is "the same value as `CI_COMMIT`". I ticked the item closed on that. It was not what was wanted. The work was to run it.

Running it took three things: a Pull Request Changes start condition on the workflow, an update to a pull request so the condition fires (the pull requests opened before it existed built nothing), and the script logging the commits, so the log showed the answer and not an assumption. One more thing to know: the first attempt enabled a manual start for pull requests, which lets you start a build of one by hand but never starts one on its own. The automatic condition is a separate entry.

Result: the documentation was right. `CI_COMMIT` equals the source commit, which is the pull request's head, and Codecov attached the upload to the pull request. The difference is that it is now observed and not read.

Lesson for the essay: read the documentation, then run the thing. They can agree, and then the run is what you can cite.

### 15. A review by another model, and a test that could not fail

A second model reviewed `ci_post_xcodebuild.sh` and filed #88 with a checklist. I read each finding against the script before applying any of it. Nearly all were real: no timeouts on the downloads, the token on the CLI's command line, a pipeline that hid `shasum` failures and an empty file list, a path prefix treated as a pattern, and no input checks before the downloads. Two were handled differently. A leftover absolute path is skipped and counted, not rejected, so one stray entry does not lose the upload. And "isolate `xcresultparser` beyond `env -u CODECOV_TOKEN`", which the review itself marked for later, was left alone, because stripping the whole environment might drop `DEVELOPER_DIR` and make it read the bundle with the wrong Xcode.

The review also asked for local tests, so there is now `scripts/test-ci-post-xcodebuild.sh`: 92 checks that run the real script against stand-in tools with no network. All 92 passed on the first run, which was the moment to doubt them. Run against the previous script, 32 failed, which was the point. But one check, "cleans up its temporary folder", had passed against the old script too. On macOS `mktemp -d` does not use `TMPDIR`, so the test was looking in a folder the script never used. A stand-in `mktemp` fixed it, and the old script then failed 36 checks.

Lesson for the essay: a new test should be shown failing against the code it is meant to catch. A suite that passes at once may be checking nothing.

The first real run was the pull request build for the change itself (Build 22). Its log shows the hardened script on Xcode Cloud: the file list with 5 stand-in files and 0 skipped, `CI_COMMIT` equal to the source commit, and the upload queued with status 200.

The same checklist also gained two README items from a closed cleanup issue: the background line (which said the author came from building for the web, when she comes from data engineering) and the Status line (which still said "No code yet"). Those went into #92, merged separately.

### 16. Three reviews of the fix, and a rule broken by its own order

The pull request (#91) then had three reviewers.

**Copilot** found that I had broken my own rule. A leftover absolute path was meant to be skipped, so that one stray entry could not lose the upload. But the loop checked for `..` before it checked for an absolute path, so `/Applications/Xcode.app/Contents/Dev/../Foo.h` aborted the whole upload. The rule was right and the order was wrong. The skip now comes first, and only relative names, the ones that are actually created, are checked for climbing out. Two regression checks were added, which brings the suite to **98 checks**. The script on `dev` before #91 fails **39** of them.

That fix (`780bc0e`) came after Build 22, so Build 22 had not run the version that was merged. The next pull request build did: Build 26, 4m27s. Its iPhone 16 log shows 5 stand-in files and 0 skipped, pull request #91 with `CI_COMMIT` equal to the source commit `780bc0e`, target commit `0f55bb4`, and the upload queued with status 200. The other three simulators skipped.

**Rowan** approved after running all 98 checks independently.

**Quinn** approved with four notes for later, and one of them was a real bug in code everyone, me included, had treated as finished. `check_inputs` validates each value with `printf '%s' "$X" | grep -Eq '^...$'`, and `grep` matches line by line. A value with an embedded newline passes if any one of its lines matches: `printf 'v11.3.2\n../../evil'` passes the version check. The risk is low, since only the workflow settings and Xcode Cloud supply those values, and a bad version still has to match the pinned SHA-256. But the check says "must look like v11.3.2" and does not enforce it. That is #94, in Episode 4. The other three notes are polish, in #93 for later.

Lesson for the essay: `^` and `$` anchor a line, not a string. A validation can look airtight in review and still be talked past.

The pull request was merged as it stood, without these notes. Another push would have dismissed the approvals and cost another build, for no bug the pull request had introduced.

### 17. The GitHub route: an older Xcode, pins in settings, and a three-minute boot

The GitHub Actions workflow (#95) took six runs, and three of them taught something.

**The image's Xcode was older than mine.** The first run failed before any test: the `xcode-27` image defaults to Xcode 27.1, and the project's deployment target is iOS 27.2, which 27.1 cannot build. The workflow now selects Xcode 27.2. The finding behind it is bigger: nobody chose 27.2. Xcode set the deployment target to its own newest version when the project was created, and that number decides which iPhones can install the app at all. It is now a decision in #77.

**The pins moved into repository variables, in two steps.** I first put the versions and the `xcresultparser` hash in the workflow file, so a pin change would be a reviewed commit. Alison had already created repository variables for them, to change a version without a pull request. Moving only the versions would not have done that, because a new version needs a new hash. So both moved, by choice: a pin change is now a settings edit with no history in the repository, and a wrong hash still stops the upload. The variable for the Codecov CLI's hash was deleted, because the Codecov action checks the CLI's GPG signature instead, which the Xcode Cloud script never did. The versions are checked as whole strings with `case`, so the newline bug from hiccup 16 (#94) was not copied.

**A flaky first launch, explained.** One run failed: `testExample` timed out launching the app after 144 seconds, while `testLaunchPerformance` launched it fine later in the same run. Hiccup 2 had seen the same shape on Xcode Cloud and called it the environment. Booting the simulator in its own step showed why: a fresh simulator took about three minutes to boot on GitHub's machine, against 18 seconds on the Mac. The first launch had been racing an unfinished boot. With the boot done first, it passed in 31 seconds. The job got longer, about 14 minutes, but the time was being spent before too, inside the tests, where it sometimes caused the failure.

Lesson for the essay: "the environment" is a hypothesis, not an answer. Giving the suspect its own step and its own timer turned a shrug into a number.

---

## Decisions made

- GitHub Actions stays the main path (#68). This side quest is finished for its own sake and for the article.
- Tests keep running on four simulators. Only one uploads. (Superseded 2026-12-02: the Xcode Cloud workflow is off, and the tests run in GitHub Actions. See "What differs from GitHub Actions".)
- The script treats everything after the early exits as best effort, so a flaky tool download never turns a green build red.
- `manifest.json` stays uncommitted. The build does not need it.
- Debug without burning commits: once a commit is rejected, move the experiments off the CI system.
- Uploads happen on merges to `dev` and on pull request builds. A Pull Request Changes start condition (source any branch, target `dev`, auto-cancel on) was added on 2026-12-01. Each update to a pull request now runs a build, about 12.5 minutes of compute, so the allowance matters more.
- Merges are merge commits, so each pull request's own commit messages stay in the history. The one vague message, "Codecov changes" inside #70, is left as it is, because changing it would mean rewriting history.

---

## Evidence

| What | Commit or PR | Result |
|---|---|---|
| First upload | `50d6765` | Rejected, 8 upload errors |
| Paths made relative | #72, `1a733fd` | Rejected |
| Run from repo root | #73, `ab2b432` | Rejected (a failed upload in Codecov's commit list) |
| Verbose logging | #74, `ec8b976` | Rejected, showed 1 file visible |
| Stand-in file list | #75, `f42d96b` | Accepted, 9 of 9 lines |
| Comment fix | #76 | Merged |
| One simulator uploads | #78, `097eb4d` | Merged. The next checked commit, `d8bb1b9`, has one upload on Codecov, where earlier commits had 4 or 8 |
| Branch Context changed from `main` to `dev` | Codecov setting, no commit | Repo listed as active |
| Skip Homebrew auto-update | #82, `3152901` (Build 14) | Merged. The script took 15.3 s against 16.9 to 17.4 s before, about 2 s less |
| Pin the Codecov CLI to a version and hash | #83, `3027111` | Merged. The first run read the version and hash from the workflow environment (`Codecov CLI v11.3.2, from the workflow environment`) and the hash check passed |
| Pin `xcresultparser`, drop Homebrew | #84, `e0a4bd0` (Build 16) | Merged. The log shows `xcresultparser 3.0.0, from the workflow environment`, the binary reporting version 3.0.0, 5 network files, and the upload queued with status 200. The script took 9.9 s |
| Pull request build | #85, Build 17 (`bab220e`) | With the Pull Request Changes condition, the log shows pull request #85, `CI_COMMIT` equal to the source commit (`bab220e`), the target commit `e0a4bd0`, and `uploading as commit bab220e on branch feat/codecov-pull-request-commit, pull request #85`. Codecov posted a check on that commit ("Coverage not affected when comparing e0a4bd0...bab220e") and a comment on the pull request |
| Hardened script, with local tests | #91, Build 22 (`88ad3e4`) | The pull request build ran it on Xcode Cloud: 5 stand-in files and 0 skipped, `CI_COMMIT` equal to the source commit, upload queued with status 200. Locally at that commit: 92 checks pass, and the previous script fails 36 of them |
| Absolute paths skipped before the `..` check (Copilot's finding) | #91, Build 26 (`780bc0e`) | The pull request build ran the merged version: 5 stand-in files and 0 skipped, `CI_COMMIT` equal to the source commit, upload queued with status 200. Locally: 98 checks pass, and the script before #91 fails 39 |
| Merge of #91 into `dev` | `7c03b0a` | Never built. No Xcode Cloud check on the commit, and the workflow was turned off on 2026-12-02 |
| GitHub Actions route | #95, run on `7a340b9` | Tests passed on Xcode 27.2, 5 files converted, uploaded with the `github-actions` flag. Codecov holds both flags for the commit: 9 of 9 lines from Xcode Cloud, 6 of 6 from GitHub Actions |

---

## What differs from GitHub Actions

GitHub Actions exists now (#95, `.github/workflows/tests.yml`). Both routes uploaded the same commit, `7a340b9`, each with its own Codecov flag (`xcode-cloud` and `github-actions`), so Codecov kept the two reports apart. This is one pair of runs, plus a few more GitHub runs, not a benchmark.

| | Xcode Cloud | GitHub Actions |
|---|---|---|
| Machine | Apple's, four simulators, one uploads | `xcode-27` image (macOS 27), one simulator created per run |
| Xcode | 27.2 | The image defaults to 27.1, which cannot build the 27.2 deployment target. The workflow selects 27.2 (#77 now asks whether 27.2 is the right target at all) |
| Checkout on the test machine | None, so stand-in files | Yes |
| Whole run, `7a340b9` | 4m56s | 7m13s. Another run of the same work took 9m23s, so GitHub's time varies a lot |
| Queue | Not measured | 9 s from run created to job start |
| Lines in the report | 9 of 9 | 6 of 6 |
| Codecov CLI check | SHA-256 only | GPG signature, done by the Codecov action ("Good signature") |
| Pins | Workflow environment in App Store Connect | Repository variables (`XCRESULTPARSER_VERSION`, `XCRESULTPARSER_SHA256`, `CODECOV_CLI_VERSION`) |
| Token | Secret environment variable in the workflow | GitHub repository secret |
| On a pull request | A check linking to App Store Connect, plus Codecov's check and comment | A check linking to the run log, plus Codecov's check and comment |
| Reading a failure | Logs in App Store Connect, or the read-only API key | The run log, next to the pull request |
| Cost | Included allowance: 25 compute hours a month, about 12.5 compute minutes per build, 2h 12m over the first 14 builds (hiccup 12) | Billed as "Actions macOS 3-core", the standard runner, $0.062 a minute gross. 27 minutes on 2026-12-02 came to $1.67 gross and **$0 billed**, because the repository is public. About $0.50 a run if it were private |

**The 9 against 6 puzzle is solved.** Hiccup 8 guessed that the CLI drops lines using the local file contents, which are empty stand-ins on Xcode Cloud. Codecov's per-flag reports for `7a340b9` confirm it: `xcode-cloud` has ContentView 4/4 and PhotoCleanupApp 5/5, and `github-actions` has 3/3 and 3/3. Same commit, same converter, same CLI version. The only difference is whether the real files are there.

**Decision (2026-12-02):** Alison turned the Xcode Cloud workflow off, so the tests are not run twice. It is off, not gone. The likely future is an archive-only Xcode Cloud workflow for TestFlight, where Apple manages distribution signing (#96). That workflow runs no tests, so this script would exit at its first check.

Still open: setup effort, which is hard to put in a row. The Xcode Cloud route took sixteen hiccups. The GitHub route took one failed run, the Xcode version, which the toolchain log made obvious in thirty seconds.

---

## Open threads

- Why Codecov's Branch Context said `main` in the first place.
- Whether the four simulators give the same report.
- Both downloaded tools are pinned (#83 and #84) by version and hash, from the workflow environment. On Xcode Cloud the Codecov signature was never checked, only the hash. On GitHub Actions the action checks it.
- Whether creating the App Store Connect app record makes Xcode Cloud's product list work through the API. Not done: no app or product has been added yet.
- Whether the crash logs in the other builds look the same as in Builds 3, 5 and 16.
- ~~Whether to keep the Xcode Cloud workflow once GitHub Actions is in place (#68).~~ Decided 2026-12-02: off for now. Releases may bring it back as an archive-only workflow (#96).
- Newlines pass the input checks (#94, a bug, in Episode 4).
- Review polish: check the repository path before the downloads, count each file once, and small test gaps (#93, later).
- Isolating `xcresultparser` beyond `env -u CODECOV_TOKEN`, deferred in #91. Revisit if the workflow gains more secrets. Stripping the whole environment might drop `DEVELOPER_DIR`.
- ~~Whether the push build for the #91 merge (`7c03b0a`) ran and uploaded.~~ It never ran: the commit still had no Xcode Cloud check on 2026-12-02, and the workflow is now off. Build 26 on `780bc0e` remains the last Xcode Cloud run of that script.
