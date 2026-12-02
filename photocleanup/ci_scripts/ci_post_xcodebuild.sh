#!/bin/sh
#
# ci_post_xcodebuild.sh
#
# Xcode Cloud runs this script after every xcodebuild call in every action.
# For a workflow with a Build action and a Test action on N simulators,
# that is 1 (build) + 1 (build-for-testing) + N (test-without-building) runs.
#
# Only test-without-building produces coverage, so every other run exits early.
# The tests run on every simulator, but app-code coverage is the same on each,
# so only one simulator uploads (see CODECOV_UPLOAD_DEVICE below). That avoids N
# uploads per commit and the question of how Codecov combines them.
#
# Coverage is best effort. Any failure after the early exits below (checking the
# inputs, downloading and running the tools, converting, uploading) logs a warning
# and lets the build pass, so a flaky tool download never turns a good build red.
#
# Required: a secret environment variable CODECOV_TOKEN in the workflow. The Codecov
# CLI reads it from its environment, so it is never put on a command line.
# Optional: CODECOV_SLUG (owner/repo) overrides the default below. The slug is
# passed explicitly because the test machine may have no Git checkout to read
# it from. It is not a secret.
# Optional: CODECOV_UPLOAD_DEVICE is the simulator that uploads, matched exactly
# against CI_TEST_DESTINATION_DEVICE_TYPE (for example "iPhone 16"). It is not a
# secret. If CI_TEST_DESTINATION_DEVICE_TYPE is empty, every run uploads rather
# than none.
#
# Tests for this script's own logic, with stand-in tools and no network, are in
# scripts/test-ci-post-xcodebuild.sh. Run them after changing anything here.
CODECOV_SLUG="${CODECOV_SLUG:-CodeLikeALittleOldLady/my-first-iphone-app}"
CODECOV_UPLOAD_DEVICE="${CODECOV_UPLOAD_DEVICE:-iPhone 16}"

# The Codecov CLI is pinned to one version and one SHA-256, so every run uses the
# exact binary we tested, and a swapped or damaged download is refused before it
# runs. The CLI receives CODECOV_TOKEN, which is why it is checked.
#
# The pair below is the known good default. To try or move to another version
# without a pull request, set BOTH CODECOV_CLI_VERSION and CODECOV_CLI_SHA256 in
# the workflow's environment. They are not secrets. They must change together,
# because the hash belongs to one version. Setting only one is an error. To find
# the pair for a version: download
# https://cli.codecov.io/<version>/macos/codecov, read its hash with
# `shasum -a 256 codecov`, and compare that with the published
# https://cli.codecov.io/<version>/macos/codecov.SHA256SUM. Once a new pair has
# been tried, put it here so the repository stays the record of what is known good.
DEFAULT_CODECOV_CLI_VERSION="v11.3.2"
DEFAULT_CODECOV_CLI_SHA256="c7957a4c7a0f80eee58f53cd8ec7ec6cbdacffdbabb427bdfc2ce2a23f794164"
CLI_PIN_PROBLEM=""
if [ -z "$CODECOV_CLI_VERSION" ] && [ -z "$CODECOV_CLI_SHA256" ]; then
  CODECOV_CLI_VERSION="$DEFAULT_CODECOV_CLI_VERSION"
  CODECOV_CLI_SHA256="$DEFAULT_CODECOV_CLI_SHA256"
  CLI_PIN_SOURCE="the script default"
elif [ -z "$CODECOV_CLI_VERSION" ] || [ -z "$CODECOV_CLI_SHA256" ]; then
  CLI_PIN_PROBLEM="set both CODECOV_CLI_VERSION and CODECOV_CLI_SHA256, or neither"
  CLI_PIN_SOURCE="the workflow environment"
else
  CLI_PIN_SOURCE="the workflow environment"
fi

