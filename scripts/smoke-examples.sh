#!/usr/bin/env bash
# Run from the repository root after building the local packages.
set -euo pipefail
shopt -s failglob

examples=(examples/*.ts)
failed=0
for example in "${examples[@]}"; do
  printf 'Running %s\n' "$example"
  if ! node --import tsx "$example"; then
    printf 'Failed: %s\n' "$example" >&2
    failed=1
  fi
done

if (( failed )); then exit 1; fi
printf 'All %d examples passed\n' "${#examples[@]}"
