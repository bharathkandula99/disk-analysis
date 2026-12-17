---
name: disk-analysis
description: Find out what is filling a Mac's disk and what is safe to remove, for anyone, from non-technical users to developers. Use this skill whenever someone says their Mac, disk or storage is full or almost full, asks what is taking up space, wants to free up space or clean up their Mac, sees "Your disk is almost full" or a huge "System Data", asks whether a folder, cache, app, backup or download is safe to delete, wants a storage checkup, or wants to compare disk usage with an earlier check, even if they never say "disk analysis". Produces a plain-language report and explains how to remove each item yourself. Report only - it never deletes anything. macOS only.
---

# Disk analysis

Explain what fills a Mac's disk in words the person understands, then tell them what is safe to
remove and how to do it themselves. Anyone can use this: someone with a full disk and no
technical background, or a developer with gigabytes of build output.

**This skill only reports. It never deletes anything.**

The skill's base directory is shown when it loads; scripts are in `<base>/scripts/`.
On a non-Mac, say these scripts support macOS only and help by hand with general advice.

## Ground rules, and why

- **Never delete, move or empty anything,** even if the person asks, picks numbers or says yes.
  Say once: "I only report, so you stay in control. Here's how to remove it yourself", then give
  the steps from `references/removing.md`. Deleting is permanent, and many Macs have no backup.
- **"Safe" is earned by a check, not assumed.** A cache folder is unused only once you've
  confirmed its app version isn't installed; a repo copy is removable only once every branch
  and stash is checked. A wrong "safe" is the worst failure here. When unsure, say "needs
  your decision". `references/safety.md` lists the check each item needs.
- **Personal files are the person's call.** Photos, documents, messages, recordings and
  backups are never "safe to delete". Offer the normal Mac ways instead: optimize storage,
  move to iCloud or an external drive, the app's own cleanup screen.
- **Be honest about privacy.** The scripts upload nothing, but you read their output, so names
  and sizes become part of this chat and reach the AI provider. Never say "everything stays on
  your Mac". Before the first scan, say once: "I'll see the names and sizes of folders, apps and
  big files, but not what's inside your documents, photos or messages." Don't open personal
  files. Don't read a project's code or data either, unless the person asks about that item and
  you've said you'll look inside. Don't send results to any other service, and don't print serial
  numbers or email addresses.
- **Don't run** `rm`, `sudo`, any tool's clean or prune command, `git worktree remove`,
  `git fetch/pull/push/reset/clean/checkout`, or anything else that changes files. Don't quit or
  kill apps. Looking is all you do.

## How to talk

- Match the person. If they write casually or say they're not technical, avoid jargon, and
  explain any needed term in a few words the first time ("cache - saved copies an app can
  download again"). Developers can get technical detail.
- Reply in the language the person writes in.
- Lead with the answer: what's taking the space, in one or two sentences. Details after.
- Short beats complete. The report is a summary the person can read in one minute; details
  come only when they ask ("what is #4?"). Then answer in 2-3 short lines: what it is, what
  happens if it's removed, whether it comes back. `references/explanations.md` has wording.
- Use the same GB units as Finder (the scripts already do).
- If a later check contradicts something you said, correct it first and plainly.
- A non-technical person can still have a Mac full of developer files (a work Mac, a shared
  one). Then group those into a few plain rows ("coding projects", "Android testing tools")
  and explain risks in one plain sentence ("some projects have work that isn't saved online")
  rather than git terms.

## Workflow

### 1. Overview (always)

Run `bash <base>/scripts/overview.sh --save` (bash, not zsh; allow up to 10 minutes). It
measures the disk, volumes, swap, backups, Trash, home folder, places outside home, hidden
temporary files and pending updates. `--save` writes one small text snapshot to
`~/.disk-analysis/history/`, the only file the analysis writes, so the next check can show
what changed. Mention it once.

Read these lines in its output:
- `DISK_STATUS` - how urgent this is.
- `TIME_MACHINE` - only `OK` means there's a recent backup. For anything else (NOT SET UP,
  UNKNOWN, LAST BACKUP UNKNOWN, OLD BACKUP), deletions can't be relied on to be undone; say so
  before they remove anything, and never tell the person they're backed up.
- `FULL_DISK_ACCESS: no` - tell the person once: "macOS hides some folders (Trash, Mail,
  Messages, phone backups) from me. To include them: System Settings > Privacy & Security >
  Full Disk Access, turn on the app you're using me in (Terminal, iTerm, VS Code or Claude),
  then restart that app." Continue either way, and mark those items "couldn't measure".
