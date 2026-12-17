#!/bin/bash
# Personal files: photos, phone backups, messages, mail, chat apps, iCloud, media,
# Downloads, Desktop and big files. Read-only. The big-file search can take a few minutes.
source "$(dirname "$0")/lib.sh"

section "PHOTOS"
found=0
for lib in "$HOME"/Pictures/*.photoslibrary "$HOME"/Pictures/*/*.photoslibrary; do
  [ -e "$lib" ] || continue; found=1; row "$lib" "Photos library: $(basename "$lib")"
done
[ "$found" = 0 ] && echo "No Photos library in the Pictures folder."
row "$HOME/Pictures" "Pictures folder total"

section "iPHONE / iPAD BACKUPS"
B="$HOME/Library/Application Support/MobileSync/Backup"
if [ ! -d "$B" ]; then echo "None on this Mac."
elif ! readable "$B"; then echo "    hidden  Device backups exist (needs Full Disk Access to measure)"
else
  for b in "$B"/*; do
    [ -d "$b" ] || continue
    dev=$(defaults read "$b/Info.plist" "Device Name" 2>/dev/null)
    when=$(defaults read "$b/Info.plist" "Last Backup Date" 2>/dev/null | cut -d' ' -f1)
    row "$b" "Backup of '${dev:-unknown device}' (last backup ${when:-unknown})"
  done
fi

section "MESSAGES AND MAIL"
row "$HOME/Library/Messages" "Messages (texts and attachments on this Mac)"
row "$HOME/Library/Mail" "Mail (emails stored on this Mac)"
row "$HOME/Library/Containers/com.apple.mail/Data/Library/Mail Downloads" "Mail attachments you opened"

section "CHAT AND MEETING APPS (mostly downloaded photos, videos and files)"
for spec in \
  "WhatsApp|$HOME/Library/Group Containers/group.net.whatsapp.WhatsApp.shared" \
  "WhatsApp|$HOME/Library/Containers/net.whatsapp.WhatsApp" \
  "Telegram|$HOME/Library/Application Support/Telegram Desktop" \
  "Slack|$HOME/Library/Application Support/Slack" \
  "Microsoft Teams|$HOME/Library/Containers/com.microsoft.teams2" \
  "Zoom|$HOME/Library/Application Support/zoom.us" \
  "Zoom recordings|$HOME/Documents/Zoom" \
  "Discord|$HOME/Library/Application Support/discord"; do
  row "${spec#*|}" "${spec%%|*}"
done

section "iCLOUD DRIVE (only files downloaded to this Mac count)"
row "$HOME/Library/Mobile Documents" "iCloud Drive files kept on this Mac"
for a in "$HOME"/iCloud\ Drive\ \(Archive\)*; do
  row "$a" "$(basename "$a") - copy macOS made when iCloud Drive was turned off"
done

section "MUSIC AND MOVIES"
row "$HOME/Music" "Music folder"
row "$HOME/Movies" "Movies folder"
row "/Library/Application Support/GarageBand" "GarageBand sounds"
row "/Library/Application Support/Logic" "Logic sounds"

section "DOWNLOADS"
top_children "$HOME/Downloads" 15 hidden
echo "Downloads total: $(human "$TOP_TOTAL_KB")"
echo "Installers and archives (50 MB or more):"
find "$HOME/Downloads" "$HOME/Desktop" -maxdepth 2 -type f \( -iname '*.dmg' -o -iname '*.pkg' -o -iname '*.iso' \
     -o -iname '*.zip' -o -iname '*.tar.gz' -o -iname '*.xip' \) -size +100000 -print0 2>/dev/null |
  while IFS= read -r -d '' f; do printf "%s\t%s\t%s\n" "$(kb "$f")" "$(stat -f %Sm -t %Y-%m-%d "$f")" "$(tilde "$f")"; done |
  sort -t$'\t' -k1,1nr | while IFS=$'\t' read -r k d p; do printf "%10s  %s  %s\n" "$(human "$k")" "$d" "$p"; done

section "DESKTOP"
top_children "$HOME/Desktop" 10 hidden
echo "Desktop total: $(human "$TOP_TOTAL_KB")"

section "BIG FILES (1 GB or more) IN YOUR HOME FOLDER"
# Skips Library and hidden folders (app and tool data, covered by apps.sh/developer.sh) and build output.
# Cloud-only iCloud files have a big size but use no space; du shows real usage, so they drop out.
find "$HOME" -xdev \( -path "$HOME/Library" -o -path "$HOME/.*" -o -name .git -o -name node_modules \
     -o -name .gradle -o -name build -o -name "*.photoslibrary" \) -prune -o -type f -size +2000000 -print0 2>/dev/null |
while IFS= read -r -d '' f; do
  k=$(du -k "$f" 2>/dev/null | cut -f1)
  [ "${k:-0}" -ge 976563 ] && printf "%s\t%s\t%s\n" "$k" "$(stat -f %Sm -t %Y-%m-%d "$f")" "$(tilde "$f")"
done | sort -t$'\t' -k1,1nr | head -30 | while IFS=$'\t' read -r k d p; do printf "%10s  %s  %s\n" "$(human "$k")" "$d" "$p"; done
