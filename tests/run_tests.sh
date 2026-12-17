#!/bin/bash
# Safety tests for the disk-analysis scripts. Everything happens in a temporary folder with a
# fake home, so your own files and repos are never touched.
# The default run only ASKS safe_delete.sh what it would allow (--check). With --with-delete it
# also really deletes and trashes folders it made itself, inside that temporary folder.
# Usage: bash tests/run_tests.sh [--with-delete]
SK="$(cd "$(dirname "$0")/../skills/disk-analysis/scripts" && pwd)"
T=$(mktemp -d -t disktests) && [ -n "$T" ] && [ -d "$T" ] || { echo "no temporary folder"; exit 1; }
T=$(cd "$T" && pwd -P) || exit 1
case "$T" in */disktests.*) ;; *) echo "unexpected temporary folder: $T"; exit 1 ;; esac
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid \
       GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
unset ANDROID_HOME ANDROID_SDK_ROOT ANDROID_AVD_HOME
mkdir -p "$HOME/work" "$T/remotes" "$T/bin"
git config --global init.defaultBranch main; git config --global protocol.file.allow always
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok    $1"; }
bad() { fail=$((fail+1)); echo "FAIL  $1"; [ -n "${2:-}" ] && echo "$2" | sed 's/^/        /'; }
has()   { case "$2" in *"$3"*) ok "$1" ;; *) bad "$1" "wanted '$3' in: $2" ;; esac; }
hasnt() { case "$2" in *"$3"*) bad "$1" "did not want '$3' in: $2" ;; *) ok "$1" ;; esac; }

# ---------- repo_scan.sh ----------
W="$HOME/work"
mk() { # a repo with one pushed commit; leaves us inside it
  git init -q --bare "$T/remotes/$1.git"; git init -q "$W/$1"; cd "$W/$1" || exit 1
  printf '.env\n*.jks\nbuild/\n.DS_Store\nscratch/\n' > .gitignore; echo a > a; : > build.gradle
  git add .; git commit -qm first; git remote add origin "$T/remotes/$1.git"; git push -q -u origin main
}
save() { echo "$1" > "$1"; git add "$1"; git commit -qm "$1"; }

mk clean; mkdir build; echo x > build/out; : > .DS_Store
mk wt; git worktree add -q -b f1 "$W/wt-secrets"; git push -q origin f1; git worktree add -q -b f2 "$W/wt-clean"; git push -q origin f2
echo KEY=1 > "$W/wt-secrets/.env"; echo k > "$W/wt-secrets/release.jks"
mk ignoreddir; mkdir scratch; echo notes > scratch/notes.txt
mk fakebuild; mkdir -p docs/build; echo thesis > docs/build/thesis.txt
mk detached; git checkout -q --detach; save only-here
mk badindex; echo edit >> a; echo garbage > .git/index
mk outer; mkdir inner; echo inner/ >> .gitignore; git commit -qam ig; git push -q; mkdir inner/.git; echo work > inner/work
mk unpushed; git checkout -q -b side; save side; git checkout -q main
mk stashed; echo b >> a; git stash -q
mk edited; echo b >> a
mk hiddennew; git config status.showUntrackedFiles no; echo new > new
mk hushed; git update-index --skip-worktree a; echo b >> a
mk tagonly; git checkout -q --detach; save tagged; git tag t1; git checkout -q main
git init -q "$W/noremote"; cd "$W/noremote" && save a
mk lib; mk parent; git submodule --quiet add "$T/remotes/lib.git" sub 2>/dev/null; git commit -qm sub; git push -q
cd sub && git checkout -q -b s && save subwork && git checkout -q main
mk hook; printf '#!/bin/sh\ntouch "%s/HOOK_RAN"\n' "$T" > "$T/evil.sh"; chmod +x "$T/evil.sh"; git config core.fsmonitor "$T/evil.sh"
rm -f "$T/HOOK_RAN"   # setting it up may already have triggered it

