#!/bin/sh
#
# ci_post_xcodebuild.sh
#
# Xcode Cloud runs this script after every xcodebuild call in every action.
# For a workflow with a Build action and a Test action on N simulators,
# that is 1 (build) + 1 (build-for-testing) + N (test-without-building) runs.
#
# Only test-without-building produces coverage, so every other run exits early.
# Each simulator uploads its own report; Codecov merges uploads for the same
# commit, so the final numbers are the same as a single upload.
#
# Required: a secret environment variable CODECOV_TOKEN in the workflow.

set -e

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

WORK_DIR="$(mktemp -d)"

# 2. Install the converter. Every Xcode Cloud run starts on a clean machine,
#    so this happens on each test run rather than once in ci_post_clone.sh.
if ! command -v xcresultparser >/dev/null 2>&1; then
  brew tap a7ex/homebrew-formulae
  brew install xcresultparser
fi

# 3. Convert the .xcresult bundle to Cobertura XML.
#    Test bundles are included here; codecov.yml ignores them.
#    (xcresultparser's -t filter does not apply to Cobertura output.)
xcresultparser --output-format cobertura "$CI_RESULT_BUNDLE_PATH" > "$WORK_DIR/coverage.xml"

# 4. Download the Codecov CLI.
curl -sSfL -o "$WORK_DIR/codecov" https://cli.codecov.io/latest/macos/codecov
chmod +x "$WORK_DIR/codecov"

# 5. Work out branch and PR. Pull request builds use different variables
#    from branch builds.
BRANCH="${CI_PULL_REQUEST_SOURCE_BRANCH:-$CI_BRANCH}"
PR_ARGS=""
if [ -n "$CI_PULL_REQUEST_NUMBER" ]; then
  PR_ARGS="--pr $CI_PULL_REQUEST_NUMBER"
fi

# 6. Upload. Commit and branch are passed explicitly because the source
#    checkout may not be present on the machine that ran the tests.
#    A failed upload logs a warning instead of failing the build.
"$WORK_DIR/codecov" upload-process \
  --token "$CODECOV_TOKEN" \
  --git-service github \
  --sha "$CI_COMMIT" \
  --branch "$BRANCH" \
  $PR_ARGS \
  --file "$WORK_DIR/coverage.xml" \
  --disable-search \
  || echo "Coverage upload: Codecov upload failed (build continues)."
