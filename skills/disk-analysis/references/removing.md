# How the person removes things themselves

This skill only reports. It never deletes, moves or empties anything, so every step here is one
the person does. Your part is to check the item again, read-only, and give clear steps.

## 1. Before giving steps

- Say whether it can be undone. Unless the TIME_MACHINE line says OK, there's no backup to go
  back to. Say whether the item comes back by itself (caches, build files) or is gone for good.
- Measure it again if the scan isn't from today: `bash <base>/scripts/drill.sh "<folder>"`.
- Check that nothing is using it. Is the app open (`pgrep -x "<App name>"`)? Is a program running
  from that folder, like an updater at work (`ps -axo comm= | grep -F "<folder>"`)? If so, ask the
  person to quit it or let the update finish first.
- For a build folder: git must not track it (`git -C "<project>" ls-files -- "<folder>"` prints
  nothing), and it must not hold a signing key (`*.jks`, `*.keystore`, `*.p12`). If either fails,
  don't suggest removing it.

## 2. Pick the gentlest way

In this order: the app's own setting, then the tool's own command, then Finder. Give one way, not
three. **Never hand over an `rm` command:** one wrong character deletes the wrong thing for good,
while the Trash can be undone.

| Item | How the person removes it |
|---|---|
| Photos, phone backups, Messages, Mail, chat media, games, virtual machines | The app's own setting (see explanations.md) |
| Browser caches | The browser's Clear browsing data setting |
| `code_sign_clone` copies | Quit and reopen the app |
| Apps, installers, update leftovers, memory dumps, JDK copies, old IDE folders | Finder |
| Data of removed apps | Finder, after looking inside: it can hold bookmarks, passwords and chats |
| npm, pip, Yarn, uv, CocoaPods caches | `npm cache clean --force`, `pip3 cache purge`, `yarn cache clean`, `uv cache clean`, `pod cache clean --all` |
| Homebrew downloads | Finder: `~/Library/Caches/Homebrew`. Not `brew cleanup`: it also deletes old installed versions |
| Gradle caches and downloads | Stop Gradle (`./gradlew --stop` in a project), then Finder: only what's inside `~/.gradle/caches` and `~/.gradle/wrapper/dists`, never `~/.gradle` itself |
| Build folders in projects | Finder |
| Android system images, emulators | Android Studio > SDK Manager, Android Studio > Device Manager |
| iPhone simulators and their iOS versions | Xcode > Settings > Components for iOS versions, Window > Devices and Simulators for devices. If Xcode is in the Trash, do this before emptying it: put Xcode back, remove them, then delete Xcode. If Xcode is gone, it must be reinstalled first |
| Git worktrees | See below |

Old IDE folders can hold Local History (a record of past edits) and scratch files. Tell the person
to copy `LocalHistory` and `scratches` somewhere first if they might want them.

## 3. Steps in Finder

1. In Finder press Cmd+Shift+G, paste the folder's full path and press Return.
2. Check that the name matches, then move it to the Trash.
3. Use the Mac normally for a day. If something is missing, put it back from the Trash.
4. Empty the Trash. Only then does the space come back.

Give the full path of each item on its own line, so it can be copied.

## 4. Git worktrees

`git worktree remove` deletes git-ignored files (`.env`, signing keys, `local.properties`) without
a warning, even without `--force`. So before giving the command:
1. Scan it again: `bash <base>/scripts/repo_scan.sh "<worktree path>"`.
2. CLEAN: the person can run `git -C "<main repo>" worktree remove "<worktree path>"`.
3. LOCAL-FILES and no other status: list the ignored items that aren't build output
   (`git -C "<worktree path>" status --porcelain --ignored`, lines starting `!!`) and ask the
   person to copy them somewhere safe first. These often hold passwords, so not to a shared or
   synced folder. If the scan mentions edits git was told to hide, name those files too.
4. Any other status: don't suggest removing it. Say what would be lost.

## 5. Afterwards

If the person asks, run `bash <base>/scripts/overview.sh` again and say how much space came back.