cd "$T" || exit 1
scan=$(/bin/bash "$SK/repo_scan.sh" "$W")
st() { echo "$scan" | awk -v p="~/work/$1" '$0 ~ /\[/ && index($0, "  " p "  [") {f=1; next} f==1 && /^ +branch /{next} f {sub(/^ +/,""); print; exit}'; }
check() { local s; s=$(st "$1"); case "$s" in "$2"*) ok "scan: $3" ;; *) bad "scan: $3" "wanted $2, got: ${s:-nothing}" ;; esac; }
check clean       CLEAN       "pushed repo with only build output is CLEAN"
check wt-clean    CLEAN       "pushed worktree is CLEAN"
check wt-secrets  LOCAL-FILES "worktree with .env and a signing key is not CLEAN"
has   "scan: the secret files are named" "$(st wt-secrets)" ".env, release.jks"
check ignoreddir  LOCAL-FILES "git-ignored folder of notes is not CLEAN"
check fakebuild   LOCAL-FILES "folder merely called 'build' is not taken for build output"
check detached    UNPUSHED    "commit on no branch is found"
check badindex    UNCHECKED   "repo git can't read is not CLEAN"
has   "scan: damaged .git inside another repo is not CLEAN" "$(st outer/inner)" UNCHECKED
check unpushed    UNPUSHED    "unpushed commit on another branch is found"
check stashed     STASHES     "stash is found"
check edited      UNCOMMITTED "edit is found"
check hiddennew   UNCOMMITTED "new file is found even if git is set to hide it"
check hushed      LOCAL-FILES "skip-worktree file is found"
check tagonly     TAG-ONLY    "commit kept only by a tag is found"
check noremote    LOCAL-ONLY  "repo with no remote is found"
check parent/sub  UNPUSHED    "unpushed work in a submodule is found"
check parent      NESTED-WORK "repo holding that submodule is not CLEAN"
[ -e "$T/HOOK_RAN" ] && bad "scan: a repo's own config can't run a program" || ok "scan: a repo's own config can't run a program"

# ---------- Time Machine ----------
cat > "$T/bin/tmutil" <<'STUB'
#!/bin/bash
case "$1" in destinationinfo) printf '%s\n' "$FAKE_DEST" ;; latestbackup) printf '%s\n' "$FAKE_LAST" ;; esac
STUB
chmod +x "$T/bin/tmutil"
printf 'source "%s/lib.sh"\ntime_machine_status\n' "$SK" > "$T/tm.sh"
tm() { FAKE_DEST="$1" FAKE_LAST="$2" PATH="$T/bin:$PATH" /bin/bash "$T/tm.sh"; }
dest=$'Name          : Disk\nKind          : Local\nID            : ABC-123'
has "backup: none set up"            "$(tm 'tmutil: No destinations configured.' '')" "NOT SET UP"
has "backup: an error is UNKNOWN"    "$(tm 'tmutil: operation not permitted' '')" "UNKNOWN - could not check"
has "backup: no answer is UNKNOWN"   "$(tm '' '')" "UNKNOWN - could not check"
has "backup: set up, date unknown"   "$(tm "$dest" 'Failed to mount backup destination')" "LAST BACKUP UNKNOWN"
has "backup: old backup is flagged"  "$(tm "$dest" '/Volumes/B/2020-01-02-030405.backup')" "OLD BACKUP - last one was 2020-01-02"
has "backup: recent backup is OK"    "$(tm "$dest" "/Volumes/B/$(date +%Y-%m-%d)-030405.backup")" "TIME_MACHINE: OK"

# ---------- email addresses ----------
mkdir -p "$HOME/Downloads/Drive-jane.doe@example.com"; echo x > "$HOME/Downloads/Drive-jane.doe@example.com/f"
for s in drill.sh personal_files.sh; do
  arg=""; [ $s = drill.sh ] && arg="$HOME/Downloads"
  out=$(/bin/bash "$SK/$s" ${arg:+"$arg"})
  has "email: $s masks it" "$out" "(email hidden)"; hasnt "email: $s never prints it" "$out" "jane.doe"
