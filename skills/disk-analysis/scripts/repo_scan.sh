#!/bin/bash
# Finds git repos, worktrees and build output, and reports for each repo:
# size, rebuildable build output, and anything that exists ONLY on this Mac
# (uncommitted files, git-ignored files such as .env or signing keys, unpushed commits on any
# branch or on no branch, stashes, repos with no remote).
# A repo is CLEAN only if every check ran and passed. A check that fails means UNCHECKED.
#
# Read-only: never fetches, and GIT_OPTIONAL_LOCKS=0 stops `git status` from rewriting the index.
# "Pushed" means "on the remote as of the last fetch on this Mac".
#
# Usage: bash repo_scan.sh [folder ...]     (default: your home folder)
source "$(dirname "$0")/lib.sh"
export GIT_OPTIONAL_LOCKS=0 GIT_TERMINAL_PROMPT=0 GIT_NO_LAZY_FETCH=1
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
TMPD=$(mktemp -d -t diskrepo) && [ -d "$TMPD" ] || { echo "Could not create a temporary folder."; exit 1; }
trap 'rm -rf "$TMPD"; rm -f "$ERRF"' EXIT

if ! have_git; then
  echo "git is not installed on this Mac, so there are no repos to check."; exit 0
fi
[ $# -eq 0 ] && set -- "$HOME"

# Output folders that git tracks are part of the project, so they don't count.
tracked() { git -C "$(dirname "$1")" -c core.fsmonitor=false ls-files -- "$(basename "$1")" 2>/dev/null | head -1 | grep -q .; }
is_build_dir() { looks_like_build_dir "$1" && ! tracked "$1"; }

echo "Looking for repos and build output in: $(for r in "$@"; do printf "%s " "$(tilde "$r")"; done)"
find "$@" -xdev \( -path "$HOME/Library" -o -path "$HOME/.Trash" -o -path "$HOME/.*" -o -name "*.photoslibrary" \) -prune \
  -o -name .git -print -prune \
  -o -type d \( -name build -o -name node_modules -o -name .gradle -o -name .kotlin -o -name .venv -o -name venv \
       -o -name target -o -name dist -o -name .next -o -name Pods -o -name .cxx -o -name .dart_tool -o -name DerivedData \) -print -prune \
  2>/dev/null > "$TMPD/found"

: > "$TMPD/roots"; : > "$TMPD/builds"
while IFS= read -r p; do
  if [ "$(basename "$p")" = .git ]; then echo "$(dirname "$p")" >> "$TMPD/roots"
  elif is_build_dir "$p"; then printf "%s\t%s\n" "$(kb "$p")" "$p" >> "$TMPD/builds"; fi
done < "$TMPD/found"

# Give each build folder to the deepest repo that contains it; the rest are "outside any repo".
awk -F'\t' -v OUT="$TMPD/outside" 'NR==FNR { r[++n]=$0; next }
  { best=""; for (i=1;i<=n;i++) if (index($2, r[i] "/")==1 && length(r[i])>length(best)) best=r[i]
    if (best!="") s[best]+=$1; else print $1 "\t" $2 > OUT }
  END { for (k in s) print s[k] "\t" k }' "$TMPD/roots" "$TMPD/builds" > "$TMPD/buildsum"
touch "$TMPD/outside"

# fsmonitor=false: a repo's own config can name a program for git to run; never run it.
g() { git -C "$R" -c core.fsmonitor=false -c core.quotePath=false "$@" 2>/dev/null; }
add() { flags="$flags $1"; detail="$detail $2;"; }

# Ignored files that git can't bring back, one name per line, secrets and keys first.
# Build output and tool caches are left out: those are rebuilt.
local_files() {
  local e rank
  while IFS= read -r -d '' e; do
    case "$e" in '!! '*) e=${e#'!! '}; e=${e%/} ;; *) continue ;; esac
    case "${e##*/}" in .DS_Store|__pycache__|*.pyc|.pytest_cache|.mypy_cache|.ruff_cache) continue ;; esac
    looks_like_build_dir "$R/$e" && continue
    case "${e##*/}" in
      .env*|*.jks|*.keystore|*.p12|*.pem|*.key|*.mobileprovision|*secret*|*credential*|local.properties|keystore.properties) rank=0 ;;
      *) rank=1 ;;
    esac
    printf '%s\t%s\n' "$rank" "$(printf '%s' "$e" | LC_ALL=C tr '\t\n;' '   ')"
  done < "$TMPD/status" | LC_ALL=C sort -s -t$'\t' -k1,1n | cut -f2-
}

