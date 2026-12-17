#!/bin/bash
# Shared helpers for the disk-analysis scripts.
# Everything here only READS the disk. Works with macOS's built-in bash 3.2.
# Sizes are shown in decimal GB/MB, the same units Finder and System Settings use.

# Hide email addresses (cloud-drive folders, accounts and file names can contain one).
mask_email() { LC_ALL=C sed -E 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/(email hidden)/g'; }

# Run the calling script once more with ALL its output going through mask_email, so no
# script can forget to do it.
if [ -z "${DISK_ANALYSIS_MASKED:-}" ]; then
  export DISK_ANALYSIS_MASKED=1
  /bin/bash "$0" "$@" 2>&1 | mask_email
  exit "${PIPESTATUS[0]}"
fi
unset DISK_ANALYSIS_MASKED

ERRF=$(mktemp -t diskanalysis) && [ -f "$ERRF" ] || { echo "Could not create a temporary file."; exit 1; }
trap 'rm -f "$ERRF"' EXIT

# Size of a path in 1 KB blocks (stderr kept so we can tell if macOS hid part of it).
kb() { du -skx "$1" 2>"$ERRF" | awk '{print $1}'; }

# True if the last kb() call was blocked by macOS privacy protection for some files.
partial() { grep -q -E "not permitted|Permission denied" "$ERRF" 2>/dev/null; }

# KB -> human text in decimal units (like Finder).
human() {
  awk -v k="${1:-0}" 'BEGIN{ b=k*1024;
    if (b>=1e9) printf "%.1f GB", b/1e9;
    else if (b>=1e6) printf "%.0f MB", b/1e6;
    else printf "%.0f KB", b/1e3 }'
}

tilde() { echo "${1/#$HOME/~}"; }
readable() { ls "$1" >/dev/null 2>&1; }
section() { printf "\n=== %s ===\n" "$1"; }
note() { printf "  note: %s\n" "$1"; }
any_exists() { local f; for f in "$@"; do [ -e "$f" ] && return 0; done; return 1; }

# row <path> [label] : one line "  SIZE  label". Silent if the path doesn't exist.
row() {
  local p="$1" label="${2:-}" k flag=""
  [ -e "$p" ] || return 0
  [ -z "$label" ] && label=$(tilde "$p")
  if [ -d "$p" ] && ! readable "$p"; then
    printf "%10s  %s\n" "hidden" "$label (needs Full Disk Access to measure)"; return 0
  fi
  k=$(kb "$p"); partial && flag=" (partly hidden by macOS privacy)"
  printf "%10s  %s%s\n" "$(human "${k:-0}")" "$label" "$flag"
}

# top_children <dir> [N] [hidden] : biggest items inside dir.
# Sets TOP_TOTAL_KB (sum of ALL children) and TOP_LIST ("kb<TAB>name" lines).
top_children() {
  local d="$1" n="${2:-10}" hid="${3:-}"
  TOP_TOTAL_KB=0; TOP_LIST=""
  [ -d "$d" ] || return 0
  if ! readable "$d"; then printf "%10s  %s\n" "hidden" "$(tilde "$d") (needs Full Disk Access)"; return 0; fi
  TOP_LIST=$(cd "$d" 2>/dev/null && for f in * ${hid:+.[!.]*}; do
      [ -e "$f" ] || continue; [ -L "$f" ] && continue
      k=$(kb "$f"); flag=""; partial && flag=" (partly hidden)"
      printf "%s\t%s%s\n" "${k:-0}" "$f" "$flag"
    done | sort -t$'\t' -k1,1nr)
  printf "%s\n" "$TOP_LIST" | head -n "$n" | while IFS=$'\t' read -r k f; do
    [ -n "$f" ] && printf "%10s  %s\n" "$(human "$k")" "$f"
  done
  TOP_TOTAL_KB=$(printf "%s\n" "$TOP_LIST" | awk -F'\t' '{s+=$1} END{print s+0}')
}

# run_with_timeout <seconds> <command...>
run_with_timeout() {
  local t="$1"; shift
  "$@" & local pid=$!
  ( sleep "$t"; kill "$pid" 2>/dev/null ) & local w=$!
  wait "$pid" 2>/dev/null; local rc=$?
  kill "$w" 2>/dev/null; wait "$w" 2>/dev/null
  return $rc
}