done
missing=$(grep -L 'source "$(dirname "$0")/lib.sh"' "$SK"/*.sh | grep -v '/lib.sh$')
[ -z "$missing" ] && ok "email: every script goes through the mask" || bad "email: every script goes through the mask" "$missing"

# ---------- the scans change nothing ----------
# Any command that removes or changes files may only name the scripts' own temporary files.
risky=$(grep -nE '(^|[^[:alnum:]_.-])(rm|rmdir|mv|unlink|trash|truncate|sudo|osascript) |-delete|brew cleanup|worktree (remove|prune)|git[^|]* (clean|reset|checkout|fetch|pull|push) ' "$SK"/*.sh | grep -v '/safe_delete.sh:' |
  grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | sed -E 's/(rm -r?f|mv) "\$(\{ERRF\}|ERRF|TMPD)[^"]*"( "\$TMPD[^"]*")?//g' |
  grep -E '(^|[^[:alnum:]_.-])(rm|rmdir|mv|unlink|trash|truncate|sudo|osascript) |-delete|brew cleanup|worktree (remove|prune)|git[^|]* (clean|reset|checkout|fetch|pull|push) ')
[ -z "$risky" ] && ok "scans: only safe_delete.sh can remove anything" || bad "scans: only safe_delete.sh can remove anything" "$risky"

mkdir -p "$HOME/Library/Caches/com.app" "$HOME/Library/Application Support/Google/AndroidStudio2001.1" "$HOME/.gradle/caches/7.0" "$HOME/Desktop" "$HOME/.Trash"
echo x > "$HOME/Library/Caches/com.app/f"; echo x > "$HOME/Desktop/cv.pdf"; echo x > "$HOME/.Trash/old"; echo x > "$HOME/.gradle/caches/7.0/f"
state() { find "$HOME" -exec stat -f "%N %p %z %Fm" {} + | LC_ALL=C sort; find "$HOME" -type f -exec md5 -r {} + | LC_ALL=C sort; }
state > "$T/before"
for s in personal_files apps developer; do /bin/bash "$SK/$s.sh" > "$T/$s.out" 2>&1 & done
/bin/bash "$SK/repo_scan.sh" > "$T/repo_scan.out" 2>&1 & /bin/bash "$SK/drill.sh" "$HOME" > "$T/drill.out" 2>&1 &
wait; state > "$T/after"
cmp -s "$T/before" "$T/after" && ok "scans: every file is left exactly as it was" || bad "scans: every file is left exactly as it was" "$(diff "$T/before" "$T/after" | head -5)"
for s in personal_files apps developer repo_scan drill; do
  [ -s "$T/$s.out" ] && ! grep -qE 'line [0-9]+: |syntax error|command not found' "$T/$s.out" && ok "runs cleanly: $s.sh" || bad "runs cleanly: $s.sh" "$(grep -E 'line [0-9]+: |error|not found' "$T/$s.out" | head -3)"
done
for f in $(grep -ohE '(references/[a-z_]+\.md|[a-z_]+\.sh)' "$SK/../SKILL.md" "$SK/../references/"*.md | sort -u); do
  case "$f" in *.sh) f="scripts/$f" ;; esac; [ -f "$SK/../$f" ] || bad "the instructions name a file that exists: $f"; done

# ---------- safe_delete.sh ----------
L="$HOME/Library"; AS="$L/Application Support"; D="$SK/safe_delete.sh"; SDK="$L/Android/sdk/system-images"; AVD="$HOME/.android/avd"
mkdir -p "$T/ps"; printf '#!/bin/bash\necho "%s/Applications/Zzopen.app/Contents/MacOS/Zzopen"\n' "$HOME" > "$T/ps/ps"; chmod +x "$T/ps/ps"   # "Zzopen" counts as running
sd() { PATH="$T/ps:$PATH" /bin/bash "$D" "$@"; }
app() { mkdir -p "$HOME/Applications/$1.app/Contents"; printf '<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>%s</string></dict></plist>' "$2" > "$HOME/Applications/$1.app/Contents/Info.plist"; }
data() { mkdir -p "$AS/$1"; echo x > "$AS/$1/${2:-Local State}"; touch -t "${3:-202501010000}" "$AS/$1/${2:-Local State}"; }
app Zzkept com.zzkept.mac; app Zzopen com.zzopen.mac; app "Zz Studio" com.zzbrand.ide
data Zzgone; data Zzkept; data Zzbrand; data Zzrecent "Local State" "$(date +%Y%m%d0000)"; data Zzplain notes; data com.zzvendor.Installer f
data Zzpref f; data Zzapple f; mkdir -p "$L/Preferences"; : > "$L/Preferences/com.zzpref.app.plist"; : > "$L/Preferences/com.apple.zzapple.plist"
mkdir -p "$L/Caches/com.zzopen.mac" "$L/Caches/com.zzclosed/x" "$L/Caches/com.apple.zz" "$L/Caches/Google/AndroidStudio2099.1" "$L/Caches/Google/AndroidStudio2001.1/LocalHistory" \
  "$L/Caches/Google/AndroidStudio2002.1" "$AS/Google/Zzchrome" "$L/Keychains" "$HOME/.ssh" "$HOME/.npm/_cacache" "$HOME/Documents/taxes" "$HOME/Documents/build" \
  "$HOME/Pictures/P.photoslibrary" "$HOME/Applications/AS.app/Contents/Resources" "$HOME/Downloads/jdk/bin" \
  "$SDK/android-30/used/arm64-v8a" "$SDK/android-31/free/arm64-v8a" "$AVD/Pix.avd" "$AVD/Broken.avd"
echo 'image.sysdir.1 = system-images/android-30/used/arm64-v8a/' > "$AVD/Pix.avd/config.ini"; echo path > "$AVD/Pix.ini"
echo '{ "dataDirectoryName": "AndroidStudio2099.1" }' > "$HOME/Applications/AS.app/Contents/Resources/product-info.json"
: > "$HOME/Downloads/jdk/release"; : > "$HOME/Downloads/jdk/bin/java"; chmod +x "$HOME/Downloads/jdk/bin/java"
: > "$HOME/Downloads/App.dmg"; : > "$HOME/Downloads/photos.zip"; : > "$HOME/Downloads/cv.pdf"; : > "$HOME/java_error_in_studio_1.log"; ln -s "$HOME/Documents" "$L/Caches/link"
cd "$W/clean" && mkdir -p keys/build && : > keys/build.gradle && : > keys/build/release.jks
mk trackedbuild; mkdir build; echo x > build/keep; git add -f build; git commit -qm b
cd "$W/badindex" && mkdir build; cd "$T" || exit 1

refused=( "" / . "$HOME" "$HOME/" "$L" "$L/" "$L/Caches" "$L/Caches/" "$HOME/Documents" "$HOME/Documents/" "$HOME/Desktop" "$HOME/Downloads" "$HOME/.Trash" \
  "$HOME/Pictures" "$HOME/Pictures/P.photoslibrary" "$HOME/.ssh" "$L/Keychains" "$HOME/.gradle" "$HOME/.gradle/caches" "$HOME/.npm" /Users /Applications /Library \
  "$AS" "$AS/Google" "$AS/Google/Zzchrome" "$AS/Zzkept" "$AS/Zzbrand" "$AS/Zzrecent" "$AS/Zzplain" "$AS/Zzapple" "$AS/Zzgone/Local State" \
  "$L/Caches/Google" "$L/Caches/Google/AndroidStudio2099.1" "$L/Caches/com.apple.zz" "$L/Caches/com.zzopen.mac" \
  "$L/Caches/../../Documents" "$L/Caches//com.zzclosed" "$L/Caches/link" "$L/Caches/link/taxes" "$L/Caches/nothing-here" "$HOME/Downloads/cv.pdf" \
  "$SDK" "$SDK/android-30" "$SDK/android-30/used" "$AVD" "$HOME/Documents/taxes" "$HOME/Documents/build" \
  "$W/clean" "$W/clean/.git" "$W/clean/keys/build" "$W/trackedbuild/build" "$W/badindex/build" )
delete_ok=( "$L/Caches/com.zzclosed" "$L/Caches/Google/AndroidStudio2002.1" "$HOME/.gradle/caches/7.0" "$HOME/.npm/_cacache" "$HOME/java_error_in_studio_1.log" "$W/clean/build" "$SDK/android-31/free" )
trash_ok=( "$AS/Zzgone" "$AS/com.zzvendor.Installer" "$AS/Zzpref" "$L/Caches/Google/AndroidStudio2001.1" "$AS/Google/AndroidStudio2001.1" "$HOME/Downloads/App.dmg" "$HOME/Downloads/photos.zip" "$HOME/Downloads/jdk" "$AVD/Pix.avd" )
expect() { # <wanted start of line> <label> <paths...>
  local want="$1" label="$2" out i=0 p line; shift 2; out=$(sd --check "$@" | grep -E '^(ALLOWED|REFUSED) ')
  for p in "$@"; do i=$((i+1)); line=$(printf '%s\n' "$out" | sed -n "${i}p")
    case "$line" in $want*) ok "$label '${p/#$HOME/~}'" ;; *) bad "$label '${p/#$HOME/~}'" "got: ${line:-nothing}" ;; esac; done
}
before=$(state | md5)
expect "REFUSED"          "remove: refuses"         "${refused[@]}"
expect "ALLOWED  delete"  "remove: may delete"      "${delete_ok[@]}"
expect "ALLOWED  trash"   "remove: only to Trash"   "${trash_ok[@]}"
exec 7< "$AS/Zzgone/Local State"; has "remove: refuses a folder that's in use" "$(sd --check "$AS/Zzgone" 7<&-)" "IN USE by"; exec 7<&-
has "remove: refuses when the home folder is unknown" "$(HOME="" sd --check "$L/Caches/com.zzclosed")" "REFUSED"
sd "$L/Caches/com.zzclosed" >/dev/null
[ "$before" = "$(state | md5)" ] && ok "remove: checking changes nothing" || bad "remove: checking changes nothing"

if [ "${1:-}" = "--with-delete" ]; then
  case "$HOME" in "$T"/home) ;; *) echo "unexpected home folder"; exit 1 ;; esac
  code() { sd --check "$1" | sed -n -E 's/.* --(delete|trash) ([0-9a-f]{6}) .*/\2/p'; }
  gone() { [ ! -e "$2" ] && ok "$1" || bad "$1" "still there: $2"; }
  kept() { [ -e "$2" ] && ok "$1" || bad "$1" "gone: $2"; }
  c=$(code "$W/clean/build"); g=$(code "$AS/Zzgone")
  sd --delete "$W/clean/build" >/dev/null;                                kept "real: no code, nothing removed" "$W/clean/build"
  sd --delete 000000 "$W/clean/build" >/dev/null;                         kept "real: wrong code, nothing removed" "$W/clean/build"
  sd --delete "$g" "$W/clean/build" >/dev/null;                           kept "real: another folder's code, nothing removed" "$W/clean/build"
  sd --delete "$c" "$W/clean/build" "$L/Caches/com.zzclosed" >/dev/null;  kept "real: two folders at once, nothing removed" "$W/clean/build"
  sd --delete "$g" "$AS/Zzgone" >/dev/null;                               kept "real: app data can't be deleted for good" "$AS/Zzgone"
  sd --trash "$g" "$HOME/Documents/taxes" >/dev/null;                     kept "real: personal folder can't be trashed" "$HOME/Documents/taxes"
  out=$(sd --delete "$c" "$W/clean/build"); has "real: says what it deleted" "$out" "DELETED"
  gone "real: build folder is deleted" "$W/clean/build"; kept "real: the code beside it stays" "$W/clean/a"
  out=$(sd --trash "$g" "$AS/Zzgone"); has "real: says what it trashed" "$out" "TRASHED"
  gone "real: app data has left its place" "$AS/Zzgone"
  [ "$(cat "$HOME/.Trash/Zzgone "*/"Local State" 2>/dev/null)" = x ] && ok "real: it's in the Trash, contents intact" || bad "real: it's in the Trash, contents intact"
  sd --trash "$(code "$AVD/Pix.avd")" "$AVD/Pix.avd" >/dev/null; gone "real: emulator is trashed" "$AVD/Pix.avd"; gone "real: with its .ini file" "$AVD/Pix.ini"
  kept "real: older Trash contents stay" "$HOME/.Trash/old"
  log=$(cat "$HOME/.disk-analysis/removed.log" 2>/dev/null); has "real: the log lists the deletion" "$log" "work/clean/build"; has "real: the log says where trashed things went" "$log" ".Trash/Zzgone "
else
  echo "skip  real removal inside the temporary folder (add --with-delete to include it)"
fi

echo; echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