while IFS= read -r R; do
  [ -n "$R" ] || continue
  type=repo; owner=""
  if [ -f "$R/.git" ]; then
    gd=$(sed -n 's/^gitdir: //p' "$R/.git"); case "$gd" in /*) ;; *) gd="$R/$gd" ;; esac
    case "$gd" in
      */.git/modules/*|*/.git/worktrees/*/modules/*) type=submodule ;;
      */.git/worktrees/*) type=worktree; owner=${gd%%/.git/worktrees/*} ;;
    esac
    [ -d "$gd" ] || type=broken
  fi
  total=$(kb "$R"); build=$(awk -F'\t' -v r="$R" '$2==r {print $1}' "$TMPD/buildsum"); build=${build:-0}
  nested=$(awk -v r="$R" 'index(r, $0 "/")==1 {f=1} END{print f+0}' "$TMPD/roots")
  if [ "$type" = broken ]; then
    printf "%s\t%s\t%s\t%s\t%s\t-\t-\t-\tBROKEN\tlink to its main repo%s is gone, so git cannot check this folder for uncommitted edits\n" \
      "$total" "$build" "$nested" "$R" "$type" "${owner:+ $(tilde "$owner")}" >> "$TMPD/rec"; continue
  fi
  flags=""; detail=""; failed=0
  # A non-empty answer means git skipped a damaged .git here and is describing a parent repo.
  { up=$(g rev-parse --show-cdup) && [ -z "$up" ]; } || failed=1
  branch=$(g branch --show-current); [ -z "$branch" ] && branch="(detached)"
  last=$(g log -1 --format=%cs); last=${last:--}
  used=$(stat -f %Sm -t %Y-%m-%d "$(g rev-parse --absolute-git-dir)/index" 2>/dev/null); used=${used:--}

  # Options are spelled out so the person's git settings can't hide files from this check.
  g status --porcelain -z --ignored --untracked-files=normal --ignore-submodules=none --no-renames > "$TMPD/status" || failed=1
  dirty=$(LC_ALL=C tr '\0\n' '\n ' < "$TMPD/status" | LC_ALL=C grep -c -v '^!! ')
  local_files > "$TMPD/local"; nlocal=$(wc -l < "$TMPD/local" | tr -d ' ')
  # Tracked files whose edits git was told not to report (assume-unchanged, skip-worktree).
  hushed=$(g ls-files -v | LC_ALL=C grep -E '^([a-z]|S) ' | cut -c3- |
           while IFS= read -r f; do [ -e "$R/$f" ] && echo x; done | wc -l | tr -d ' ')

  head=""; g rev-parse -q --verify HEAD >/dev/null && head=HEAD
  remotes=$(g remote) || failed=1
  if [ -z "$remotes" ]; then
    add LOCAL-ONLY "no remote at all - every commit exists only on this Mac"
  elif [ "$type" = worktree ]; then
    n=0; [ -n "$head" ] && { n=$(g rev-list --count HEAD --not --remotes) || failed=1; }
    [ "${n:-0}" -gt 0 ] && add UNPUSHED "$n unpushed commit(s) on this branch"
  else
    n=$(g rev-list --count --branches --not --remotes) || failed=1
    if [ "${n:-0}" -gt 0 ]; then
      brs=$(g for-each-ref --format='%(refname:short)' refs/heads | while IFS= read -r b; do
              c=$(g rev-list --count "refs/heads/$b" --not --remotes); [ "${c:-0}" -gt 0 ] && printf "%s(%s) " "$b" "$c"; done)
      add UNPUSHED "$n unpushed commit(s) on: ${brs% }"
    fi
    if [ -n "$head" ]; then
      n=$(g rev-list --count HEAD --not --branches --remotes) || failed=1
      [ "${n:-0}" -gt 0 ] && add UNPUSHED "$n commit(s) on no branch at all (detached HEAD)"
    fi
    n=$(g rev-list --count --tags --not --branches --remotes $head) || failed=1
    [ "${n:-0}" -gt 0 ] && add TAG-ONLY "$n commit(s) kept only by a tag, and this Mac can't tell if that tag was pushed"
  fi
  if [ "$type" != worktree ]; then
    g stash list > "$TMPD/stash" || failed=1; n=$(wc -l < "$TMPD/stash" | tr -d ' ')
    [ "$n" -gt 0 ] && add STASHES "$n stash(es)"
  fi
  [ "$dirty" -gt 0 ] && add UNCOMMITTED "$dirty uncommitted/untracked file(s)"
  [ "$hushed" -gt 0 ] && add LOCAL-FILES "$hushed tracked file(s) whose edits git was told to hide"
  if [ "$nlocal" -gt 0 ]; then
    names=$(head -6 "$TMPD/local" | awk '{printf "%s%s", s, $0; s=", "}'); [ "$nlocal" -gt 6 ] && names="$names, +$((nlocal-6)) more"
    add LOCAL-FILES "$nlocal git-ignored item(s) that git can't restore: $names"
  fi
  [ "$failed" = 1 ] && add UNCHECKED "git could not read this repo, so it may hold work that exists only here"
  [ -z "$flags" ] && flags="CLEAN"
  [ "$type" = worktree ] && detail="$detail worktree of $(tilde "$owner");"
  flags=$(echo $flags | tr ' ' '\n' | awk '!seen[$0]++' | tr '\n' ' ')
  printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" "$total" "$build" "$nested" "$R" "$type" "$branch" "$last" "$used" \
    "${flags% }" "$(echo "$detail" | sed 's/^ *//; s/;$//')" >> "$TMPD/rec"
