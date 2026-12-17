#!/bin/bash
# Disk overview for macOS. Read-only, except --save, which writes one small text
# snapshot to ~/.disk-analysis/history/ so the next run can show what changed.
# Usage: bash overview.sh [--save]
source "$(dirname "$0")/lib.sh"
SAVE=0; [ "${1:-}" = "--save" ] && SAVE=1

if [ "$(uname)" != "Darwin" ]; then
  echo "These scripts support macOS only (this computer runs $(uname))."; exit 2
fi

section "THIS MAC"
echo "macOS $(sw_vers -productVersion) on $(uname -m)"
model=$(system_profiler SPHardwareDataType 2>/dev/null | awk -F': ' '/Model Name/{print $2; exit}')
chip=$(sysctl -n machdep.cpu.brand_string 2>/dev/null)
echo "${model:-Mac} | ${chip:-unknown chip} | RAM $(( $(sysctl -n hw.memsize) / 1073741824 )) GB"

section "DISK (same units as Finder: 1 GB = 1,000,000,000 bytes)"
info=$(diskutil info / 2>/dev/null)
tot=$(echo "$info" | awk -F'[()]' '/Container Total Space/{split($2,a," "); print a[1]; exit}')
fre=$(echo "$info" | awk -F'[()]' '/Container Free Space/{split($2,a," "); print a[1]; exit}')
if [ -z "$tot" ] || [ -z "$fre" ]; then
  read -r tot fre <<EOF
$(df -k / | awk 'NR==2{print $2*1024, $4*1024}')
EOF
fi
used=$(( tot - fre ))
awk -v t="$tot" -v f="$fre" 'BEGIN{ u=t-f; p=u/t*100;
  printf "Total %.0f GB | Used %.0f GB | Free %.1f GB | %.0f%% full\n", t/1e9, u/1e9, f/1e9, p;
  s = (f<10e9 || p>=95) ? "CRITICAL - the Mac will slow down and updates may fail" : (f<30e9 || p>=85) ? "LOW" : "OK";
  print "DISK_STATUS: " s }'
note "System Settings may show a little more free space: it also counts 'purgeable' space macOS can clear by itself."

section "PARTS OF THE DISK (APFS volumes)"
cont=$(echo "$info" | awk -F': +' '/APFS Container:/{print $2; exit}')
diskutil apfs list ${cont:+"$cont"} 2>/dev/null | awk '
  /Disk \(Role\)/ { role=$0; sub(/.*\(/,"",role); sub(/\).*/,"",role) }
  /Name:/ { n=$0; sub(/.*Name: +/,"",n); sub(/ \(Case.*/,"",n) }
  /Capacity Consumed/ { match($0,/[0-9]+ B/); b=substr($0,RSTART,RLENGTH-2)+0;
    printf "%10.1f GB  %s (%s)\n", b/1e9, n, role; if (role!="Data") sys+=b }
  END { printf "SYSTEM_VOLUMES_BYTES: %d\n", sys }' > "${ERRF}.vol"
grep -v SYSTEM_VOLUMES_BYTES "${ERRF}.vol"
sysvol=$(awk '/SYSTEM_VOLUMES_BYTES/{print $2}' "${ERRF}.vol"); rm -f "${ERRF}.vol"
note "'Data' holds your files and apps. The others are macOS itself, recovery tools and swap; they can't be cleaned by hand."

section "MEMORY"
sw=$(sysctl -n vm.swapusage)
echo "Swap (memory moved to disk): $(echo "$sw" | sed 's/(encrypted)//')"
memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{print "Memory free: " $2}'
echo "$sw" | awk '{ for (i=1;i<=NF;i++) { if ($i=="total") t=$(i+2)+0; if ($i=="used") u=$(i+2)+0 }
  if (t>0 && u/t>=0.75) printf "MEMORY_STATUS: HIGH - swap %d%% used: open apps need more memory than this Mac has, which makes it slow\n", u/t*100
  else print "MEMORY_STATUS: OK" }'

section "BACKUPS"
time_machine_status
snaps=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c "com.apple")
echo "Local snapshots: ${snaps:-0}"

section "PRIVACY ACCESS"
fda=yes
for p in "$HOME/Library/Mail" "$HOME/Library/Messages" "$HOME/Library/Safari" "$HOME/.Trash" \
         "$HOME/Library/Application Support/MobileSync"; do
  [ -e "$p" ] && ! readable "$p" && fda=no
done
echo "FULL_DISK_ACCESS: $fda"
[ "$fda" = no ] && note "macOS hides Trash, Mail, Messages and phone backups from this app. Their sizes show as 'hidden' until Full Disk Access is turned on."

section "TRASH"
if readable "$HOME/.Trash"; then row "$HOME/.Trash" "Trash (space comes back only after emptying it)"
else echo "    hidden  Trash (needs Full Disk Access to measure)"; fi

section "YOUR HOME FOLDER $(tilde "$HOME") - biggest items, including hidden ones"
top_children "$HOME" 25 hidden
home_kb=$TOP_TOTAL_KB; home_list=$(printf "%s\n" "$TOP_LIST" | mask_email)
echo "Home total: $(human "$home_kb")"

section "OUTSIDE YOUR HOME FOLDER"
out_kb=0; out_list=""
for p in /Applications /Library /opt/homebrew /usr/local /Users/Shared /private/var/folders /private/tmp; do
  [ -e "$p" ] || continue
  k=$(kb "$p"); out_kb=$(( out_kb + ${k:-0} )); out_list="$out_list$p	${k:-0}