# Is git usable WITHOUT triggering macOS's "install developer tools" popup?
have_git() {
  [ -x /opt/homebrew/bin/git ] || [ -x /usr/local/bin/git ] || xcode-select -p >/dev/null 2>&1
}

# Days since a YYYY-MM-DD date (empty if unparsable).
days_since() {
  local s; s=$(date -j -f "%Y-%m-%d" "$1" +%s 2>/dev/null) || return 0
  echo $(( ( $(date +%s) - s ) / 86400 ))
}

# Time Machine state in one line. Only a clear answer counts as a backup: an error, a timeout
# or an unknown date must never read as "you're covered". (tmutil exits 0 even when it fails.)
time_machine_status() {
  local out last day age
  out=$(run_with_timeout 20 tmutil destinationinfo 2>&1)
  if echo "$out" | grep -qi "No destinations"; then
    echo "TIME_MACHINE: NOT SET UP - this Mac has no Time Machine backup, so deletions cannot be undone"; return
  fi
  if ! echo "$out" | grep -qE '^ID +: *[^ ]'; then
    echo "TIME_MACHINE: UNKNOWN - could not check; treat this Mac as having no backup"; return
  fi
  last=$(run_with_timeout 20 tmutil latestbackup 2>/dev/null | grep '^/' | tail -1)
  day=$(echo "$last" | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | tail -1); age=$(days_since "$day")
  if [ -z "$day" ] || [ -z "$age" ]; then
    echo "TIME_MACHINE: LAST BACKUP UNKNOWN - it is set up, but ask the person when it last ran; until then treat as no backup"
  elif [ "$age" -gt 7 ]; then
    echo "TIME_MACHINE: OLD BACKUP - last one was $day ($age days ago); anything newer cannot be restored"
  else
    echo "TIME_MACHINE: OK - last backup $day"
  fi
}

# The Android system image an emulator folder (.avd) uses. Config lines may have spaces around '='.
avd_image() { sed -n -E 's|^image\.sysdir\.1 *= *system-images/(.*[^/])/?$|\1|p' "$1/config.ini" 2>/dev/null | head -1; }

# Data-folder names ("AndroidStudio2025.1") of the IDE versions installed on this Mac.
installed_ides() {
  local a f
  { for a in /Applications/*.app /Applications/*/*.app "$HOME"/Applications/*.app; do echo "$a/Contents/Resources/product-info.json"; done
    find "$HOME/Library/Application Support/JetBrains/Toolbox/apps" -maxdepth 6 -name product-info.json 2>/dev/null; } |
  while IFS= read -r f; do [ -f "$f" ] && sed -n 's/.*"dataDirectoryName" *: *"\([^"]*\)".*/\1/p' "$f"; done | sort -u
}
is_ide_dir_name() {
  case "$1" in AndroidStudio*|IntelliJIdea*|IdeaIC*|PyCharm*|WebStorm*|GoLand*|CLion*|Rider*|PhpStorm*|DataGrip*|RubyMine*|Fleet*) return 0 ;; esac
  return 1
}

# Do this folder's name AND its neighbours say it's build output? ("build" alone proves nothing.)
looks_like_build_dir() {
  local d="$1" par="${1%/*}"
  case "${1##*/}" in
    node_modules) [ -f "$par/package.json" ] ;;
    .gradle)      any_exists "$par"/settings.gradle* "$par"/build.gradle* "$par/gradlew" ;;
    build)        any_exists "$par"/build.gradle* "$par"/settings.gradle* "$par/CMakeLists.txt" "$par/package.json" \
                             "$par/pyproject.toml" "$par/setup.py" "$par/pubspec.yaml" ;;
    target)       any_exists "$par/pom.xml" "$par/Cargo.toml" "$par/build.sbt" ;;
    dist|.next)   [ -f "$par/package.json" ] ;;
    venv|.venv)   [ -f "$d/pyvenv.cfg" ] ;;
    Pods)         [ -f "$par/Podfile" ] ;;
    .kotlin|.cxx|.dart_tool|DerivedData) return 0 ;;
    *) return 1 ;;
  esac
}
