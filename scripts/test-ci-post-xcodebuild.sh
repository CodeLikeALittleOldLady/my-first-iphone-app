#!/bin/sh
#
# test-ci-post-xcodebuild.sh
#
# Local tests for photocleanup/ci_scripts/ci_post_xcodebuild.sh. They run the real
# script with stand-in tools (curl, xcresultparser, the Codecov CLI, and sometimes
# shasum) put first on PATH, so nothing is downloaded and nothing is uploaded. They
# need no Xcode Cloud and no token. Run from anywhere:
#
#     sh scripts/test-ci-post-xcodebuild.sh
#
# Exit status is 0 if every check passed, 1 otherwise.
#
# What the stand-ins cannot show: how the real tools behave, and how Xcode Cloud's
# machine looks. These tests cover the script's own logic only.

HERE="$(cd "$(dirname "$0")" && pwd)"
SUT="$HERE/../photocleanup/ci_scripts/ci_post_xcodebuild.sh"
[ -f "$SUT" ] || { echo "cannot find $SUT"; exit 2; }

ROOT="$(mktemp -d)" || exit 2
trap 'rm -rf "$ROOT"' EXIT
STUBS="$ROOT/stubs"
mkdir -p "$STUBS"
REAL_SHASUM="$(command -v shasum)"
[ -n "$REAL_SHASUM" ] || { echo "shasum is needed to run these tests"; exit 2; }

PASS=0
FAIL=0

# ---- the stand-in tools -------------------------------------------------------

# curl: record the arguments, then serve a file chosen by the URL.
cat > "$STUBS/curl" <<'EOF'
#!/bin/sh
echo "$*" >> "$STUB_LOG/curl.args"
[ -n "$STUB_CURL_FAIL" ] && exit 22
out=""; url=""
while [ $# -gt 0 ]; do
  if [ "$1" = "-o" ]; then out="$2"; shift 2; continue; fi
  url="$1"; shift
done
case "$url" in
  https://cli.codecov.io/*) cp "$STUB_CLI_FILE" "$out" ;;
  https://github.com/a7ex/xcresultparser/*) cp "$STUB_XCRP_FILE" "$out" ;;
  *) echo "unexpected url: $url" >> "$STUB_LOG/curl.args"; exit 6 ;;
esac
EOF

# shasum: the real one, unless a test asks it to fail.
cat > "$STUBS/shasum" <<EOF
#!/bin/sh
[ -n "\$STUB_SHASUM_FAIL" ] && exit 1
exec "$REAL_SHASUM" "\$@"
EOF

# mktemp: the script asks for a plain temporary directory. On macOS that does not follow
# TMPDIR, so put it where each test can look, to check the script cleans up after itself.
cat > "$STUBS/mktemp" <<'EOF'
#!/bin/sh
exec /usr/bin/mktemp -d "${TMPDIR:-/tmp}/work.XXXXXXXX"
EOF

# The "downloaded" xcresultparser: reports a version, records whether it can see the
# token, and prints the coverage XML the test chose.
cat > "$ROOT/xcrp.bin" <<'EOF'
#!/bin/sh
if [ "$1" = "--version" ]; then
  [ -n "$STUB_XCRP_NORUN" ] && exit 1
  echo "9.9.9"; exit 0
fi
echo "token visible to xcresultparser: ${CODECOV_TOKEN:-no}" >> "$STUB_LOG/xcrp.env"
[ -n "$STUB_XCRP_FAIL" ] && exit 7
cat "$STUB_XML_FILE"
EOF

# The "downloaded" Codecov CLI: records its arguments, whether it can see the token in
# its environment, the folder it runs from, the files it can see there, and a copy of
# the report it was asked to upload.
cat > "$ROOT/cli.bin" <<'EOF'
#!/bin/sh
{
  echo "ARGS: $*"
  echo "TOKEN_IN_ENV: ${CODECOV_TOKEN:-unset}"
  echo "CWD: $(pwd)"
  find . -type f | sort | sed 's/^/FILE: /'
} >> "$STUB_LOG/cli.out"
prev=""
for a in "$@"; do
  [ "$prev" = "--file" ] && cp "$a" "$STUB_LOG/uploaded.xml"
  prev="$a"
done
exit "${STUB_CLI_EXIT:-0}"
EOF
chmod +x "$STUBS/curl" "$STUBS/shasum" "$STUBS/mktemp" "$ROOT/xcrp.bin" "$ROOT/cli.bin"

