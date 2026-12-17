# Plain explanations

What common space users are, in words anyone understands. For each: what it is, what
happens if it's removed, whether it comes back, and the normal Mac way to deal with it.
Use these words in reports (adapt to the person's language and level).

## Contents
- [macOS and system](#macos-and-system)
- [Personal files](#personal-files)
- [Apps](#apps)
- [Developer tools](#developer-tools)

## macOS and system

**System Data / macOS** - macOS itself, its recovery tools, swap and protected app data.
Most of it can't and shouldn't be cleaned by hand. 25-40 GB is normal. If System Data is
much bigger, the cause is usually caches, Time Machine snapshots or app data the person
can't see; look for those instead of touching system folders.

**Purgeable space** - space macOS can free by itself when needed (old caches, iCloud files
it can download again). System Settings counts it as available, so Settings may show more
free space than Terminal tools do.

**Swap (memory moved to disk)** - when apps need more memory than the Mac has, macOS parks
some of it on the disk. It shrinks after a restart or after closing heavy apps. A large,
full swap means the Mac needs more memory for its workload; it's not something to delete.

**Trash** - deleted files stay on the disk until the Trash is emptied. Moving something to
the Trash frees no space. Finder > Settings > Advanced > "Remove items from the Trash after
30 days" keeps it from growing.

**Time Machine local snapshots** - short-term backups macOS keeps on the disk when Time
Machine is on. macOS removes them automatically when space runs low.

**Pending macOS update** - a downloaded update waiting to be installed. Installing it needs
free space (often 2-3 times the download size).

**Temporary copies during app updates (`code_sign_clone`)** - when Chrome, Brave and similar
apps update while running, macOS keeps a temporary copy of the app. Quitting and reopening
the app, or restarting the Mac, removes it. Nothing needs deleting.

## Personal files

**Photos library** - all photos and videos in the Photos app. Never delete or edit files
inside the library package; it breaks the library. To save space: Photos > Settings >
iCloud > "Optimize Mac Storage" (keeps full copies in iCloud, small copies on the Mac), or
move the whole library to an external drive with Photos.

**iPhone/iPad backups** - full copies of a phone or tablet, often 10-100 GB each. Old
backups of devices the person no longer has are common. Manage them in Finder: connect or
select the device > Manage Backups, or System Settings > General > Storage > iOS Files.
If the device already backs up to iCloud, a local backup may be unneeded, but the person
decides.

**Messages attachments** - photos, videos and files sent in chats. Messages > Settings >
General > "Keep messages" (e.g. 1 year), or System Settings > General > Storage > Messages
to review big attachments. Deleting here also deletes them in iCloud if Messages in iCloud
is on.

**Mail** - emails and attachments stored on the Mac. For normal accounts (Gmail, Outlook,
iCloud) they're also on the server, so removing the local copy doesn't lose mail. "Mail
Downloads" are attachments the person opened; those are copies.

**iCloud Drive files on this Mac** - local copies of iCloud files. With System Settings >
Apple Account > iCloud > "Optimize Mac Storage", macOS keeps rarely used files only in the
cloud. Right-click > "Remove Download" frees one file's local copy without deleting it.
Deleting a file in iCloud Drive deletes it everywhere.

**iCloud Drive (Archive) folder** - a copy macOS made when iCloud Drive was turned off.
Often duplicates files that are still in iCloud. The person should compare before removing.

**Cloud-synced folders (Dropbox, Google Drive, OneDrive, iCloud Drive)** - deleting a file
here deletes it from the cloud and every other device. To save space, use the app's
"online only" option instead of deleting.

**Downloads** - things downloaded from the internet. Usually installers, zips and documents
that were already used. Easy to review by date.

**Installers (.dmg, .pkg)** - the box an app came in. Once the app is in Applications, the
installer isn't needed and can be downloaded again from the maker's website.

**Screen recordings and meeting recordings** - large video files, often forgotten on the
Desktop or in Documents/Zoom.

**Chat app media (WhatsApp, Telegram, Slack, Teams)** - photos and videos the app
downloaded. Use the app's own storage settings (for example Telegram > Settings > Data and
Storage > Storage Usage) rather than deleting folders.

**GarageBand / Logic sound libraries** - instrument sounds and loops. Remove them from inside
the app (GarageBand > Sound Library) so the app knows; they can be downloaded again.

## Apps

**Applications** - installed apps. An app not opened in 6+ months can usually be deleted by
dragging it to the Trash; App Store apps can be reinstalled for free.

**App data (Application Support)** - settings and content an app keeps: accounts, offline
files, downloaded models, chat history. Not a cache - deleting it can log the person out or
lose data. Only consider it for apps that are no longer installed.

**Leftovers of deleted apps** - when an app is dragged to the Trash, its data folders stay
behind. Confirm the app is really gone (not renamed or installed elsewhere) before calling
the folder a leftover.

**Caches** - saved copies an app can download or rebuild again. Removing them is safe; the
app may be a bit slower the first time.

**Browser caches** - saved copies of websites. Clear them in the browser (Settings > Privacy
> Clear browsing data > Cached images and files), not by deleting folders; this doesn't
log you out of websites.

**App update leftovers (ShipIt, Sparkle, *updater*)** - update files an app downloaded.
Once the update is installed they're not needed; the app downloads again if needed. Best
removed while the app is closed.

**Virtual machines, Docker** - whole extra computers stored as big files. Remove them from
inside the app (Parallels, UTM, Docker Desktop > Troubleshoot), never by deleting the disk image while the app runs.

**Games** - remove from inside Steam / Epic / Battle.net so they can be reinstalled.

## Developer tools

**Build folders (`build`, `.gradle` in a project, `node_modules`, `DerivedData`, `target`,
`.venv`)** - output and downloaded dependencies made when a project builds. Fully rebuilt by
the next build; costs build time, not code.

**Gradle caches (`~/.gradle/caches`)** - downloaded libraries and build results, one folder
per Gradle version, plus a shared build cache. A version folder no project uses is not
needed. Deleting a used one is safe but makes the next build slower.

**Android SDK system images** - one Android version for emulators (often 2-8 GB each). Not
needed if no emulator uses it; can be reinstalled from Android Studio's SDK Manager.

**Android emulators (AVDs)** - virtual phones. Each grows with use. Delete unused ones from
Android Studio > Device Manager.

**Android Studio / JetBrains folders per version** - every IDE version keeps its own caches,
settings and logs. When a version is no longer installed, its folders are leftovers. The
installed version's folders are in use. Old cache folders can hold Local History (the IDE's
own record of past edits); old settings folders can hold scratch files.

**Kotlin/Native (`~/.konan`)** - compilers and toolchains for Kotlin Multiplatform, one per
Kotlin version. Old versions download again if a project needs them.

**Xcode** - DerivedData is build output (safe). Archives are exported app builds needed to
read old crash reports (person decides). iOS DeviceSupport is re-created when a device
connects. Unavailable simulators belong to removed iOS versions.

**Package manager caches (npm, Yarn, pnpm, Bun, pip, uv, Homebrew, CocoaPods, Maven, Go,
Cargo)** - copies of downloaded packages. Downloaded again when needed. Use the folder
itself or the tool's own clean command; for Homebrew remove only `~/Library/Caches/Homebrew`
(`brew cleanup` also deletes old installed versions).

**Language versions (nvm, pyenv, rbenv, SDKMAN, conda)** - each installed Node/Python/Java
version. Old versions are fine to remove only if no project needs them; the person decides.

**Git worktrees** - an extra working copy of the same repo. Commits live in the main repo,
so removing a worktree only loses files that were never committed. `git worktree remove`
refuses if there are edited or new files, but it deletes git-ignored files (`.env`, signing
keys, `local.properties`) without a warning, so those must be listed and saved first.

**JDK copies in Downloads** - unpacked Java kits that were never installed. Not needed if
no setting points to them and Java is installed normally.

**Memory dumps (`.hprof`, `java_error_in_*.log`, `core.*`)** - written when an app crashed
or ran out of memory, for debugging that crash. Nothing reads them again.