done < "$TMPD/roots"

# A repo is not clean if a repo or submodule inside it isn't: removing the outer one removes both.
if [ -s "$TMPD/rec" ]; then
  awk -F'\t' -v OFS='\t' 'NR==FNR { if ($9!="CLEAN") bad[$4]=1; next }
    $9=="CLEAN" { for (p in bad) if (index(p, $4 "/")==1) { $9="NESTED-WORK"
      $10="a repo inside it is not clean: " substr(p, length($4)+2) ($10 ? "; " $10 : ""); break } }
    { print }' "$TMPD/rec" "$TMPD/rec" > "$TMPD/rec2" && mv "$TMPD/rec2" "$TMPD/rec"
fi

section "SUMMARY"
if [ ! -s "$TMPD/rec" ]; then echo "No git repos found."
else
  awk -F'\t' '$3==0 {t+=$1; b+=$2} {n++; if ($5=="worktree") w++}
    $9=="CLEAN" && $3==0 {ct+=$1; cb+=$2; c++}
    END { printf "Repos found: %d (%d worktrees). Size %s, of which rebuildable build output %s.\n", n, w, h(t), h(b)
          printf "Clean (everything pushed, nothing that exists only here): %d, size %s, build output %s.\n", c, h(ct), h(cb) }
    function h(k) { return sprintf("%.1f GB", k*1024/1e9) }' "$TMPD/rec"
  awk -F'\t' '$9!="CLEAN" {n++} END{printf "Not clean (may hold something that exists only on this Mac): %d repo(s). One repo can be in several groups:\n", n}' "$TMPD/rec"
  awk -F'\t' '$9!="CLEAN" {print "  " $9}' "$TMPD/rec" | tr ' ' '\n' | grep -v '^$' | sort | uniq -c | awk '{printf "  %-12s %s repo(s)\n", $2, $1}'

  section "REPOS (biggest first)"
  sort -t$'\t' -k1,1nr "$TMPD/rec" | head -80 | while IFS=$'\t' read -r k b nst p t br last used fl det; do
    printf "%9s (build %s)  %s  [%s%s]\n" "$(human "$k")" "$(human "$b")" "$(tilde "$p")" "$t" "$([ "$nst" = 1 ] && echo ', inside another repo')"
    [ "$t" != broken ] && printf "           branch %s | last commit %s | last used %s\n" "$br" "$last" "$used"
    printf "           %s%s\n" "$fl" "${det:+: $det}"
  done
  n=$(wc -l < "$TMPD/rec"); [ "$n" -gt 80 ] && echo "... and $((n-80)) smaller repos"
fi

section "BUILD OUTPUT OUTSIDE ANY GIT REPO (often old project copies)"
if [ -s "$TMPD/outside" ]; then
  sort -t$'\t' -k1,1nr "$TMPD/outside" | head -15 | while IFS=$'\t' read -r k p; do printf "%10s  %s\n" "$(human "$k")" "$(tilde "$p")"; done
  awk -F'\t' '{s+=$1} END{printf "Total: %.1f GB\n", s*1024/1e9}' "$TMPD/outside"
else echo "None."; fi
note "'Pushed' is based on the remote as this Mac last saw it (nothing was fetched). Squash-merged branches still show as not merged, so this scan checks 'pushed', not 'merged'."