"
  printf "%10s  %s\n" "$(human "${k:-0}")" "$p"
done
for u in /Users/*; do
  [ -d "$u" ] || continue; [ "$u" = "$HOME" ] || [ "$u" = /Users/Shared ] && continue
  echo "    hidden  $u (another user account on this Mac; needs admin rights to measure)"
done

section "HIDDEN TEMPORARY FILES"
tdir=$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null); base=${tdir%/T/}
clone_kb=0
for x in "$base"/X/*code_sign_clone*; do
  [ -e "$x" ] || continue
  app=$(basename "$x" | sed 's/\.code_sign_clone//'); k=$(kb "$x"); clone_kb=$(( clone_kb + ${k:-0} ))
  printf "%10s  %s\n" "$(human "${k:-0}")" "temporary copy of $app made during an update (gone when that app is quit and reopened, or after a restart)"
done
row "$base/T" "apps' temporary files"
row "$base/C" "apps' system caches"

section "WHAT WAS MEASURED"
awk -v used="$used" -v sys="${sysvol:-0}" -v h="$home_kb" -v o="$out_kb" 'BEGIN{
  m=(h+o)*1024; rest=used-sys-m; if (rest<0) rest=0;
  printf "Used: %.0f GB = macOS system parts %.0f GB + measured folders %.0f GB + not measurable %.0f GB\n", used/1e9, sys/1e9, m/1e9, rest/1e9;
  print "  (not measurable = protected system data, other accounts, and folders hidden by privacy settings)" }'

section "PENDING SYSTEM UPDATES"
upd=$(run_with_timeout 60 softwareupdate --list 2>&1)
if echo "$upd" | grep -q "Title:"; then
  echo "$upd" | sed -n 's/.*Title: \([^,]*\), Version: \([^,]*\), Size: \([0-9]*\)KiB.*/\1 (\2) - download \3/p' |
    awk '{ k=$NF; $NF=""; printf "  %s%.1f GB\n", $0, k*1024/1e9 }'
  note "Installing a macOS update needs free space; with very little space it can fail."
elif echo "$upd" | grep -qi "No new software"; then echo "None"
else echo "Could not check (offline or timed out)"; fi

section "DETECTED"
dev=no
for p in "$HOME/.gradle" "$HOME/Library/Android" "$HOME/.android" "$HOME/Library/Developer/Xcode" \
         /Applications/Xcode.app "/Applications/Android Studio.app" "$HOME/.npm" "$HOME/.m2" \
         "$HOME/.cargo" "$HOME/go" "$HOME/.nvm" "$HOME/.pyenv" "$HOME/.konan" /opt/homebrew/bin/brew \
         /usr/local/bin/brew "$HOME/Library/Containers/com.docker.docker" "$HOME/.orbstack"; do
  [ -e "$p" ] && { dev=yes; break; }
done
echo "DEV_TOOLS_DETECTED: $dev"

if [ "$SAVE" = 1 ]; then
  hist="$HOME/.disk-analysis/history"; mkdir -p "$hist"
  cur="$hist/$(date +%Y-%m-%d_%H%M).tsv"
  { echo "# disk-analysis snapshot. Values are KB (1 KB = 1024 bytes)."
    echo "disk:used	$(( used / 1024 ))"; echo "disk:free	$(( fre / 1024 ))"
    echo "system:macOS volumes	$(( ${sysvol:-0} / 1024 ))"
    echo "temp:app update copies	$clone_kb"
    printf "%s" "$out_list" | awk -F'\t' 'NF==2{print "outside:" $1 "\t" $2}'
    printf "%s\n" "$home_list" | awk -F'\t' 'NF==2{ sub(/ \(partly hidden\)$/,"",$2); print "home:" $2 "\t" $1 }'
  } > "$cur"
  prev=$(ls -1 "$hist"/*.tsv 2>/dev/null | grep -v -F "$cur" | tail -1)
  section "CHANGES SINCE LAST CHECK"
  if [ -n "$prev" ]; then
    echo "Previous check: $(basename "$prev" .tsv | sed 's/_\(..\)\(..\)$/ \1:\2/')"
    # Items that changed by 0.5 GB or more, then the total and what the tracked items don't explain.
    awk -F'\t' -v T="${ERRF}.tot" '/^#/ {next} NR==FNR {a[$1]=$2; next} {b[$1]=$2}
      END { du=b["disk:used"]-a["disk:used"]; tr=0
        for (k in b) if (k !~ /^disk:/) {
          if (k in a) d=b[k]-a[k]; else if (k ~ /^home:/) d=b[k]; else continue
          tr+=d; if (d*1024>=5e8 || d*1024<=-5e8) printf "%+9.1f GB  %s%s\n", d*1024/1e9, k, (k in a) ? "" : " (new)" }
        for (k in a) if (k ~ /^home:/ && !(k in b)) { tr-=a[k]; if (a[k]*1024>=5e8) printf "%+9.1f GB  %s (gone)\n", -a[k]*1024/1e9, k }
        printf "%+9.1f GB  TOTAL change in used space\n", du*1024/1e9 > T
        printf "%+9.1f GB  not explained by the items above (usually swap, protected system data or hidden folders)\n", (du-tr)*1024/1e9 > T }' \
      "$prev" "$cur" | sort -k1,1nr
    cat "${ERRF}.tot" 2>/dev/null; rm -f "${ERRF}.tot"
  else
    echo "First check on this Mac. Snapshot saved; the next check will show what changed."
  fi
  echo "Snapshot: $(tilde "$cur")"
fi
