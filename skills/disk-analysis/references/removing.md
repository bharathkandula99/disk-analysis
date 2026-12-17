# Removing things

The person picks, sees exactly what will go, and says yes. Then you remove it with
`scripts/safe_delete.sh`, which refuses anything that isn't a known disposable item.

Each question must tell the person something new. Asking "are you sure?" three times only teaches
people to say yes three times.

## 1. They choose

They pick numbers from the report ("2, 4 and 7"). That isn't a yes yet: so far they've only seen
short names.

## 2. Show the exact list and ask

Check every path behind those numbers in one go. This removes nothing:

```bash
bash <base>/scripts/safe_delete.sh --check "<path 1>" "<path 2>"
```

Each path comes back as `ALLOWED delete` (can be rebuilt, so it's deleted for good), `ALLOWED
trash` (can't be rebuilt, so it goes to the Trash) or `REFUSED` with the reason. Then show this and
wait for the answer:

```
This is what I'd remove:

| # | What | Frees | What happens |
|---|---|---|---|
| 4 | Gradle build cache | 7.8 GB | Deleted. Next builds are slower |
| 7 | Comet's data | 1.6 GB | Moved to the Trash |

I can't remove Brave's update files, because Brave is open. Quit it and tell me.
There's no backup, so deleted things can't be brought back.

Shall I remove these? Say yes, or tell me what to leave out.
```

- Put the exact folders under the table. With more than 10, give the number and offer the list.
- Only a clear yes after this list counts. It covers these items and nothing else. "Delete 2 and 4"
  before the list was shown isn't a yes to the list, even with "don't ask me again".
- If sizes or items changed since the report, say so.

## 3. One more question for 🔴 items

For every 🔴 item, ask one real question about what could be lost, in the person's words, and wait:
- App data: "Comet was a browser. Its folder can hold your bookmarks and saved passwords. Do you
  still need any of that?"
- An emulator: "This virtual phone's apps and data go with it. Are you done with it?"
- An Android image: "You'd have to download it again if you need that Android version. OK?"
- Downloads: "Is this zip saved anywhere else?"

Ask them together in one message, one line per item. If the person isn't sure, leave the item.
🟢 and 🟡 items don't need this step.

## 4. Remove, one path at a time

Copy the `command:` line that `--check` printed for that path. Don't build it yourself: the code in
it belongs to that folder and that day. One command per path, no loops and no wildcards.

- `DELETED` or `TRASHED`: go on.
- `IN USE` or "is open": ask the person to quit that app, or to let its update finish. Then check
  again. Don't quit it for them.
- Any other `REFUSED`: stop for that item. Don't use `rm`, `mv`, `find -delete` or another tool to
  get around it. Say why, and use the table below.
- `FAILED`: say so plainly and stop.

**If they'd rather run it themselves,** give them the same `command:` line. It does the same checks.
Never write an `rm` command for them: one wrong character deletes the wrong thing for good.

## 5. Afterwards

- Measure free space again (`diskutil info / | grep "Container Free Space"`) and say before and
  after in one line.
- If something went to the Trash, say that its space comes back only when they empty it, and that
  they should use the Mac normally for a few days first. You never empty the Trash. If Xcode is in
  the Trash and iPhone simulators are still there, the simulators come first.
- Everything removed is listed in `~/.disk-analysis/removed.log`.

## 6. What the person does by hand

| Item | How |
|---|---|
| Photos, phone backups, Messages, Mail, chat media, games, virtual machines | The app's own setting (see explanations.md) |
| Documents, recordings, project folders | Finder, after checking there's another copy |
| Apps | Finder: drag to the Trash |
| Browser caches | The browser's Clear browsing data setting |
| `code_sign_clone` copies | Quit and reopen the app |
| iPhone simulators and their iOS versions | Xcode > Settings > Components for iOS versions, Window > Devices and Simulators for devices. If Xcode is in the Trash, put it back first, remove them, then delete Xcode. If Xcode is gone, it must be reinstalled first |
| App data the script refused | Finder, after looking inside |
| Git worktrees | See below |

In Finder: press Cmd+Shift+G, paste the full path, press Return, check the name, move it to the
Trash.

## 7. Git worktrees

`git worktree remove` deletes git-ignored files (`.env`, signing keys, `local.properties`) without
a warning, even without `--force`. So you don't run it. Before giving the command:
1. Scan it again: `bash <base>/scripts/repo_scan.sh "<worktree path>"`.
2. CLEAN: the person can run `git -C "<main repo>" worktree remove "<worktree path>"`.
3. LOCAL-FILES and no other status: list the ignored items that aren't build output
   (`git -C "<worktree path>" status --porcelain --ignored`, lines starting `!!`) and ask the
   person to copy them somewhere safe first. These often hold passwords, so not to a shared or
   synced folder. If the scan mentions edits git was told to hide, name those files too.
4. Any other status: don't suggest removing it. Say what would be lost.
