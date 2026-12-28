#!/usr/bin/env bash
# Independent checks. Wait for every suite so a failure never hides another.
set -eu
cd "$(dirname "$0")/.."
python3 tests/verify_project.py &
project=$!
python3 -B tests/test_compare_reference.py &
reference=$!
python3 -B research/dfa/tests/test_dfa.py &
dfa=$!

status=0
for pid in "$project" "$reference" "$dfa"; do
    wait "$pid" || status=1
done
exit "$status"
