#!/bin/bash
# Safety tests for the disk-analysis scripts. Everything happens in a temporary folder with a
# fake home, so your own files and repos are never touched.
# Usage: bash tests/run_tests.sh
SK="$(cd "$(dirname "$0")/../skills/disk-analysis/scripts" && pwd)"
T=$(mktemp -d -t disktests) && [ -n "$T" ] && [ -d "$T" ] || { echo "no temporary folder"; exit 1; }
T=$(cd "$T" && pwd -P) || exit 1
case "$T" in */disktests.*) ;; *) echo "unexpected temporary folder: $T"; exit 1 ;; esac
trap 'rm -rf "$T"' EXIT
export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid \
       GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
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

# ---------- report only ----------
# Any command that removes or changes files may only name the scripts' own temporary files.
risky=$(grep -nE '(^|[^[:alnum:]_.-])(rm|rmdir|mv|unlink|trash|truncate|sudo|osascript) |-delete|brew cleanup|worktree (remove|prune)|git[^|]* (clean|reset|checkout|fetch|pull|push) ' "$SK"/*.sh |
  grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | sed -E 's/(rm -r?f|mv) "\$(\{ERRF\}|ERRF|TMPD)[^"]*"( "\$TMPD[^"]*")?//g' |
  grep -E '(^|[^[:alnum:]_.-])(rm|rmdir|mv|unlink|trash|truncate|sudo|osascript) |-delete|brew cleanup|worktree (remove|prune)|git[^|]* (clean|reset|checkout|fetch|pull|push) ')
[ -z "$risky" ] && ok "report only: no script removes or changes your files" || bad "report only: no script removes or changes your files" "$risky"

mkdir -p "$HOME/Library/Caches/com.app" "$HOME/Library/Application Support/Google/AndroidStudio2001.1" "$HOME/.gradle/caches/7.0" "$HOME/Desktop" "$HOME/.Trash"
echo x > "$HOME/Library/Caches/com.app/f"; echo x > "$HOME/Desktop/cv.pdf"; echo x > "$HOME/.Trash/old"; echo x > "$HOME/.gradle/caches/7.0/f"
state() { find "$HOME" -exec stat -f "%N %p %z %Fm" {} + | LC_ALL=C sort; find "$HOME" -type f -exec md5 -r {} + | LC_ALL=C sort; }
state > "$T/before"
for s in personal_files apps developer; do /bin/bash "$SK/$s.sh" > "$T/$s.out" 2>&1 & done
/bin/bash "$SK/repo_scan.sh" > "$T/repo_scan.out" 2>&1 & /bin/bash "$SK/drill.sh" "$HOME" > "$T/drill.out" 2>&1 &
wait; state > "$T/after"
cmp -s "$T/before" "$T/after" && ok "report only: five scans leave every file exactly as it was" || bad "report only: five scans leave every file exactly as it was" "$(diff "$T/before" "$T/after" | head -5)"
for s in personal_files apps developer repo_scan drill; do
  [ -s "$T/$s.out" ] && ! grep -qE 'line [0-9]+: |syntax error|command not found' "$T/$s.out" && ok "runs cleanly: $s.sh" || bad "runs cleanly: $s.sh" "$(grep -E 'line [0-9]+: |error|not found' "$T/$s.out" | head -3)"
done
for f in $(grep -ohE '(references/[a-z_]+\.md|[a-z_]+\.sh)' "$SK/../SKILL.md" "$SK/../references/"*.md | sort -u); do
  case "$f" in *.sh) f="scripts/$f" ;; esac; [ -f "$SK/../$f" ] || bad "the instructions name a file that exists: $f"; done

echo; echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
