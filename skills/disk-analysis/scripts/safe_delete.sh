#!/bin/bash
# The only script here that removes anything. It handles ONE path at a time, and only if that
# path is a known kind of disposable item that nothing is using. The lists below say what is
# allowed and everything else is refused, so a typo can't reach personal files.
#
#   bash safe_delete.sh --check  <path> [more paths]   look only; prints a code for each allowed path
#   bash safe_delete.sh --delete <code> <path>         delete for good (things that can be rebuilt)
#   bash safe_delete.sh --trash  <code> <path>         move to the Trash (things that can't)
#
# The code ties a removal to a check of that exact folder on the same day, so nothing can be
# removed without being looked at first. Every removal is noted in ~/.disk-analysis/removed.log.
source "$(dirname "$0")/lib.sh"
trap 'rm -f "$ERRF" "$ERRF".apps "$ERRF".running' EXIT
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"

yes_delete() { echo "delete|$1"; }     # can be rebuilt or downloaded again
yes_trash()  { echo "trash|$1"; }      # can't, so it must stay recoverable
no()         { echo "$1"; return 1; }

# ---- which apps exist, and does a folder belong to one of them? ----
app_record() { # one line per app: its name, then its name and bundle id squeezed together
  local a id
  while IFS= read -r a; do
    [ -d "$a" ] || continue
    # PlistBuddy prints its errors as normal output, so only a success counts.
    id=""; [ -f "$a/Contents/Info.plist" ] && { id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$a/Contents/Info.plist" 2>/dev/null) || id=""; }
    printf '%s\t%s\n' "$(basename "$a" .app)" "$(printf '%s %s' "$(basename "$a" .app)" "$id" | tr 'A-Z' 'a-z' | LC_ALL=C tr -cd 'a-z0-9 ' | tr -d ' ')"
  done
}
# Both lists are made once per run and kept in a temporary file.
installed_apps() { [ -f "$ERRF.apps" ] || list_installed > "$ERRF.apps"; cat "$ERRF.apps"; }
running_apps()   { [ -f "$ERRF.running" ] || list_running > "$ERRF.running"; cat "$ERRF.running"; }
list_installed() {
  { for a in /Applications/*.app /Applications/*/*.app "$HOME"/Applications/*.app /System/Applications/*.app; do echo "$a"; done
    mdfind "kMDItemContentType == 'com.apple.application-bundle'" 2>/dev/null | grep -v '^/System/Library/'; } | sort -u | app_record
}
list_running() { ps -axo comm= | sed -n -E 's#^(/.*\.app)/Contents/.*#\1#p' | sort -u | app_record; }

# The telling words in a folder name: "com.brave.Browser" -> "brave browser".
name_words() {
  printf '%s\n' "$1" | sed -E 's/([a-z])([A-Z])/\1 \2/g; s/[^A-Za-z0-9]+/ /g' | tr 'A-Z' 'a-z' | tr ' ' '\n' |
    grep -E '^.{4,}$' | grep -vxE 'software|desktop|installer|helper|updater|application|support'
}
# First app in the list (stdin) whose name or id contains one of the folder's words.
matching_app() {
  local words; words=$(name_words "$1" | tr '\n' ' ')
  W="$words" awk -F'\t' 'BEGIN {n=split(ENVIRON["W"], w, " ")} !hit {for (i=1;i<=n;i++) if (index($2, w[i])) {print $1; hit=1; break}}'
}
# Signs that a data folder was made by an app somebody installed, not by macOS.
made_by_an_app() {
  local w
  case "$(basename "$1")" in com.apple.*) return 1 ;; .*) return 0 ;; com.*.*|org.*.*|io.*.*|net.*.*|dev.*.*|ai.*.*) return 0 ;; esac
  any_exists "$1/Local State" "$1/GPUCache" "$1/Code Cache" "$1/Local Storage" "$1/Default/Cookies" && return 0
  for w in $(name_words "$(basename "$1")"); do
    ls "$HOME/Library/Preferences" 2>/dev/null | grep -i -F "$w" | grep -qv '^com\.apple\.' && return 0
  done
  return 1
}
# Data of an app that's gone: no such app anywhere, not touched for a month, and clearly an app's.
removed_app_data() {
  local apps app
  [ -n "$(name_words "$(basename "$1")")" ] || { no "can't tell which app it belongs to"; return 1; }
  apps=$(installed_apps); [ -n "$apps" ] || { no "could not list the installed apps"; return 1; }
  app=$(printf '%s\n' "$apps" | matching_app "$(basename "$1")")
  [ -z "$app" ] || { no "may belong to $app, which is on this Mac"; return 1; }
  made_by_an_app "$1" || { no "can't tell that it belongs to an app that was removed"; return 1; }
  [ -z "$(find "$1" -type f -mtime -30 -print 2>/dev/null | head -1)" ] || { no "something changed it in the last 30 days"; return 1; }
  yes_trash "data of an app that is no longer installed"
}

in_repo() { local d="${1%/*}"; while [ -n "$d" ]; do [ -e "$d/.git" ] && return 0; d=${d%/*}; done; return 1; }

# Everything this user's programs have open right now, as "program<TAB>path" lines. macOS's own
# helpers that only read icons or index files are left out: nobody can quit those.
open_files() {
  LC_ALL=en_US.UTF-8 /usr/sbin/lsof -w -n -P -u "$(id -u)" -Fcn 2>/dev/null |
    awk '/^c/ {c=substr($0,2)} /^n\// && c !~ /^(mds|mdworker|NotificationCenter|usernoted|Finder|Dock|iconservices|QuickLook|Spotlight)/ {print c "\t" substr($0,2)}'
}

real_path() { echo "$(cd "$(dirname "$1")" 2>/dev/null && pwd -P)/$(basename "$1")"; }
code_for()  { printf '%s|%s|%s' "$1" "$(stat -f %i "$1")" "$(date +%F)" | md5 | cut -c1-6; }

# why_allowed <path> : prints "delete|reason" or "trash|reason" and returns 0; if not allowed,
# prints why not and returns 1. Allowed = a known kind of item AND nothing is using it.
why_allowed() {
  local out user
  out=$(kind_allowed "$1") || { echo "$out"; return 1; }
  [ -n "$OPEN" ] || { no "could not check whether a program is using it"; return 1; }
  user=$(printf '%s\n' "$OPEN" | P="$(real_path "$1")" awk -F'\t' 'BEGIN {p=ENVIRON["P"]} !hit && ($2==p || index($2, p "/")==1) {print $1; hit=1}')
  [ -z "$user" ] || { no "IN USE by $user; close it, then check again"; return 1; }
  echo "$out"
}

kind_allowed() {
  local p="$1" H par name rel ide f app sdk avd
  case "${HOME:-}" in /*) H=$(cd "$HOME" 2>/dev/null && pwd -P) ;; *) H="" ;; esac   # cd "" would mean "here"
  { [ -n "$H" ] && [ "$H" != / ]; } || { no "home folder is not known"; return 1; }
  [ "$(id -u)" != 0 ] || { no "never run this as root"; return 1; }
  case "$p" in /*) ;; *) no "not an absolute path"; return 1 ;; esac
  case "$p" in *[[:cntrl:]]*) no "unusual characters in the path"; return 1 ;; esac
  case "$p/" in */../*|*/./*|*//*) no "path must be exact: no '..', '.', double or trailing slash"; return 1 ;; esac
  [ -L "$p" ] && { no "it is a link to another place"; return 1; }
  [ -e "$p" ] || { no "does not exist"; return 1; }
  par=$(cd "$(dirname "$p")" 2>/dev/null && pwd -P) || { no "cannot open its folder"; return 1; }
  name=$(basename "$p"); p="$par/$name"                 # real location, with links resolved
  case "$p" in "$H"/*) rel=${p#"$H"/} ;; *) no "outside your home folder"; return 1 ;; esac

  # An installed IDE version's folders are in use, wherever they are.
  ide=$(echo "$rel" | sed -n -E 's#^Library/(Caches|Application Support|Logs)/(Google|JetBrains)/([^/]+).*#\3#p')
  is_ide_dir_name "$ide" || ide=""
  if [ -n "$ide" ] && installed_ides | grep -qxF "$ide"; then no "belongs to $ide, which is installed"; return 1; fi

  # Single files
  if [ -f "$p" ]; then
    case "$name" in *.hprof|java_error_in_*.log|core.[0-9]*)
      case "$rel" in Library/*) ;; *) yes_delete "memory dump or crash file"; return 0 ;; esac ;; esac
    case "$rel" in Downloads/*|Desktop/*)
      case "$(echo "$name" | tr 'A-Z' 'a-z')" in *.dmg|*.pkg|*.xip|*.iso|*.zip|*.tar.gz) yes_trash "installer or archive"; return 0 ;; esac ;; esac
  fi

  # Android: an image no emulator uses can be downloaded again; an emulator can't.
  sdk=$(real_path "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"); avd=$(real_path "${ANDROID_AVD_HOME:-$HOME/.android/avd}")
  case "$p" in
    "$sdk"/system-images/*/*/*) ;;
    "$sdk"/system-images/*/*)
      for f in "$avd"/*.avd "$avd"/gradle-managed/*.avd; do
        [ -e "$f/config.ini" ] || continue              # a broken emulator can't start, so it uses nothing
        [ -r "$f/config.ini" ] || { no "could not read which image $(basename "$f" .avd) uses"; return 1; }
        case "$(avd_image "$f")/" in "${p#"$sdk"/system-images/}"/*) no "the emulator $(basename "$f" .avd) uses it"; return 1 ;; esac
      done
      yes_delete "Android image no emulator uses"; return 0 ;;
    "$avd"/*/*) ;;
    "$avd"/*.avd) yes_trash "Android emulator and everything on it"; return 0 ;;
  esac

  case "$rel" in
    Library/Caches/Google|Library/Caches/JetBrains) no "holds several apps' data; pick one folder inside it"; return 1 ;;
    Library/Caches/com.apple.*) no "belongs to macOS"; return 1 ;;
    Library/Caches/?*)
      if [ -n "$ide" ]; then
        [ -d "$p/LocalHistory" ] && { yes_trash "old IDE version's cache, with a history of past edits"; return 0; }
      else
        f=${rel#Library/Caches/}; case "$f" in Google/*|JetBrains/*) f=${f#*/} ;; esac
        app=$(running_apps | matching_app "${f%%/*}")
        [ -z "$app" ] || { no "$app is open; quit it, then check again"; return 1; }
      fi
      yes_delete "app cache"; return 0 ;;
    .npm/_cacache|.npm/_npx|.bun/install/cache|Library/pnpm/store|.cache/?*) yes_delete "package or tool cache"; return 0 ;;
    .gradle/caches/?*|.gradle/wrapper/dists/?*) yes_delete "Gradle cache or download"; return 0 ;;
    .konan/?*) yes_delete "Kotlin/Native download"; return 0 ;;
    Library/Developer/Xcode/DerivedData|Library/Developer/Xcode/DerivedData/?*|\
    Library/Developer/Xcode/iOS\ DeviceSupport|Library/Developer/Xcode/iOS\ DeviceSupport/?*|\
    Library/Developer/CoreSimulator/Caches|Library/Developer/CoreSimulator/Caches/?*) yes_delete "Xcode output"; return 0 ;;
    Library/Application\ Support/Google|Library/Application\ Support/JetBrains) no "holds several apps' data"; return 1 ;;
    Library/Application\ Support/*/*/*|Library/Logs/*/*/*) ;;
    Library/Application\ Support/Google/*|Library/Application\ Support/JetBrains/*|Library/Logs/Google/*|Library/Logs/JetBrains/*)
      [ -n "$ide" ] && { yes_trash "settings or logs of an IDE version that is not installed"; return 0; } ;;
    Library/Application\ Support/*/*) ;;
    Library/Application\ Support/?*) [ -d "$p" ] && { removed_app_data "$p"; return $?; } ;;
    .cursor|.windsurf|.antigravity|.kiro|.trae|.vscode) [ -d "$p" ] && { removed_app_data "$p"; return $?; } ;;
    Downloads/?*|Desktop/?*|Documents/?*)
      if [ -f "$p/release" ] && [ -x "$p/bin/java" ] || [ -x "$p/Contents/Home/bin/java" ]; then yes_trash "unpacked JDK copy"; return 0; fi ;;
  esac

  # Build output inside projects
  case "$rel" in
    Library/*) ;;
    */*)
      if [ -d "$p" ] && looks_like_build_dir "$p"; then
        if in_repo "$p"; then
          f=$(have_git && git -C "$par" -c core.fsmonitor=false ls-files -- "$name" 2>/dev/null) || { no "git could not check it"; return 1; }
          [ -n "$f" ] && { no "git tracks files inside it, so it is part of the project"; return 1; }
        fi
        case "$name" in build|target|dist)
          f=$(find "$p" \( -name '*.jks' -o -name '*.keystore' -o -name '*.p12' \) -print 2>/dev/null | head -1)
          [ -n "$f" ] && { no "contains a signing key: ${f#"$p"/}"; return 1; }
          [ -n "$(find "$p" -maxdepth 2 -name .git -print 2>/dev/null | head -1)" ] && { no "contains a git repo"; return 1; } ;;
        esac
        yes_delete "build output"; return 0
      fi ;;
  esac
  no "not a kind of item this script may remove"
}