# xcresultparser, which converts the result bundle, is pinned the same way. It is
# downloaded as the prebuilt universal binary from the project's GitHub release
# (no Homebrew, which compiled it from source on every run) and checked against its
# SHA-256 before it runs. The default pair is the known good one. To use another
# version without a pull request, set BOTH XCRESULTPARSER_VERSION (for example
# 3.0.0, no leading v) and XCRESULTPARSER_SHA256 in the workflow's environment.
# They are not secrets and must change together. To find the pair for a version:
# download https://github.com/a7ex/xcresultparser/releases/download/<version>/xcresultparser,
# read its hash with `shasum -a 256 xcresultparser`, and compare that with the
# digest GitHub lists for that release asset. Once a new pair has been tried, put
# it here. xcresultparser is third-party code, so it runs without CODECOV_TOKEN.
DEFAULT_XCRESULTPARSER_VERSION="3.0.0"
DEFAULT_XCRESULTPARSER_SHA256="83f60f088f316e3f02019264b291b2d945892fe350e1b04d0623428e31cde9fa"
XCRP_PIN_PROBLEM=""
if [ -z "$XCRESULTPARSER_VERSION" ] && [ -z "$XCRESULTPARSER_SHA256" ]; then
  XCRESULTPARSER_VERSION="$DEFAULT_XCRESULTPARSER_VERSION"
  XCRESULTPARSER_SHA256="$DEFAULT_XCRESULTPARSER_SHA256"
  XCRP_PIN_SOURCE="the script default"
elif [ -z "$XCRESULTPARSER_VERSION" ] || [ -z "$XCRESULTPARSER_SHA256" ]; then
  XCRP_PIN_PROBLEM="set both XCRESULTPARSER_VERSION and XCRESULTPARSER_SHA256, or neither"
  XCRP_PIN_SOURCE="the workflow environment"
else
  XCRP_PIN_SOURCE="the workflow environment"
fi

# 1. Only act on a test run that produced a result bundle.
if [ "$CI_XCODEBUILD_ACTION" != "test-without-building" ]; then
  echo "Coverage upload: skipping ($CI_XCODEBUILD_ACTION has no coverage)."
  exit 0
fi

if [ -z "$CI_RESULT_BUNDLE_PATH" ] || [ ! -d "$CI_RESULT_BUNDLE_PATH" ]; then
  echo "Coverage upload: no result bundle found, skipping."
  exit 0
fi

if [ -z "$CODECOV_TOKEN" ]; then
  echo "Coverage upload: CODECOV_TOKEN is not set, skipping."
  exit 0
fi

# 1b. Upload from one simulator only. The device type is always logged, so if the
#     value differs from what we expect, the log shows what to put in
#     CODECOV_UPLOAD_DEVICE. A mismatch means no upload for that commit, which
#     Codecov shows as no data, not as a rejected report.
if [ -n "$CI_TEST_DESTINATION_DEVICE_TYPE" ]; then
  if [ "$CI_TEST_DESTINATION_DEVICE_TYPE" != "$CODECOV_UPLOAD_DEVICE" ]; then
    echo "Coverage upload: skipping device '$CI_TEST_DESTINATION_DEVICE_TYPE' ($CI_TEST_DESTINATION_RUNTIME). Only '$CODECOV_UPLOAD_DEVICE' uploads."
    exit 0
  fi
  echo "Coverage upload: device '$CI_TEST_DESTINATION_DEVICE_TYPE' ($CI_TEST_DESTINATION_RUNTIME) is the uploading device."
else
  echo "Coverage upload: CI_TEST_DESTINATION_DEVICE_TYPE is not set, so this run uploads."
fi

# Log which stage failed, then return non-zero so upload_coverage stops.
stage_failed() {
  echo "Coverage upload: $1 failed."
  return 1
}

# Download a file over HTTPS only, including after redirects, with limits so a
# stalled connection cannot hold the build up. Usage: fetch_https OUTPUT_FILE URL
fetch_https() {
  curl -sSfL --proto '=https' --proto-redir '=https' --tlsv1.2 \
    --connect-timeout 15 --max-time 120 --retry 2 --retry-delay 2 \
    -o "$1" "$2"
}

