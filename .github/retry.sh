#!/usr/bin/env bash
# retry.sh <tries> <command> [args...]: runs the command again when it fails, with a longer wait each time.
# For steps that fetch or send something: one bad answer from a server should not cost a release.
# The last failure is passed on as it is, so a real error still stops the release. Its own lines go to stderr, so
# the output of the command can be kept in a file.
set -u
tries=$1
shift
for ((try = 1; ; try++)); do
  "$@" && exit 0
  code=$?
  if ((try >= tries)); then
    echo "::error::Failed $try times (exit $code): $*" >&2
    exit "$code"
  fi
  wait=$((try * ${RETRY_WAIT:-10}))
  echo "::warning::Try $try of $tries failed (exit $code), again in ${wait}s: $*" >&2
  sleep "$wait"
done
