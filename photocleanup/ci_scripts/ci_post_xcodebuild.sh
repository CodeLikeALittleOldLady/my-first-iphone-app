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

  # 6. Upload. Slug, commit and branch are passed explicitly because the source
  #    checkout may not be present on the machine that ran the tests.
  "$WORK_DIR/codecov" upload-process \
    --token "$CODECOV_TOKEN" \
    --git-service github \
    --slug "$CODECOV_SLUG" \
    --sha "$CI_COMMIT" \
    --branch "$BRANCH" \
    $PR_ARGS \
    --file "$WORK_DIR/coverage.xml" \
    --disable-search || { stage_failed "uploading to Codecov"; return 1; }
}

# Reporting is optional: whatever failed, the test result stands.
upload_coverage || echo "Coverage upload: skipped after the failure above (build continues)."
exit 0
