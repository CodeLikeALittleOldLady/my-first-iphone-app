#!/bin/sh
#
# ci_post_xcodebuild.sh
#
# Xcode Cloud runs this script after every xcodebuild call in every action.
# For a workflow with a Build action and a Test action on N simulators,
# that is 1 (build) + 1 (build-for-testing) + N (test-without-building) runs.
#
# Only test-without-building produces coverage, so every other run exits early.
# Each simulator uploads its own report. Codecov combines uploads for the same
# commit, but we have not checked that the combined numbers equal a single
# upload. Running the workflow on one simulator avoids the question.
#
# Coverage is best effort. Any failure after the early exits below (installing
# the converter, converting, downloading the CLI, uploading) logs a warning
# and lets the build pass, so a flaky tool download never turns a good build red.
#
# Required: a secret environment variable CODECOV_TOKEN in the workflow.
# Optional: CODECOV_SLUG (owner/repo) overrides the default below. The slug is
# passed explicitly because the test machine may have no Git checkout to read
# it from. It is not a secret.
CODECOV_SLUG="${CODECOV_SLUG:-CodeLikeALittleOldLady/my-first-iphone-app}"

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

# Log which stage failed, then return non-zero so upload_coverage stops.
stage_failed() {
  echo "Coverage upload: $1 failed."
  return 1
}

upload_coverage() {
  WORK_DIR="$(mktemp -d)" || { stage_failed "creating a temp directory"; return 1; }

  # 2. Install the converter. Every Xcode Cloud run starts on a clean machine,
  #    so this happens on each test run rather than once in ci_post_clone.sh.
  if ! command -v xcresultparser >/dev/null 2>&1; then
    brew tap a7ex/homebrew-formulae || { stage_failed "installing xcresultparser (brew tap)"; return 1; }
    brew install xcresultparser || { stage_failed "installing xcresultparser (brew install)"; return 1; }
  fi

  # 3. Convert the .xcresult bundle to Cobertura XML.
  #    Test bundles are included here; codecov.yml ignores them.
  #    (xcresultparser's -t filter does not apply to Cobertura output.)
  xcresultparser --output-format cobertura "$CI_RESULT_BUNDLE_PATH" > "$WORK_DIR/coverage.xml" || { stage_failed "converting the result bundle"; return 1; }

  # 3b. Make the file paths repo-relative. xcresultparser writes absolute paths
  #     on the Xcode Cloud machine (/Volumes/workspace/repository/photocleanup/...),
  #     which match no file in the repository, so Codecov rejected the report.
  #     Stripping the checkout prefix here leaves paths like
  #     photocleanup/photocleanup/UI/ContentView.swift. The default is the
  #     prefix seen in a real report; CI_PRIMARY_REPOSITORY_PATH is used when set.
  REPO_ROOT="${CI_PRIMARY_REPOSITORY_PATH:-/Volumes/workspace/repository}"
  sed "s#${REPO_ROOT}/##g" "$WORK_DIR/coverage.xml" > "$WORK_DIR/coverage-relative.xml" || { stage_failed "making coverage paths repo-relative"; return 1; }
  # If any file name is still absolute, the rewrite did not match. Say so, so the log shows why.
  if grep -q 'filename="/' "$WORK_DIR/coverage-relative.xml"; then
    echo "Coverage upload: warning, absolute paths remain after the rewrite."
  fi

  # 4. Download the Codecov CLI.
  curl -sSfL -o "$WORK_DIR/codecov" https://cli.codecov.io/latest/macos/codecov || { stage_failed "downloading the Codecov CLI"; return 1; }
  chmod +x "$WORK_DIR/codecov" || { stage_failed "making the Codecov CLI executable"; return 1; }

  # 5. Work out branch and PR. Pull request builds use different variables
  #    from branch builds.
  BRANCH="${CI_PULL_REQUEST_SOURCE_BRANCH:-$CI_BRANCH}"
  PR_ARGS=""
  if [ -n "$CI_PULL_REQUEST_NUMBER" ]; then
    PR_ARGS="--pr $CI_PULL_REQUEST_NUMBER"
  fi

  # 6. Upload from the repository root. The CLI sends Codecov a list of the files
  #    it can see, and Codecov matches the report's file names against that list.
  #    Run from ci_scripts/, the first two real uploads listed only this script,
  #    and both were rejected as unusable. Run from the root, the list should hold
  #    the repo's files, such as photocleanup/photocleanup/UI/ContentView.swift.
  #    Slug, commit and branch are passed explicitly, so nothing is read from Git.
  (
    cd "$REPO_ROOT" || exit 1
    # Log what the CLI will see, so a rejected upload can be diagnosed from the log.
    echo "Coverage upload: running from $(pwd), $(find . -type f -not -path './.git/*' | wc -l | tr -d ' ') files visible."
    # -v is a global option, so it goes before the subcommand. It logs what the CLI
    #    does, which is the only way to see more than Codecov's generic rejection.
    # --network-root-folder says where the file list starts. Its default is the
    #    current directory; it is passed explicitly so the log shows the intent.
    # --fail-on-error makes an upload error exit non-zero. Without it the
    #    "uploading to Codecov failed" message may never print. The build still passes.
    "$WORK_DIR/codecov" -v upload-process \
      --fail-on-error \
      --network-root-folder "$REPO_ROOT" \
      --token "$CODECOV_TOKEN" \
      --git-service github \
      --slug "$CODECOV_SLUG" \
      --sha "$CI_COMMIT" \
      --branch "$BRANCH" \
      $PR_ARGS \
      --file "$WORK_DIR/coverage-relative.xml" \
      --disable-search
  ) || { stage_failed "uploading to Codecov"; return 1; }
}

# Reporting is optional: whatever failed, the test result stands.
upload_coverage || echo "Coverage upload: skipped after the failure above (build continues)."
exit 0