# Print a file's SHA-256, and fail if shasum fails. Capturing shasum's own output
# and trimming it in the shell, not in a pipe, keeps its exit code. Usage: sha256_of FILE
sha256_of() {
  _sha_out="$(shasum -a 256 "$1")" || return 1
  printf '%s' "${_sha_out%% *}"
}

# Remove the temporary folder when the script ends, however it ends.
cleanup_work_dir() {
  if [ -n "$WORK_DIR" ] && [ "$WORK_DIR" != "/" ]; then
    rm -rf "$WORK_DIR"
  fi
  return 0
}

# Check every input before anything is downloaded or converted. The pins and the
# commit may come from the workflow environment, and they end up in URLs, in a
# comparison and on a command line. Sets BRANCH, UPLOAD_SHA and PR_NUMBER.
check_inputs() {
  [ -z "$XCRP_PIN_PROBLEM" ] || { echo "Coverage upload: $XCRP_PIN_PROBLEM."; stage_failed "reading the xcresultparser pin"; return 1; }
  XCRESULTPARSER_SHA256="$(printf '%s' "$XCRESULTPARSER_SHA256" | tr 'A-F' 'a-f')"
  printf '%s' "$XCRESULTPARSER_VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Coverage upload: XCRESULTPARSER_VERSION must look like 3.0.0."; stage_failed "reading the xcresultparser pin"; return 1; }
  printf '%s' "$XCRESULTPARSER_SHA256" | grep -Eq '^[0-9a-f]{64}$' || { echo "Coverage upload: XCRESULTPARSER_SHA256 must be 64 hex characters."; stage_failed "reading the xcresultparser pin"; return 1; }

  [ -z "$CLI_PIN_PROBLEM" ] || { echo "Coverage upload: $CLI_PIN_PROBLEM."; stage_failed "reading the Codecov CLI pin"; return 1; }
  CODECOV_CLI_SHA256="$(printf '%s' "$CODECOV_CLI_SHA256" | tr 'A-F' 'a-f')"
  printf '%s' "$CODECOV_CLI_VERSION" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Coverage upload: CODECOV_CLI_VERSION must look like v11.3.2."; stage_failed "reading the Codecov CLI pin"; return 1; }
  printf '%s' "$CODECOV_CLI_SHA256" | grep -Eq '^[0-9a-f]{64}$' || { echo "Coverage upload: CODECOV_CLI_SHA256 must be 64 hex characters."; stage_failed "reading the Codecov CLI pin"; return 1; }

  # Codecov matches a pull request by the commit it was made from. Apple documents
  # CI_PULL_REQUEST_SOURCE_COMMIT as that commit, "the same value as CI_COMMIT",
  # while the build tests it merged with the target branch. Prefer the source
  # commit when it is set. Pull request builds use different variables from
  # branch builds for the branch as well.
  BRANCH="${CI_PULL_REQUEST_SOURCE_BRANCH:-$CI_BRANCH}"
  UPLOAD_SHA="${CI_PULL_REQUEST_SOURCE_COMMIT:-$CI_COMMIT}"
  PR_NUMBER="$CI_PULL_REQUEST_NUMBER"
  printf '%s' "$UPLOAD_SHA" | grep -Eq '^[0-9a-f]{40}$' || { echo "Coverage upload: the commit to upload as must be 40 hex characters, and is '$UPLOAD_SHA'."; stage_failed "reading the commit"; return 1; }
  [ -n "$BRANCH" ] || { echo "Coverage upload: no branch name (CI_BRANCH and CI_PULL_REQUEST_SOURCE_BRANCH are empty)."; stage_failed "reading the branch"; return 1; }
  if [ -n "$PR_NUMBER" ]; then
    printf '%s' "$PR_NUMBER" | grep -Eq '^[0-9]+$' || { echo "Coverage upload: the pull request number must be digits, and is '$PR_NUMBER'."; stage_failed "reading the pull request number"; return 1; }
  fi
  return 0
}

