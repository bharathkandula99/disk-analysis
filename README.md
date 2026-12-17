# disk-analysis

A Claude Code skill that explains what is filling your Mac's disk, in plain words, and what is
safe to remove.

**It only reports. It never deletes anything.** For each item it tells you how to remove it
yourself.

## What you get

A one-screen report. This is an example:

```
Your Mac is almost full: 24 GB free of 494 GB (95%). Most of it is coding projects and
Android testing tools. About 13 GB can go right now with no risk.

#  What                                  Frees    Safe?
1  Reopen Chrome and Brave               2.9 GB   🟢 Nothing is deleted
2  Installers for apps you have          3.1 GB   🟢 Apps keep working
3  Build files in projects               103 GB   🟡 Rebuilt when needed
4  Android versions no test phone uses    16 GB   🔴 Your call, can reinstall

⚠️ There's no backup, so anything deleted can't be brought back.
```

For developers, it also finds build files, old SDKs and emulators, and checks every git repo for
work that exists only on your Mac: unpushed commits, stashes, and ignored files such as `.env` or
signing keys.

## Install

You need a Mac and [Claude Code](https://claude.com/claude-code). It doesn't work in the claude.ai
website chat, because that can't see your disk.

In Claude Code, type:

```
/plugin marketplace add bharathkandula99/disk-analysis
/plugin install disk-analysis@disk-analysis
```

Or copy the `skills/disk-analysis` folder into `~/.claude/skills/` and restart Claude Code.

## Use

Just ask Claude, for example:
- "My Mac says the disk is almost full. What's taking the space?"
- "Is it safe to delete what's in my Downloads folder?"
- "Check my disk again and tell me what changed."

A full check takes about 5-10 minutes, longer with many coding projects.

To include the Trash, Mail, Messages and iPhone backups, turn on Full Disk Access for the app you
use Claude in (System Settings > Privacy & Security > Full Disk Access), then restart that app.

## Privacy

The scripts run on your Mac and don't upload anything themselves. But Claude has to read their
results to explain them, so those results go to Anthropic (or the provider you use Claude
through), like anything else in a Claude chat.

- **Claude sees:** sizes, dates, and the names of folders, big files, downloads, apps, coding
  projects, git branches, emulators, backup disks and backed-up phones.
- **Claude is told not to open** your documents, photos, messages or emails, and to tell you
  before it looks inside a project.
- Email addresses in names are replaced with "(email hidden)".
- The check also asks Apple whether a macOS update is waiting.
- The only thing it saves is a small list of folder names and sizes in
  `~/.disk-analysis/history/`, so the next check can show what changed. You can delete it any time.

If some names on your Mac are confidential, don't run it there.

## Good to know

- This is an early version, tested so far on one Apple silicon Mac with macOS 27. If something
  looks wrong on yours, please open an issue. Remove private names from anything you paste.
- "Safe" is a careful judgement, not a guarantee. Keep a backup, and use the Trash rather than
  deleting for good.
- "Never deletes" is an instruction Claude follows, and the scripts contain no delete step for
  your files. Claude Code's own permission prompts still apply, so read a command before you
  allow it.

## Tests

`bash tests/run_tests.sh` checks the safety rules in a temporary folder with a fake home. It
doesn't touch your own files.

## Licence

[MIT](LICENSE)
