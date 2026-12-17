#!/bin/bash
# Apps and their data: app sizes with last-opened date, app data, caches, update leftovers,
# browser caches, virtual machines, Docker, games and logs. Read-only.
source "$(dirname "$0")/lib.sh"
L="$HOME/Library"

section "APPLICATIONS - biggest, with the date each was last opened"
for a in /Applications/*.app /Applications/*/*.app "$HOME"/Applications/*.app; do
  [ -d "$a" ] || continue
  lu=$(mdls -raw -name kMDItemLastUsedDate "$a" 2>/dev/null)
  case "$lu" in ""|"(null)") lu="unknown" ;; *) lu=${lu%% *} ;; esac
  printf "%s\t%s\t%s\n" "$(kb "$a")" "$lu" "$a"
done | sort -t$'\t' -k1,1nr | head -30 | while IFS=$'\t' read -r k lu a; do
  flag=""; d=$(days_since "$lu"); [ -n "$d" ] && [ "$d" -ge 180 ] && flag="  <- not opened in $((d/30)) months"
  printf "%10s  last opened %-10s  %s%s\n" "$(human "$k")" "$lu" "$(basename "$a" .app)" "$flag"
done
note "'unknown' = macOS has no record of it being opened (helper apps, or never launched)."

section "APP DATA (~/Library/Application Support) - settings and content apps keep; not a cache"
top_children "$L/Application Support" 15; echo "Total: $(human "$TOP_TOTAL_KB")"
note "A folder whose app is no longer in Applications may be a leftover. Check the app list before saying so."

section "APP CACHES (~/Library/Caches) - copies apps can download or rebuild again"
top_children "$L/Caches" 15; echo "Total: $(human "$TOP_TOTAL_KB")"
note "Don't offer this total as one item: an update in progress and the installed IDE's Local History can be in here."

section "APP UPDATE LEFTOVERS (10 MB or more; downloaded updates the app can fetch again)"
any=0
for p in "$L"/Caches/*ShipIt* "$L"/Caches/*[Uu]pdater* "$L"/Caches/*/org.sparkle-project.Sparkle; do
  [ -e "$p" ] || continue
  k=$(kb "$p"); [ "${k:-0}" -ge 10000 ] || continue
  any=1; printf "%10s  %s\n" "$(human "$k")" "$(tilde "$p")"
done
[ "$any" = 0 ] && echo "None."

section "BROWSER CACHES (clear inside the browser: Clear browsing data > Cached images and files)"
row "$L/Caches/Google/Chrome" "Google Chrome"
row "$L/Caches/BraveSoftware" "Brave"
row "$L/Caches/Microsoft Edge" "Microsoft Edge"
row "$L/Caches/Firefox" "Firefox"
row "$L/Caches/Arc" "Arc"
row "$L/Caches/com.apple.Safari" "Safari"

section "VIRTUAL MACHINES, DOCKER AND GAMES"
out=$( row "$L/Containers/com.docker.docker" "Docker Desktop"
       row "$HOME/.orbstack" "OrbStack"
       row "$HOME/.colima" "Colima"
       row "$HOME/Parallels" "Parallels virtual machines"
       row "$L/Containers/com.utmapp.UTM" "UTM virtual machines"
       row "$HOME/Virtual Machines.localized" "VMware virtual machines"
       row "$HOME/VirtualBox VMs" "VirtualBox virtual machines"
       row "$L/Application Support/Steam" "Steam games"
       row "$L/Application Support/Epic" "Epic Games"
       row "$L/Application Support/Battle.net" "Battle.net" )
echo "${out:-None.}"

section "LOGS AND CRASH REPORTS"
top_children "$L/Logs" 5; echo "Total: $(human "$TOP_TOTAL_KB")"
