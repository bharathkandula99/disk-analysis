# Safety tiers

Every item suggested for removal goes in exactly one tier. An item earns tier 1 only by
passing the check listed for it. If a check can't be done, the item moves down a tier.
A wrong "safe" is the worst mistake this skill can make; a cautious "needs your decision"
costs almost nothing. If two rules disagree, the stricter one wins. A folder that contains
git repos (an old project copy, an iCloud Drive (Archive) folder) follows the repo rules for them.

## Tier 1 - Very safe

Nothing personal is lost and nothing on the Mac uses it.

| Item | Required check |
|---|---|
| IDE cache/settings/log folders for a version that is not installed | Version not in the installed list from product-info.json (developer.sh marks it). The script sends folders with Local History or settings to the Trash, so they can be put back. |
| App update leftovers (`*ShipIt*`, `*/org.sparkle-project.Sparkle`, `*updater*` in Caches) | The app is closed (or not installed) **and** no update is under way. An open app with a big folder here may be partway through an update: then it isn't a leftover yet. Say "after it finishes updating". |
| Package manager download caches: npm `_cacache`, Yarn, pip, Homebrew downloads (`~/Library/Caches/Homebrew`), CocoaPods, Bun | No install is running. |
| Memory dumps and crash files (`.hprof`, `java_error_in_*.log`, `core.*`) | It's a dump file, not a log someone is investigating right now (ask if it's from today). |
| Installers (.dmg, .pkg, or a .zip holding an app) for apps that are installed | The app is in `ls /Applications ~/Applications`. When the name differs, search by bundle id with `mdfind "kMDItemCFBundleIdentifier == '<id>'"`. If you can't confirm it, tier 3. |
| Gradle version caches and wrapper downloads no project uses | repo-wide wrapper scan shows 0 projects. |
| JDK copies outside the normal install location | No settings point to them (developer.sh checks Gradle, shell profiles, IDE JDK tables) and they're not in `java_home -V`. |
| Temporary app copies (`code_sign_clone`) | Not a deletion: tell the person to quit and reopen the app or restart. |

## Tier 2 - Safe, but costs time

Rebuilt or downloaded again automatically; the cost is a slower next build, sync or launch.

- Build folders inside projects (`build`, project `.gradle`, `node_modules`, `.kotlin`, `.cxx`,
  `target`, `dist`, `.venv`, `DerivedData`, `Pods`), as found by repo_scan.sh.
