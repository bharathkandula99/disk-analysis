#!/bin/bash
# Developer tools: Android SDK and emulators, Gradle (with which versions projects really use),
# Android Studio / JetBrains caches per version (installed or not), Kotlin/Native, Xcode,
# package-manager caches, JDK copies and memory dumps. Read-only.
source "$(dirname "$0")/lib.sh"
L="$HOME/Library"

section "ANDROID SDK"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$L/Android/sdk}}"
AVD="${ANDROID_AVD_HOME:-$HOME/.android/avd}"
# Which system image each emulator uses (config lines may have spaces around '=').
avd_image() { sed -n -E 's|^image\.sysdir\.1 *= *system-images/(.*[^/])/?$|\1|p' "$1/config.ini" 2>/dev/null | head -1; }
: > "${ERRF}.img"
for a in "$AVD"/*.avd "$AVD"/gradle-managed/*.avd; do
  [ -d "$a" ] && printf "%s\t%s\n" "$(avd_image "$a")" "$(basename "$a" .avd)" >> "${ERRF}.img"
done
if [ -d "$SDK" ]; then
  row "$SDK" "Android SDK total ($(tilde "$SDK"))"
  top_children "$SDK" 6 | sed 's/^/  /'
  echo "  System images (an Android version for emulators) and which emulators use them:"
  for i in "$SDK"/system-images/*/*; do
    [ -d "$i" ] || continue
    rel=${i#$SDK/system-images/}
    users=$(awk -F'\t' -v r="$rel" 'index($1, r "/")==1 || $1==r {print $2}' "${ERRF}.img" | tr '\n' ' ')
    printf "%s\t%s\t%s\n" "$(kb "$i")" "$rel" "${users:-NO EMULATOR uses it}"
  done | sort -t$'\t' -k1,1nr | while IFS=$'\t' read -r k n u; do printf "%10s      %-45s used by: %s\n" "$(human "$k")" "$n" "$u"; done
else echo "No Android SDK found."; fi

section "ANDROID EMULATORS (AVDs)"
if [ -d "$AVD" ]; then
  for a in "$AVD"/*.avd "$AVD"/gradle-managed; do
    [ -d "$a" ] || continue
    used=$(stat -f %Sm -t %Y-%m-%d "$a")
    printf "%s\t%s\t%s\t%s\n" "$(kb "$a")" "$used" "$(basename "$a" .avd)" "$(avd_image "$a")"
  done | sort -t$'\t' -k1,1nr | while IFS=$'\t' read -r k u n i; do
    [ "$n" = gradle-managed ] && i="test devices Gradle creates by itself"
    printf "%10s  %-28s changed %s  %s\n" "$(human "$k")" "$n" "$u" "${i:-(no system image set)}"
  done
else echo "No emulators found."; fi
rm -f "${ERRF}.img"

section "GRADLE CACHES"
G="$HOME/.gradle"
if [ -d "$G" ]; then
  row "$G" "Gradle folder (not one item: gradle.properties and init scripts in it are personal settings)"
  { top_children "$G/caches" 12; printf "%10s  %s\n" "$(human "$TOP_TOTAL_KB")" "= all of caches/ (can be rebuilt)"; } | sed 's/^/  /'
  row "$G/wrapper/dists" "wrapper/dists (Gradle downloads, can be downloaded again)"
  # Which Gradle versions do projects on this Mac actually use?
  find "$HOME" -xdev \( -path "$HOME/Library" -o -path "$HOME/.Trash" -o -path "$G" -o -name node_modules \
       -o -name build -o -name .git \) -prune -o -path "*/gradle/wrapper/gradle-wrapper.properties" -print 2>/dev/null |
    while IFS= read -r f; do sed -n -E 's/^distributionUrl=.*gradle-([0-9][^/]*)-(bin|all)\.zip.*/\1/p' "$f"; done |
    sort | uniq -c | awk '{print $2 "\t" $1}' > "${ERRF}.gv"
  echo "  Gradle versions on this Mac and how many projects use each:"
  { for d in "$G"/caches/[0-9]*; do [ -d "$d" ] && echo "cache	$(basename "$d")	$d"; done
    for d in "$G"/wrapper/dists/gradle-*; do [ -d "$d" ] && echo "dist	$(basename "$d" | sed -E 's/^gradle-//; s/-(bin|all)$//')	$d"; done
  } | while IFS=$'\t' read -r kind v d; do
    n=$(awk -F'\t' -v v="$v" '$1==v {print $2}' "${ERRF}.gv"); n=${n:-0}
    label="cache"; [ "$kind" = dist ] && label="download"
    printf "%10s  Gradle %-18s %-8s used by %s project(s)%s\n" "$(human "$(kb "$d")")" "$v" "$label" "$n" "$([ "$n" = 0 ] && echo '  <- no project found using it')"
  done
  echo "  All Gradle versions that projects ask for:"; awk -F'\t' '{print "    " $1 " (" $2 " projects)"}' "${ERRF}.gv" | head -25
  rm -f "${ERRF}.gv"
  note "Project counts come from gradle-wrapper.properties files found in your home folder (outside Library)."
else echo "No Gradle folder found."; fi

section "ANDROID STUDIO / JETBRAINS IDE FOLDERS (per version)"
installed=$(installed_ides)
echo "Installed IDE versions: $(echo $installed)"
for base in "$L/Caches/Google" "$L/Application Support/Google" "$L/Logs/Google" \
            "$L/Caches/JetBrains" "$L/Application Support/JetBrains" "$L/Logs/JetBrains"; do
  for d in "$base"/*; do
    [ -d "$d" ] || continue
    n=$(basename "$d")
    is_ide_dir_name "$n" || continue
    if echo "$installed" | grep -qx "$n"; then st="INSTALLED - in use"; else st="NOT INSTALLED - leftover from an old version"; fi
    extra=""
    [ -d "$d/LocalHistory" ] && extra="; has Local History $(human "$(kb "$d/LocalHistory")")"
    [ -d "$d/scratches" ] && [ -n "$(ls -A "$d/scratches" 2>/dev/null)" ] && extra="$extra; has scratch files"
    row "$d" "$(tilde "$d")  [$st$extra]"
  done
done

section "KOTLIN/NATIVE (~/.konan)"
[ -d "$HOME/.konan" ] && { top_children "$HOME/.konan" 10; echo "Total: $(human "$TOP_TOTAL_KB")"; } || echo "Not found."

section "XCODE AND iOS SIMULATORS"
row /Applications/Xcode.app "Xcode app"
row "$L/Developer/Xcode/DerivedData" "DerivedData (build output, rebuilt automatically)"
row "$L/Developer/Xcode/Archives" "Archives (app builds you exported; needed to read old crash reports)"
row "$L/Developer/Xcode/iOS DeviceSupport" "iOS DeviceSupport (re-created when a device is connected)"
row "$L/Developer/CoreSimulator/Devices" "Simulator devices"
row "$L/Developer/CoreSimulator/Caches" "Simulator caches"
row /Library/Developer/CoreSimulator "Simulator runtimes (system-wide)"
row /Library/Developer/CommandLineTools "Command Line Tools"
if [ -d /Applications/Xcode.app ]; then
  u=$(run_with_timeout 30 xcrun simctl list devices unavailable 2>/dev/null | grep -c "(unavailable")
  echo "Unavailable simulators (for removed iOS versions): ${u:-0}"
fi

section "PACKAGE MANAGER DOWNLOAD CACHES (downloaded again when needed)"
row "$HOME/.npm/_cacache" "npm cache"
row "$HOME/.npm/_npx" "npx packages"
row "$L/Caches/Yarn" "Yarn cache"
row "$L/pnpm/store" "pnpm store (linked into projects; deleting may free less than shown)"
row "$HOME/.bun/install/cache" "Bun cache"
row "$L/Caches/pip" "pip cache"
row "$HOME/.cache/uv" "uv cache"
row "$L/Caches/Homebrew" "Homebrew downloads"
row "$L/Caches/CocoaPods" "CocoaPods cache"
row "$HOME/.m2/repository" "Maven repository (can hold libraries built on this Mac; those can't be downloaded again)"
row "$HOME/go/pkg/mod" "Go modules"
row "$HOME/.cargo/registry" "Rust crates"
row "$HOME/.cache" "~/.cache (various tools)"; top_children "$HOME/.cache" 6 | sed 's/^/    /'

section "JAVA (JDKs)"
/usr/libexec/java_home -V 2>&1 | grep -E "^\s+[0-9]" | sed 's/^ */  installed: /'
echo "JDK copies in Downloads/Desktop/Documents (not installed):"
find "$HOME/Downloads" "$HOME/Desktop" "$HOME/Documents" -maxdepth 4 -type f -path "*/bin/java" 2>/dev/null |
while IFS= read -r j; do
  home=$(dirname "$(dirname "$j")"); top="$home"; case "$top" in */Contents/Home) top=${top%/Contents/Home} ;; esac
  refs=$(grep -l -F "$top" "$HOME/.gradle/gradle.properties" "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.bash_profile" "$HOME/.bashrc" \
         "$L"/Application\ Support/Google/*/options/jdk.table.xml "$L"/Application\ Support/JetBrains/*/options/jdk.table.xml 2>/dev/null | head -3)
  row "$top" "$(tilde "$top")  [$( [ -n "$refs" ] && echo "USED by: $(echo $refs | sed "s|$HOME|~|g")" || echo "no settings point to it")]"
done

section "MEMORY DUMPS AND CRASH FILES"
find "$HOME" -maxdepth 3 \( -path "$HOME/Library" -prune \) -o -type f \( -name "*.hprof" -o -name "java_error_in_*.log" -o -name "core.[0-9]*" \) -print 2>/dev/null |
  while IFS= read -r f; do row "$f" "$(tilde "$f")  (written when an app crashed; nothing reads it again)"; done
row "$L/Logs/DiagnosticReports" "Crash reports"
