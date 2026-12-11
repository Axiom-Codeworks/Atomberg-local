#!/usr/bin/env bash
# ci/affected.sh - run the tests selected by ci/tests.map for a range.
# Usage: ci/affected.sh <range> | --all | --list [<range>] | --lint
# Map: one <regex><TAB><command> per line; command "skip" runs nothing.
# Runs every command on doubt: unreadable range, a file with no match,
# or a ci/ or .github/ change. Fails when tests must run but the map
# holds no command. Prints each command with the reason it ran.

set -o pipefail

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" && pwd)
MAP="$SCRIPT_DIR/tests.map"
if [ ! -f "$MAP" ]; then
  MAP="ci/tests.map"
fi

mode="run"
range=""
case "${1:-}" in
  --lint) mode="lint" ;;
  --all) mode="all" ;;
  --list) mode="list"; range="${2:-}" ;;
  *) range="${1:-}" ;;
esac

regexes=()
cmds=()
if [ -f "$MAP" ]; then
  while IFS=$'\t' read -r regex cmd || [ -n "${regex:-}" ]; do
    regex=${regex%$'\r'}
    cmd=${cmd%$'\r'}
    case "${regex:-}" in
      ''|'#'*) continue ;;
    esac
    if [ -z "${cmd:-}" ]; then
      continue
    fi
    regexes+=("$regex")
    cmds+=("$cmd")
  done < "$MAP"
fi

matches_any() {
  local file="$1" i
  for i in "${!regexes[@]}"; do
    if [[ "$file" =~ ${regexes[$i]} ]]; then
      return 0
    fi
  done
  return 1
}

if [ "$mode" = "lint" ]; then
  if ! tracked=$(git ls-files 2>/dev/null); then
    echo "error: cannot list tracked files (not a git repo?)" >&2
    exit 1
  fi
  status=0
  while IFS= read -r f; do
    if [ -z "$f" ]; then
      continue
    fi
    if ! matches_any "$f"; then
      echo "NO MATCH: $f (no line in ci/tests.map)" >&2
      status=1
    fi
  done <<< "$tracked"
  if [ "$status" -eq 0 ]; then
    echo "lint ok: every tracked file matches a line in ci/tests.map"
  fi
  exit "$status"
fi

run_cmds=()
run_reasons=()
skip_notes=()
must_run=0
trigger=""

add_cmd() {
  local cmd="$1" reason="$2" existing
  if [ -z "$cmd" ] || [ "$cmd" = "skip" ]; then
    return 0
  fi
  for existing in "${run_cmds[@]}"; do
    if [ "$existing" = "$cmd" ]; then
      return 0
    fi
  done
  run_cmds+=("$cmd")
  run_reasons+=("$reason")
}

add_all() {
  local reason="$1" i
  for i in "${!cmds[@]}"; do
    add_cmd "${cmds[$i]}" "$reason"
  done
}

if [ "$mode" = "all" ]; then
  must_run=1
  add_all "--all requested; running all"
elif [ -z "$range" ]; then
  must_run=1
  add_all "no range given; running all"
else
  if ! changed=$(git diff --name-only "$range" 2>/dev/null); then
    must_run=1
    add_all "range unreadable: $range; running all"
  elif [ -z "$changed" ]; then
    echo "no changed files in $range; nothing to run"
    exit 0
  else
    while IFS= read -r f; do
      if [ -z "$f" ]; then
        continue
      fi
      case "$f" in
        ci/*|.github/*)
          must_run=1
          if [ -z "$trigger" ]; then
            trigger="ci/ or .github/ changed: $f"
          fi
          ;;
      esac
      matched=0
      for i in "${!regexes[@]}"; do
        if [[ "$f" =~ ${regexes[$i]} ]]; then
          matched=1
          if [ "${cmds[$i]}" = "skip" ]; then
            skip_notes+=("SKIP: $f (matched ${regexes[$i]} -> skip)")
          else
            must_run=1
            add_cmd "${cmds[$i]}" "matched $f"
          fi
        fi
      done
      if [ "$matched" -eq 0 ]; then
        must_run=1
        if [ -z "$trigger" ]; then
          trigger="no match for $f"
        fi
      fi
    done <<< "$changed"
    if [ -n "$trigger" ]; then
      run_cmds=()
      run_reasons=()
      skip_notes=()
      add_all "run-all: $trigger"
    fi
  fi
fi

if [ "$must_run" -eq 1 ] && [ "${#run_cmds[@]}" -eq 0 ]; then
  echo "error: tests must run but ci/tests.map holds no command" >&2
  exit 1
fi

if [ "$mode" = "list" ]; then
  for note in "${skip_notes[@]}"; do
    echo "$note"
  done
  for i in "${!run_cmds[@]}"; do
    echo "RUN: ${run_cmds[$i]}  # ${run_reasons[$i]}"
  done
  if [ "${#run_cmds[@]}" -eq 0 ]; then
    echo "nothing to run"
  fi
  exit 0
fi

for note in "${skip_notes[@]}"; do
  echo "$note"
done

if [ "${#run_cmds[@]}" -eq 0 ]; then
  echo "nothing to run"
  exit 0
fi

status=0
for i in "${!run_cmds[@]}"; do
  echo "RUN: ${run_cmds[$i]}  # because: ${run_reasons[$i]}"
  if bash -c "${run_cmds[$i]}"; then
    echo "OK: ${run_cmds[$i]}"
  else
    rc=$?
    echo "FAIL: ${run_cmds[$i]} (exit $rc)" >&2
    status=1
  fi
done
exit "$status"
