#!/usr/bin/env bash
# Runs every gate's negative test plus the wiring test. GATE-4 checks that this
# directory holds one test per gate AND the wiring test, so a new gate without a
# test — or a gate whose only proof is that gates.sh can be called by hand —
# fails the sweep.
cd "$(dirname "$0")"
# audit cycle 3, C6 (v0.7.8): the suite runs under a LINKED temp directory by
# default - TMPDIR is a symlink whose target path contains the link's own
# spelling, the way macOS's /var -> /private/var does. A path defect of that
# kind stayed green on Linux and red on macOS for a whole round. WOW_TEST_TMPDIR=plain
# runs with TMPDIR as it is. A temp directory that cannot be made stops the run.
if [ "${WOW_TEST_TMPDIR:-linked}" = "linked" ]; then
  _base="$(mktemp -d 2>/dev/null)" || _base=""
  if [ -z "$_base" ] || [ ! -d "$_base" ]; then
    echo "GATE TESTS FAILED - cannot create a temp directory (TMPDIR=${TMPDIR:-unset}); nothing was tested"
    exit 2
  fi
  mkdir -p "$_base/private$_base" && ln -s "$_base/private$_base" "$_base/t" \
    || { echo "GATE TESTS FAILED - cannot link a temp directory under $_base; nothing was tested"; exit 2; }
  TMPDIR="$_base/t"; export TMPDIR
  trap 'rm -rf "$_base"' EXIT
fi
echo "temp directory for this run: ${TMPDIR:-unset}$([ -L "${TMPDIR:-/}" ] && echo ' (a link)')"
# test-gate-4.sh asks only for the line above. Left set by accident, this must
# not read as a pass: it says so and exits non-zero (ADV-R23-05).
if [ -n "${WOW_TEST_TMPDIR_ONLY:-}" ]; then
  echo "NOTHING WAS TESTED - WOW_TEST_TMPDIR_ONLY is set (unset it to run the suite)"
  exit 3
fi
rc=0
for t in test-gate-*.sh test-install.sh; do
  [ -f "$t" ] || continue
  bash "$t" || rc=1
done
echo
[ "$rc" -eq 0 ] && echo "ALL GATE TESTS PASSED" || echo "GATE TESTS FAILED"
exit $rc