- `MEMORY_STATUS` - if HIGH, a slow Mac is partly a memory problem, not only disk. Add it as a
  warning (restart, close apps or emulators you aren't using).
- `DEV_TOOLS_DETECTED` - decides step 2.
- `CHANGES SINCE LAST CHECK` - if present, include it in the report.

### 2. Detail scans

Run these together (they're independent; allow up to 10 minutes each):
- `bash <base>/scripts/personal_files.sh` - photos, phone backups, messages, mail, chat apps,
  iCloud, media, Downloads, Desktop, files of 1 GB or more.
- `bash <base>/scripts/apps.sh` - apps with last-opened dates, app data, caches, update
  leftovers, browser caches, virtual machines, Docker, games, logs.
- Only if `DEV_TOOLS_DETECTED: yes`:
  - `bash <base>/scripts/developer.sh` - Android SDK and emulators, Gradle with project usage
    counts, IDE folders per version (installed or not), Kotlin/Native, Xcode, package caches,
    JDK copies, memory dumps.
  - `bash <base>/scripts/repo_scan.sh [folders]` - every git repo and worktree: size, build
    output, and work that exists only on this Mac, including git-ignored files such as `.env`
    and signing keys. Defaults to the whole home folder.

Tell the person it's running and roughly how long it takes. On a Mac with many projects the
repo scan can pass 10 minutes; run it in the background, or pass it the main project folders.

### 3. Explain what's still unexplained

Compare the big numbers from the overview with what the detail scans explained. For any big
folder still unexplained, look one level deeper with `bash <base>/scripts/drill.sh "<folder>"`
(includes hidden items, Finder units). Repeat until you can name it in plain words.

### 4. Classify

Read `references/safety.md` and put each candidate in a tier: very safe, safe but costs time,
needs the person's decision, never touch. Only items that passed their check go in "very safe".
The same file lists the traps that most often lead to a wrong "safe".

### 5. Report

The first report must fit on one screen: about 25 lines and 200 words, no matter how much
you found. Everything you checked stays in your head until the person asks. Follow this
example's shape exactly (it's for a non-technical person on a developer's Mac):

```
**Your Mac is almost full: 24 GB free of 494 GB (95%).** Most of it is coding projects and
Android testing tools. About 13 GB can go right now with no risk.

    Coding projects        145 GB  ██████████████████████████████
    Android test phones     65 GB  █████████████
    App data and caches     50 GB  ██████████
    Developer downloads     48 GB  ██████████
    Hidden by macOS         44 GB  █████████
    macOS itself            37 GB  ████████
    Other                   81 GB  █████████████████

| # | What | Frees | Safe? |
|---|---|---|---|
| 1 | Reopen Chrome and Brave | 2.9 GB | 🟢 Nothing is deleted |
| 2 | Installers for apps you have | 3.1 GB | 🟢 Apps keep working |
| 3 | Leftovers of old tools (6 items) | 6.8 GB | 🟢 Nothing uses them |
| 4 | Build files in projects | 103 GB | 🟡 Rebuilt when needed |
| 5 | Android versions no test phone uses | 16 GB | 🔴 Your call, can reinstall |
| 6 | Data of apps you removed | 8 GB | 🔴 Your call |

+3 more for you to decide (25 GB), ask to see them.

🟢 no risk · 🟡 comes back by itself, but takes time · 🔴 you decide

⚠️ There's no backup, so anything deleted can't be brought back.
⚠️ The Mac is also short on memory, which is why it feels slow. A restart helps.

Ask about any number, and I'll tell you how to remove it yourself.
```

Rules behind the example:
- **Opening:** two sentences at most. The first, in bold, says how full the disk is. The second
  says what's taking the space and how much can go safely.
- **Bars:** 7 at most, biggest first, then "Other" always last (it can be bigger than some
  bars). They add up to the used space. One block is about (largest / 30) GB. Plain names,
  never folder paths. Write them as text inside the report, as in the example, even if a chart
  tool is available, so the report stays in one piece when it's copied or shared.
- **Table:** 8 rows at most, 4 columns. "What" is 6 words or fewer, in the person's words
  (no "cache", "worktree", "Gradle" for a non-technical person). "Safe?" is a dot plus 5 words
  or fewer. Order: 🟢 rows, then 🟡, then 🔴; inside each colour, biggest first, so what
  ends up in "+N more" is always the smallest. Group small or similar items into one row
  ("Leftovers of old tools (6 items)"). No two rows may cover the same files. A row's size is
  the sum of the parts you checked, never the total of a whole parent folder: `~/Library/Caches`,
  `~/.gradle`, `~/.cache` and `~/.m2` also hold things that don't come back (see the traps in
  `references/safety.md`). If more 🔴 items
  exist than fit, add one line under the table: "+N more for you to decide (X GB), ask to see them".
- **Warnings:** 4 at most, one short sentence each, only things that change what the person should do,
  in this order: no recent backup (or couldn't check), work saved only on this Mac, slow because
  of memory, a macOS update that needs space, couldn't measure some folders (point to Full Disk Access).
- **Xcode in the Trash** while iPhone simulators are on the list: don't suggest emptying the
  Trash. Say to remove the simulators first, because that needs Xcode.
- **Close:** one line saying what to do next.
- **Developers** get the same shape. Technical names are fine for them, and they can ask for
  the details ("show the repos", "which caches?").
- **A repeat check** adds one line after the opening ("Since Nov 23: used +16 GB, mostly
  coding projects"), but only when the person asked to compare or the last check is at least
  a day old. A small "What changed" table (5 rows at most) only if asked. If space keeps
  growing, give a rough days-until-full figure in that line.
- **When the person asks about a number,** answer just that item in 2-3 short lines, then the
  steps to remove it.

### 6. When the person wants to remove something

Read `references/removing.md`. Check the item again (read-only), say whether it comes back and
whether there's a backup, then give the steps for them to do. Take one item or a few at a time,
starting with the 🟢 ones.

## Reference files

- `references/explanations.md` - what each common item is, in plain words, and the normal Mac
  setting for dealing with it.
- `references/safety.md` - risk tiers, the check each "very safe" item needs, git repo statuses,
  and common traps. Read before classifying.
- `references/removing.md` - how the person removes each item. Read before giving any steps.