note_removal() { mkdir -p "$HOME/.disk-analysis" && printf '%s\t%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" "$2" "$3" >> "$HOME/.disk-analysis/removed.log"; }

move_to_trash() { # <real path> ; prints the new place
  local bin="$HOME/.Trash" dest
  [ -d "$bin" ] || mkdir -m 700 "$bin" || return 1
  [ "$(stat -f %d "$1")" = "$(stat -f %d "$bin")" ] || return 1       # another disk would mean copying
  dest="$bin/$(basename "$1") $(date '+%Y-%m-%d %H.%M.%S')"
  [ ! -e "$dest" ] && /bin/mv -n "$1" "$dest" && [ ! -e "$1" ] || return 1
  echo "$dest"
}

mode="${1:-}"; [ $# -gt 0 ] && shift
OPEN=$(open_files)
case "$mode" in
  --check)
    [ $# -gt 0 ] || { echo "Nothing to check."; exit 2; }
    rc=0
    for p in "$@"; do
      if why=$(why_allowed "$p"); then act=${why%%|*}
        printf "ALLOWED  %-6s %10s  %s  [%s]\n" "$act" "$(human "$(kb "$p")")" "$p" "${why#*|}"
        printf "         command: bash %q --%s %s %q\n" "$SELF" "$act" "$(code_for "$(real_path "$p")")" "$p"
      else printf "REFUSED  %-6s %10s  %s  [%s]\n" "-" "-" "$p" "$why"; rc=1; fi
    done
    exit $rc ;;
  --delete|--trash)
    [ $# -eq 2 ] || { echo "REFUSED  needs the code from --check and exactly one path"; exit 2; }
    code="$1"; p="$2"
    why=$(why_allowed "$p") || { echo "REFUSED  $p  [$why]"; exit 1; }
    [ "$mode" = --delete ] && [ "${why%%|*}" = trash ] && { echo "REFUSED  $p  [this can't be rebuilt, so it may only go to the Trash: use --trash]"; exit 1; }
    real=$(real_path "$p")
    [ "$code" = "$(code_for "$real")" ] || { echo "REFUSED  $p  [wrong or old code; run --check on this path first]"; exit 1; }
    size=$(human "$(kb "$real")")
    if [ "$mode" = --delete ]; then
      /bin/rm -rf -- "$real"
      [ -e "$real" ] && { note_removal "failed" "$size" "$real"; echo "FAILED   $p  (some of it may already be gone)"; exit 1; }
      note_removal "deleted" "$size" "$real"; echo "DELETED  $size  $p"
    else
      dest=$(move_to_trash "$real") || { echo "FAILED   $p  (could not move it to the Trash; nothing was deleted)"; exit 1; }
      note_removal "trashed" "$size" "$real -> $dest"; echo "TRASHED  $size  $p  (to put it back, move '$(basename "$dest")' out of the Trash; space returns when the Trash is emptied)"
      case "$real" in *.avd) ini="${real%.avd}.ini"; [ -f "$ini" ] && move_to_trash "$ini" >/dev/null && note_removal "trashed" "-" "$ini" ;; esac
    fi ;;
  *) echo "Usage: safe_delete.sh --check <path>... | --delete <code> <path> | --trash <code> <path>"; exit 2 ;;
esac