upload_coverage() {
  check_inputs || return 1

  WORK_DIR="$(mktemp -d)" || { stage_failed "creating a temp directory"; return 1; }
  trap cleanup_work_dir EXIT

  # 2. Get the converter. Every Xcode Cloud run starts on a clean machine, so this
  #    happens on each test run rather than once in ci_post_clone.sh. Download the
  #    pinned release binary and check it against the pinned hash before it is made
  #    executable. A mismatch stops the upload and nothing is run, and there is no
  #    fallback to another version or to Homebrew, which would defeat the pin. Any
  #    xcresultparser already on the machine is ignored on purpose.
  echo "Coverage upload: xcresultparser $XCRESULTPARSER_VERSION, from $XCRP_PIN_SOURCE."
  XCRESULTPARSER="$WORK_DIR/xcresultparser"
  fetch_https "$XCRESULTPARSER" "https://github.com/a7ex/xcresultparser/releases/download/$XCRESULTPARSER_VERSION/xcresultparser" || { stage_failed "downloading xcresultparser $XCRESULTPARSER_VERSION"; return 1; }
  XCRP_ACTUAL_SHA256="$(sha256_of "$XCRESULTPARSER")" || { stage_failed "hashing the xcresultparser download"; return 1; }
  if [ "$XCRP_ACTUAL_SHA256" != "$XCRESULTPARSER_SHA256" ]; then
    echo "Coverage upload: xcresultparser $XCRESULTPARSER_VERSION does not match its pinned hash."
    echo "Coverage upload:   expected $XCRESULTPARSER_SHA256"
    echo "Coverage upload:   got      $XCRP_ACTUAL_SHA256"
    stage_failed "verifying the xcresultparser download"
    return 1
  fi
  chmod +x "$XCRESULTPARSER" || { stage_failed "making xcresultparser executable"; return 1; }
  # Run it once with no token in its environment. This logs the version it reports,
  # and shows at once if the binary will not run on this machine.
  XCRP_REPORTED="$(env -u CODECOV_TOKEN "$XCRESULTPARSER" --version 2>&1)" || { echo "Coverage upload: $XCRP_REPORTED"; stage_failed "running xcresultparser"; return 1; }
  echo "Coverage upload: xcresultparser reports version $XCRP_REPORTED."

  # 3. Convert the .xcresult bundle to Cobertura XML.
  #    Test bundles are included here; codecov.yml ignores them.
  #    (xcresultparser's -t filter does not apply to Cobertura output.)
  #    The token is removed from its environment, since it is third-party code.
  env -u CODECOV_TOKEN "$XCRESULTPARSER" --output-format cobertura "$CI_RESULT_BUNDLE_PATH" > "$WORK_DIR/coverage.xml" || { stage_failed "converting the result bundle"; return 1; }

  # 3b. Make the file paths repo-relative. xcresultparser writes absolute paths
  #     on the Xcode Cloud machine (/Volumes/workspace/repository/photocleanup/...),
  #     which match no file in the repository, so Codecov rejected the report.
  #     Stripping the checkout prefix here leaves paths like
  #     photocleanup/photocleanup/UI/ContentView.swift. The default is the
  #     prefix seen in a real report; CI_PRIMARY_REPOSITORY_PATH is used when set.
  #     The prefix is taken literally, not as a pattern, and only filename="..."
  #     attributes are rewritten.
  REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-/Volumes/workspace/repository}"
  while [ "${REPO_ROOT%/}" != "$REPO_ROOT" ]; do REPO_ROOT="${REPO_ROOT%/}"; done
  [ -n "$REPO_ROOT" ] || { echo "Coverage upload: the repository path is empty or only slashes."; stage_failed "reading the repository path"; return 1; }
  REPO_ROOT_PATTERN="$(printf '%s' "$REPO_ROOT" | sed 's/[][\.*^$#]/\\&/g')"
  sed "s#filename=\"${REPO_ROOT_PATTERN}/#filename=\"#g" "$WORK_DIR/coverage.xml" > "$WORK_DIR/coverage-relative.xml" || { stage_failed "making coverage paths repo-relative"; return 1; }
  # If any file name is still absolute, the rewrite did not match. Say so, so the log shows why.
  if grep -q 'filename="/' "$WORK_DIR/coverage-relative.xml"; then
    echo "Coverage upload: warning, absolute paths remain after the rewrite."
  fi

  # 3c. Build the file list the CLI sends with the report (the "network"). The
  #     CLI lists the files in the folder it runs from. The test machine has no
  #     source checkout, only ci_scripts/, so that list held just this script,
  #     and every Xcode Cloud upload was rejected as unusable. The same report
  #     was accepted when uploaded from a folder holding the repo's files, and
  #     rejected from a folder holding one file, so the list appears to be what
  #     matters. We have not confirmed how Codecov uses it.
  #     The report already names the real repository files, so create an empty
  #     stand-in for each one and upload from that folder. Codecov reads the real
  #     source from GitHub. The CLI counts empty files in the list.
  #     The names go to a file first, and the loop reads that file, so no exit
  #     code is lost in a pipe, and an empty list is an error and not a quiet success.
  NETWORK_DIR="$WORK_DIR/network"
  mkdir -p "$NETWORK_DIR" || { stage_failed "creating the file list folder"; return 1; }
  grep -o 'filename="[^"]*"' "$WORK_DIR/coverage-relative.xml" > "$WORK_DIR/filenames.raw"
  [ $? -le 1 ] || { stage_failed "reading file names from the coverage report"; return 1; }
  sed 's/^filename="//; s/"$//' "$WORK_DIR/filenames.raw" > "$WORK_DIR/filenames.txt" || { stage_failed "reading file names from the coverage report"; return 1; }
  [ -s "$WORK_DIR/filenames.txt" ] || { echo "Coverage upload: the coverage report names no files."; stage_failed "finding file names in the coverage report"; return 1; }
  MADE=0; SKIPPED=0
  while IFS= read -r f; do
    # An empty name, or one still absolute after the rewrite, is not a repository
    # file. Skip it, and count it, so one stray entry does not lose the whole upload.
    # This comes first: a skipped path is never created, so a ".." inside it cannot
    # climb out of anything, and must not cost the upload either.
    case "$f" in
      ""|/*) SKIPPED=$((SKIPPED + 1)); continue ;;
    esac
    # File names come from the report. Refuse any relative one that would climb out
    # of the folder it is about to be created in.
    case "/$f/" in
      */../*) echo "Coverage upload: the report names a path that climbs out of the repository: $f"; stage_failed "building the file list"; return 1 ;;
    esac
    mkdir -p "$NETWORK_DIR/$(dirname "$f")" && : > "$NETWORK_DIR/$f" || { stage_failed "building the file list"; return 1; }
    MADE=$((MADE + 1))
  done < "$WORK_DIR/filenames.txt"
  echo "Coverage upload: file list has $MADE stand-in files, and $SKIPPED skipped (empty or absolute paths)."
  [ "$MADE" -gt 0 ] || { echo "Coverage upload: none of the file names in the report is a repository path."; stage_failed "building the file list"; return 1; }

  # 4. Download the pinned Codecov CLI and check it against the pinned hash before
  #    it is made executable. A mismatch stops the upload and nothing is run. There
  #    is no fallback to a newer version, because that would defeat the pin.
  echo "Coverage upload: Codecov CLI $CODECOV_CLI_VERSION, from $CLI_PIN_SOURCE."
  fetch_https "$WORK_DIR/codecov" "https://cli.codecov.io/$CODECOV_CLI_VERSION/macos/codecov" || { stage_failed "downloading the Codecov CLI $CODECOV_CLI_VERSION"; return 1; }
  CLI_ACTUAL_SHA256="$(sha256_of "$WORK_DIR/codecov")" || { stage_failed "hashing the Codecov CLI download"; return 1; }
  if [ "$CLI_ACTUAL_SHA256" != "$CODECOV_CLI_SHA256" ]; then
    echo "Coverage upload: Codecov CLI $CODECOV_CLI_VERSION does not match its pinned hash."
    echo "Coverage upload:   expected $CODECOV_CLI_SHA256"
    echo "Coverage upload:   got      $CLI_ACTUAL_SHA256"
    stage_failed "verifying the Codecov CLI download"
    return 1
  fi
  chmod +x "$WORK_DIR/codecov" || { stage_failed "making the Codecov CLI executable"; return 1; }

  # 5. Say what is about to be uploaded, and as what. For a pull request build, log
  #    all three commits, so the log shows whether CI_COMMIT and the source commit
  #    really agree and which one was uploaded.
  if [ -n "$PR_NUMBER" ]; then
    echo "Coverage upload: pull request #$PR_NUMBER, $CI_PULL_REQUEST_SOURCE_BRANCH into $CI_PULL_REQUEST_TARGET_BRANCH."
    echo "Coverage upload:   CI_COMMIT=$CI_COMMIT"
    echo "Coverage upload:   source commit=$CI_PULL_REQUEST_SOURCE_COMMIT, target commit=$CI_PULL_REQUEST_TARGET_COMMIT"
    if [ -n "$CI_PULL_REQUEST_SOURCE_COMMIT" ] && [ "$CI_PULL_REQUEST_SOURCE_COMMIT" != "$CI_COMMIT" ]; then
      echo "Coverage upload:   note: CI_COMMIT and the source commit differ. Uploading with the source commit."
    fi
  fi
  echo "Coverage upload: uploading as commit $UPLOAD_SHA on branch $BRANCH${PR_NUMBER:+, pull request #$PR_NUMBER}."

  # 6. Upload from the file list folder built in step 3c. Uploads run from
  #    ci_scripts/ and then from the repository root both listed only this
  #    script, because that is all the test machine has (see the "network"
  #    section of a downloaded upload). The stand-in folder lists exactly the
  #    files the report names, such as photocleanup/photocleanup/UI/ContentView.swift.
  #    Observed on Codecov (dev, f42d96b): the two app files at 9 of 9 lines.
  #    The report has 9 lines for them, so none are dropped. Uploads made from a
  #    machine holding the real source files showed 6 of 6, so the brace-only lines
  #    were dropped there. That looks like the CLI's file fixes reading the local
  #    file contents, which are empty here. Not confirmed. Tracked-line counts may
  #    therefore differ between upload routes. The test files in the report are
  #    removed by the ignore rules in codecov.yml.
  #    Slug, commit and branch are passed explicitly, so nothing is read from Git.
  #    The arguments are built with set --, so each stays one word whatever it holds.
  #    CODECOV_TOKEN is not an argument: the CLI reads it from its environment, so it
  #    is not in the process list or in the verbose log.
  #    -v is a global option, so it goes before the subcommand. It logs what the CLI
  #    does, which is the only way to see more than Codecov's generic rejection.
  #    --network-root-folder says where the file list starts. Its default is the
  #    current directory; it is passed explicitly so the log shows the intent.
  #    --fail-on-error makes an upload error exit non-zero. Without it the
  #    "uploading to Codecov failed" message may never print. The build still passes.
  #    --flag xcode-cloud labels this upload. The GitHub Actions workflow
  #    (.github/workflows/tests.yml) uploads the same commit as github-actions, and
  #    without the flags Codecov would merge the two reports into one number.
  set -- -v upload-process \
    --fail-on-error \
    --network-root-folder "$NETWORK_DIR" \
    --git-service github \
    --slug "$CODECOV_SLUG" \
    --sha "$UPLOAD_SHA" \
    --branch "$BRANCH"
  if [ -n "$PR_NUMBER" ]; then
    set -- "$@" --pr "$PR_NUMBER"
  fi
  set -- "$@" --file "$WORK_DIR/coverage-relative.xml" --disable-search --flag xcode-cloud
  (
    cd "$NETWORK_DIR" || exit 1
    # Log what the CLI will see, so a rejected upload can be diagnosed from the log.
    echo "Coverage upload: running from $(pwd), $(find . -type f | wc -l | tr -d ' ') files visible."
    export CODECOV_TOKEN
    "$WORK_DIR/codecov" "$@"
  ) || { stage_failed "uploading to Codecov"; return 1; }
}

# Reporting is optional: whatever failed, the test result stands.
upload_coverage || echo "Coverage upload: skipped after the failure above (build continues)."
exit 0