- Gradle shared caches (`build-cache-1`, `modules-2`, used version folders), old Kotlin/Native versions.
- Xcode DerivedData, iOS DeviceSupport, unavailable simulators.
- uv and pnpm stores (they're linked into projects, so deleting may free less than shown).
- `npx` packages (`~/.npm/_npx`), and `~/.cache` folders of tools you know re-download them
  (uv, pre-commit, Firebase emulators). Unknown `~/.cache` folders go in tier 3.
- Browser caches (clear inside the browser).
- Caches of installed apps (`~/Library/Caches/<app>`), when the app is closed.

## Tier 3 - Needs the person's decision

Show the facts (size, date, what it is) and let them choose. Never push.

- Personal files: photos, videos, documents, recordings, music, Desktop and Downloads items
  other than installers.
- Messages, Mail, chat-app media, iPhone/iPad backups (show device and date).
- Anything in a cloud-synced folder (iCloud Drive, Dropbox, Google Drive, OneDrive): deleting
  removes it from every device. Prefer "online only" / "Remove Download".
- iCloud Drive (Archive) folders.
- Apps not opened in 6+ months; app data (Application Support) of apps that look uninstalled.
- Installers and archives for apps that aren't installed, or for another operating system
  (Linux `.rpm`, `linux-*.tar.gz`): they may be kept on purpose.
- iPhone simulators and their iOS versions. Say in the report that the person removes these in Xcode.
- Emulators, SDK system images, virtual machines, Docker data, games.
- Xcode Archives, language versions (nvm, pyenv, conda...).
- Git repos and worktrees: only CLEAN ones can be offered for removal (see below).
- Non-git project copies: can't be checked for unique changes.
- Personal project data (databases, backups, datasets).

## Tier 4 - Never touch

Don't offer these, even if asked casually; explain why instead.

- macOS system folders: `/System`, `/private` (except via the app or macOS itself), `/usr`
  (except `/usr/local` package caches), `/Library` items you can't name.
- Swap/VM files, Time Machine snapshots (macOS manages them).
- `~/.ssh`, `~/.gnupg`, Keychains, password manager data.
- Signing keys and certificates: `*.jks`, `*.keystore`, `*.p12`, `*.mobileprovision`, `*.pem`, `*.key`.
- `.env` files and credential files.
- `.git` folders directly (use git commands for worktrees).
- Anything inside a `.photoslibrary` package, the Messages database, the Mail database.
- Application Support of installed apps, except their documented caches.
- Other user accounts' files.
- Any repo or worktree that is not CLEAN. One exception: a worktree whose only status is
  LOCAL-FILES, after the person has saved its local files (see removing.md).

## Git repos and worktrees

From repo_scan.sh status:

| Status | What it means | What can be offered |
|---|---|---|
| CLEAN worktree | Every check passed: nothing uncommitted, its commits are on the remote, no local-only ignored files | Remove with `git worktree remove` (tier 3, low risk) or just its build folders (tier 2) |
| CLEAN repo | Every check passed: nothing uncommitted, no unpushed commits on or off a branch, no stashes, no local-only ignored files | Build folders (tier 2); the repo itself only if the person says they're done with it |
| UNCOMMITTED | Edited or new files not committed | Build folders only. Tell the person what's uncommitted |
| UNPUSHED / STASHES | Commits or stashes that exist only on this Mac | Build folders only. Suggest pushing first |
| LOCAL-ONLY | No remote at all | Build folders only. All history exists only here |
| LOCAL-FILES | Files git ignores on purpose (`.env`, signing keys, `local.properties`, notes), or edits it was told to hide. Git has no copy, and `git worktree remove` deletes them **without any warning** | Build folders only, until the person has seen the list and saved the files |
| TAG-ONLY | Commits kept only by a tag; this Mac can't tell if the tag was pushed | Build folders only |
| NESTED-WORK | A repo or submodule inside it isn't clean | Build folders only. Deal with the inner one first |
| UNCHECKED | Git couldn't read the repo, so nothing is known | Nothing. The person checks it by hand |
| BROKEN | Worktree link is gone; git can't check it | Build folders only, or the person checks it by hand |

Use "pushed", not "merged": squash merges make merged work look unmerged. "Pushed" is as of
the last fetch on this Mac; the scan never fetches.

## Traps that cause wrong answers

- **"Old" isn't "unused".** A big Gradle version folder can still serve many projects; use the
  project count from developer.sh. Decide IDE folders by the installed version, not the number.
- **Leftover apps.** Folder names don't always match app names, apps get renamed, and one
  folder can serve several apps ("Google" holds Chrome and Android Studio data). Check
  Applications, and search by bundle id when the folder is named like one (com.x.y).
  If you still can't tell, it's tier 3.
- **Work only on this Mac.** A repo whose current branch is pushed can still have unpushed
  commits on other branches and stashes; worktrees share them with the main repo.
- **"Git refuses if there's unsaved work"** is only half true. It warns about edited and new
  files, never about ignored ones, and those are often the only copy of passwords and keys.
- **A whole folder isn't one item.** Offer only the parts you checked. `~/Library/Caches` can hold
  an update in progress and the installed IDE's Local History. `~/.gradle` holds
  `gradle.properties` and init scripts, often with passwords: only `caches` and `wrapper/dists`
  inside it can be rebuilt. `~/.m2/repository` can hold libraries built on this Mac that can't be
  downloaded again (tier 3).
- **A failed check isn't a passed check.** An error, empty answer or timeout means "unknown".
- **Trash** frees nothing until emptied. System Settings counts "purgeable" space as free;
  Terminal tools don't, so numbers differ a little.
- **Cloud-only iCloud files** use no space. Never open, copy or hash them: that downloads them.
- **May free less than shown:** Finder duplicates on APFS, pnpm and uv stores (they share data).
- **Temporary app copies** (`code_sign_clone`) can add GB in days and vanish on restart; keep
  them out of growth trends.
- **Numbers change.** Re-measure right before deleting.
- **Looks harmless, isn't:** `brew cleanup` removes old installed versions; deleting in a
  cloud-synced folder deletes it on every device; touching files inside a Photos library
  breaks it.
- **If you were wrong, say so first.** Correct the earlier statement plainly, with the new
  number. People trust the report only if it corrects itself.