HASH_CLI="$("$REAL_SHASUM" -a 256 "$ROOT/cli.bin" | cut -d' ' -f1)"
HASH_XCRP="$("$REAL_SHASUM" -a 256 "$ROOT/xcrp.bin" | cut -d' ' -f1)"

COMMIT="0123456789abcdef0123456789abcdef01234567"
OTHER_COMMIT="fedcba9876543210fedcba9876543210fedcba98"
REPO="/Volumes/workspace/repository"

# ---- helpers ------------------------------------------------------------------

# xml_with NAME... : write a coverage report that names these files under $REPO. Each
# class also has a "name" attribute holding the repository path, to show that only
# filename="..." attributes are rewritten. A name that starts with / is used as given.
xml_with() {
  {
    echo '<?xml version="1.0"?>'
    echo '<coverage><packages>'
    for n in "$@"; do
      case "$n" in
        /*) echo "<class name=\"$REPO/pkg\" filename=\"$n\"/>" ;;
        *) echo "<class name=\"$REPO/pkg\" filename=\"$REPO/$n\"/>" ;;
      esac
    done
    echo '</packages></coverage>'
  } > "$ROOT/report.xml"
}

# run NAME [VAR=value ...] : run the script in its own folder, with a clean environment
# and a temporary folder of its own. Later assignments override the defaults. Sets STATUS
# and DIR, and keeps the script's output in $DIR/out.txt.
run() {
  DIR="$ROOT/case-$1"
  shift
  mkdir -p "$DIR/tmp" "$DIR/log" "$DIR/bundle"
  env -i PATH="$STUBS:/usr/bin:/bin" HOME="$HOME" TMPDIR="$DIR/tmp" \
    STUB_LOG="$DIR/log" STUB_CLI_FILE="$ROOT/cli.bin" STUB_XCRP_FILE="$ROOT/xcrp.bin" \
    STUB_XML_FILE="$ROOT/report.xml" \
    CODECOV_TOKEN=SECRET-TOKEN-VALUE \
    CODECOV_CLI_VERSION=v9.9.9 CODECOV_CLI_SHA256="$HASH_CLI" \
    XCRESULTPARSER_VERSION=9.9.9 XCRESULTPARSER_SHA256="$HASH_XCRP" \
    CI_XCODEBUILD_ACTION=test-without-building CI_RESULT_BUNDLE_PATH="$DIR/bundle" \
    CI_PRIMARY_REPOSITORY_PATH="$REPO" CI_COMMIT="$COMMIT" CI_BRANCH=dev \
    "$@" sh "$SUT" > "$DIR/out.txt" 2>&1
  STATUS=$?
}

pass() { PASS=$((PASS + 1)); echo "  ok   $1"; }
fail() {
  FAIL=$((FAIL + 1)); echo "  FAIL $1"
  echo "       script output:"; sed 's/^/         /' "$DIR/out.txt" | head -20
  if [ -s "$DIR/log/cli.out" ]; then echo "       CLI saw:"; sed 's/^/         /' "$DIR/log/cli.out" | head -12; fi
}
expect()     { _n="$1"; shift; if "$@"; then pass "$_n"; else fail "$_n"; fi; }
expect_not() { _n="$1"; shift; if "$@"; then fail "$_n"; else pass "$_n"; fi; }
section()    { echo; echo "$1"; }

# Checks on the last run.
status_is()      { [ "$STATUS" = "$1" ]; }
out_has()        { grep -qF -- "$1" "$DIR/out.txt"; }
ran_cli()        { [ -s "$DIR/log/cli.out" ]; }
cli_has()        { grep -qF -- "$1" "$DIR/log/cli.out" 2>/dev/null; }
cli_args_have()  { grep '^ARGS:' "$DIR/log/cli.out" 2>/dev/null | grep -qF -- "$1"; }
log_has()        { grep -qF -- "$2" "$DIR/log/$1" 2>/dev/null; }
no_downloads()   { [ ! -s "$DIR/log/curl.args" ]; }
tmp_is_empty()   { [ -z "$(ls -A "$DIR/tmp")" ]; }

# ---- the tests ----------------------------------------------------------------

section "A normal run"
xml_with "photocleanup/photocleanup/UI/ContentView.swift" "photocleanup/photocleanup/PhotoCleanupApp.swift"
run normal
expect "exits 0" status_is 0
expect "uploads" ran_cli
expect "uploads as CI_COMMIT on the branch" cli_args_have "--sha $COMMIT --branch dev"
expect "lists the first repo file as a relative stand-in" cli_has "FILE: ./photocleanup/photocleanup/UI/ContentView.swift"
expect "lists the second repo file as a relative stand-in" cli_has "FILE: ./photocleanup/photocleanup/PhotoCleanupApp.swift"
expect "runs the CLI from the stand-in folder" cli_has "/network"
expect_not "passes no pull request flag for a push" cli_args_have "--pr"
expect "labels the upload with the xcode-cloud flag" cli_args_have "--flag xcode-cloud"
expect "cleans up its temporary folder" tmp_is_empty

section "The token"
expect_not "is not on the CLI's command line" cli_args_have "SECRET-TOKEN-VALUE"
expect_not "has no --token argument" cli_args_have "--token"
expect "is in the CLI's environment" cli_has "TOKEN_IN_ENV: SECRET-TOKEN-VALUE"
expect "is hidden from xcresultparser" log_has xcrp.env "token visible to xcresultparser: no"
expect_not "is not printed by the script" out_has "SECRET-TOKEN-VALUE"

section "Downloads"
expect "use HTTPS only" log_has curl.args "--proto =https"
expect "use HTTPS only after redirects" log_has curl.args "--proto-redir =https"
expect "require TLS 1.2 or later" log_has curl.args "--tlsv1.2"
expect "have a connect time limit" log_has curl.args "--connect-timeout 15"
expect "have a total time limit" log_has curl.args "--max-time 120"
run curl-fails STUB_CURL_FAIL=1
expect "a failed download exits 0" status_is 0
expect "  and names its stage" out_has "downloading xcresultparser 9.9.9 failed"
expect_not "  and the CLI did not run" ran_cli
expect "  and the temporary folder is still cleaned up" tmp_is_empty

section "Hash checks"
run xcrp-hash-wrong XCRESULTPARSER_SHA256="$HASH_CLI"
expect "xcresultparser with the wrong hash is refused" out_has "xcresultparser 9.9.9 does not match its pinned hash"
expect_not "  and nothing is uploaded" ran_cli
expect "  and the temporary folder is cleaned up" tmp_is_empty
run cli-hash-wrong CODECOV_CLI_SHA256="$HASH_XCRP"
expect "the Codecov CLI with the wrong hash is refused" out_has "Codecov CLI v9.9.9 does not match its pinned hash"
expect_not "  and the CLI did not run" ran_cli
run default-pins CODECOV_CLI_VERSION= CODECOV_CLI_SHA256= XCRESULTPARSER_VERSION= XCRESULTPARSER_SHA256=
expect "with no overrides the script's own pins apply" out_has "from the script default"
expect_not "  and the stand-ins, which do not match them, are refused" ran_cli
run shasum-fails STUB_SHASUM_FAIL=1
expect "a shasum failure is reported as a hashing failure" out_has "hashing the xcresultparser download failed"
expect_not "  and not as a mismatch" out_has "does not match"

section "Pins from the environment"
run pin-version-only CODECOV_CLI_SHA256=
expect "setting only the CLI version is rejected" out_has "set both CODECOV_CLI_VERSION and CODECOV_CLI_SHA256, or neither"
expect "  before anything is downloaded" no_downloads
run pin-hash-only XCRESULTPARSER_VERSION=
expect "setting only the xcresultparser hash is rejected" out_has "set both XCRESULTPARSER_VERSION and XCRESULTPARSER_SHA256, or neither"
expect "  before anything is downloaded" no_downloads
run bad-cli-version CODECOV_CLI_VERSION=11.3.2
expect "a CLI version without the leading v is rejected" out_has "CODECOV_CLI_VERSION must look like v11.3.2"
run bad-cli-version-path CODECOV_CLI_VERSION="v9.9.9/../latest"
expect "a CLI version that climbs the URL is rejected" out_has "CODECOV_CLI_VERSION must look like v11.3.2"
run bad-cli-hash CODECOV_CLI_SHA256=abc123
expect "a short CLI hash is rejected" out_has "CODECOV_CLI_SHA256 must be 64 hex characters"
run bad-xcrp-version XCRESULTPARSER_VERSION=v3.0.0
expect "an xcresultparser version with a leading v is rejected" out_has "XCRESULTPARSER_VERSION must look like 3.0.0"
run bad-xcrp-hash XCRESULTPARSER_SHA256=nothex
expect "a malformed xcresultparser hash is rejected" out_has "XCRESULTPARSER_SHA256 must be 64 hex characters"
expect "  with no download attempted" no_downloads
UPPER_CLI="$(printf '%s' "$HASH_CLI" | tr 'a-f' 'A-F')"
run upper-hash CODECOV_CLI_SHA256="$UPPER_CLI"
expect "an uppercase hash is accepted" ran_cli
run bad-cli-pin-checked-first CODECOV_CLI_VERSION=nonsense
expect "a bad CLI pin is caught before xcresultparser is even downloaded" no_downloads

section "Input checks happen before any download"
run bad-commit CI_COMMIT=abc
expect "a commit that is not 40 hex characters is rejected" out_has "the commit to upload as must be 40 hex characters"
expect "  with nothing downloaded" no_downloads
run no-branch CI_BRANCH=
expect "an empty branch is rejected" out_has "no branch name"
expect "  with nothing downloaded" no_downloads
run bad-pr-number CI_PULL_REQUEST_NUMBER=12x CI_PULL_REQUEST_SOURCE_COMMIT="$COMMIT" CI_PULL_REQUEST_SOURCE_BRANCH=feat/x
expect "a pull request number that is not digits is rejected" out_has "the pull request number must be digits"
expect "  with nothing downloaded" no_downloads

section "Which simulator uploads"
run device-match CI_TEST_DESTINATION_DEVICE_TYPE="iPhone 16" CI_TEST_DESTINATION_RUNTIME="iOS 27.2"
expect "the named device uploads" ran_cli
run device-pro CI_TEST_DESTINATION_DEVICE_TYPE="iPhone 16 Pro" CI_TEST_DESTINATION_RUNTIME="iOS 27.2"
expect "iPhone 16 Pro does not match iPhone 16" out_has "skipping device 'iPhone 16 Pro'"
expect_not "  and does not upload" ran_cli
expect "  and downloads nothing" no_downloads
run device-unset
expect "with no device type set, the run uploads" out_has "CI_TEST_DESTINATION_DEVICE_TYPE is not set, so this run uploads"
expect "  and does" ran_cli
run device-override CODECOV_UPLOAD_DEVICE="iPhone SE (3rd generation)" CI_TEST_DESTINATION_DEVICE_TYPE="iPhone SE (3rd generation)"
expect "CODECOV_UPLOAD_DEVICE changes which device uploads, parentheses included" ran_cli

section "Early exits"
run not-test-action CI_XCODEBUILD_ACTION=build-for-testing
expect "a build-for-testing run exits 0 without work" status_is 0
expect "  and says there is no coverage" out_has "has no coverage"
run no-token CODECOV_TOKEN=
expect "with no token, it skips" out_has "CODECOV_TOKEN is not set, skipping"
expect "  and downloads nothing" no_downloads

section "Rewriting the repository path"
xml_with "photocleanup/A.swift"
run root-trailing-slash CI_PRIMARY_REPOSITORY_PATH="$REPO/"
expect "a trailing slash on the repository path still rewrites" cli_has "FILE: ./photocleanup/A.swift"
run root-two-slashes CI_PRIMARY_REPOSITORY_PATH="$REPO//"
expect "so do two trailing slashes" cli_has "FILE: ./photocleanup/A.swift"
run root-only-slash CI_PRIMARY_REPOSITORY_PATH=/
expect "a path of only slashes is rejected, not applied" out_has "the repository path is empty or only slashes"
# A dot in the prefix must match a dot, not any character. The report below names
# /VolumesXworkspace/..., which a pattern "Volumes.workspace" would wrongly match.
echo '<coverage><class filename="/VolumesXworkspace/repository/photocleanup/B.swift"/></coverage>' > "$ROOT/report.xml"
run root-literal CI_PRIMARY_REPOSITORY_PATH="/Volumes.workspace/repository"
expect "the prefix is literal, so a dot does not match any character" out_has "none of the file names in the report is a repository path"
expect_not "  and nothing is uploaded" ran_cli
xml_with "photocleanup/C.swift"
run scoped-rewrite
expect "the uploaded report has the relative file name" log_has uploaded.xml "filename=\"photocleanup/C.swift\""
expect "  and a name attribute that held the path is left alone" log_has uploaded.xml "name=\"$REPO/pkg\""

section "Building the stand-in file list"
xml_with "photocleanup/My File.swift" " leading-space.swift" "photocleanup/my..file.swift"
run odd-names
expect "a name with a space keeps it" cli_has "FILE: ./photocleanup/My File.swift"
expect "a leading space is kept" cli_has "FILE: ./ leading-space.swift"
expect "a name containing two dots is accepted" cli_has "FILE: ./photocleanup/my..file.swift"
xml_with "photocleanup/../../escape.swift" "photocleanup/ok.swift"
run traversal
expect "a path that climbs out is refused" out_has "climbs out of the repository"
expect_not "  and nothing is uploaded" ran_cli
xml_with "photocleanup/Good.swift" "/Applications/Xcode.app/Contents/Dev/Foo.h"
run absolute-left-over
expect "an absolute path outside the repo is skipped and counted" out_has "1 skipped (empty or absolute paths)"
expect "  the repository file is still listed" cli_has "FILE: ./photocleanup/Good.swift"
expect_not "  and no Applications folder is made" cli_has "FILE: ./Applications"
# An absolute path outside the repo is skipped even when it contains "..": it is never
# created, so the ".." cannot climb out of anything, and it must not sink the upload.
xml_with "photocleanup/Good.swift" "/Applications/Xcode.app/Contents/Dev/../Foo.h"
run absolute-with-dotdot
expect "an outside absolute path containing .. is skipped, not fatal" out_has "1 skipped (empty or absolute paths)"
expect_not "  and does not abort the upload with a traversal error" out_has "climbs out of the repository"
expect "  and the repository file is still uploaded" cli_has "FILE: ./photocleanup/Good.swift"
expect_not "  and nothing is created for the outside path" cli_has "FILE: ./Applications"
xml_with "photocleanup/Good.swift" "photocleanup/../../Escape.swift"
run relative-with-dotdot
expect "a relative path that climbs out is still refused" out_has "climbs out of the repository"
expect_not "  and nothing is uploaded" ran_cli
echo '<coverage><class filename="/Applications/Xcode.app/Foo.h"/></coverage>' > "$ROOT/report.xml"
run only-absolute
expect "a report with only outside paths is an error" out_has "none of the file names in the report is a repository path"
expect_not "  and nothing is uploaded" ran_cli

section "An empty coverage report, and failing tools"
echo '<coverage><packages></packages></coverage>' > "$ROOT/report.xml"
run empty-report
expect "a report that names no files is an error, not a quiet success" out_has "the coverage report names no files"
expect "  with the stage named" out_has "finding file names in the coverage report failed"
expect_not "  and nothing is uploaded" ran_cli
xml_with "photocleanup/A.swift"
run converter-fails STUB_XCRP_FAIL=1
expect "a converter that fails is reported" out_has "converting the result bundle failed"
run converter-wont-run STUB_XCRP_NORUN=1
expect "a converter that will not run is reported" out_has "running xcresultparser failed"
expect_not "  and nothing is uploaded" ran_cli

section "Pull request or push"
run push CI_BRANCH=dev
expect "a push uploads as CI_COMMIT on the branch" cli_args_have "--sha $COMMIT --branch dev"
expect_not "  with no --pr" cli_args_have "--pr"
run pr-same CI_PULL_REQUEST_NUMBER=85 CI_PULL_REQUEST_SOURCE_COMMIT="$COMMIT" CI_PULL_REQUEST_SOURCE_BRANCH=feat/x CI_PULL_REQUEST_TARGET_BRANCH=dev CI_PULL_REQUEST_TARGET_COMMIT="$OTHER_COMMIT" CI_BRANCH=ignored
expect "a pull request build uploads with the source branch and commit and --pr" cli_args_have "--sha $COMMIT --branch feat/x --pr 85"
expect_not "  and says nothing about the commits differing" out_has "CI_COMMIT and the source commit differ"
run pr-differ CI_COMMIT="$OTHER_COMMIT" CI_PULL_REQUEST_NUMBER=85 CI_PULL_REQUEST_SOURCE_COMMIT="$COMMIT" CI_PULL_REQUEST_SOURCE_BRANCH=feat/x CI_PULL_REQUEST_TARGET_BRANCH=dev CI_PULL_REQUEST_TARGET_COMMIT="$OTHER_COMMIT"
expect "when CI_COMMIT and the source commit differ, the source commit is used" cli_args_have "--sha $COMMIT --branch feat/x --pr 85"
expect "  and the log says so" out_has "CI_COMMIT and the source commit differ"

section "A failed upload"
run upload-fails STUB_CLI_EXIT=3
expect "the script still exits 0" status_is 0
expect "  and names the stage" out_has "uploading to Codecov failed"
expect "  and cleans up" tmp_is_empty

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
