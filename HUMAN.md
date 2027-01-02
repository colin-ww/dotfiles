# HUMAN.md: tips for me

*Drafted by LLM (2027-Jan), not reviewed.* `CLAUDE.md` says how Claude should work. This page is for me: how to get the most out of it with the least reading.

## Reading

- **Newest message, "For you" and TLDR first.** Everything still open is repeated there, so older unread messages don't matter.
- **Progress messages**: skim or skip.
- **Open a file or PR only if** it goes out in my name, changes a `CLAUDE.md`, will run on real data, or can't be undone.
- **README**: its TLDR, when I need the topic. **Results table**: before I quote a number.

## Writing

- Short, lots of questions, typos: all fine.
- **Mark the kind**: `do`, `q` or `fyi`. Otherwise "Checklist?" can mean three things.
- **Say how far**: draft, push or merge. With "PR, merge when done" nothing waits for me.
- **Say "always"** if it's a rule. Then it goes into a `CLAUDE.md`.
- **Answer by number**: "1a 2b, 3 later".
- **New topic? New session.** Say "start a session for this" and the old one stays short.

## Worth asking, sometimes

- **"Are you sure? 0 to 10."** 0 = a shot in the dark, 10 = completely sure. Then: **"What did you not check?"**
- **"Ask me how well I understand it, 0 to 10"**: the topic, the bug, the fix, the tests. Then it explains the low ones again, simpler.

## Keeping track

- **Claude keeps the list, not me.** Unsure? "What's open?"
- **Nothing open? Archive the session.** What's left in the app is what's left to do.
- **What I posted in other projects**, newest activity first: [issues](https://github.com/search?q=author%3Acolin-ww+-user%3Acolin-ww&s=updated&o=desc&type=issues), [PRs](https://github.com/search?q=author%3Acolin-ww+-user%3Acolin-ww&s=updated&o=desc&type=pullrequests). Easier than finding the notification.

## What only I can do

- **Fork**: on GitHub, `github.com/<owner>/<repo>/fork`. Claude can't. Then tell it: "add my fork `fork--xyz`, with push".
- **Post in other people's repos**: Claude gives me a link with everything filled in, I read it and tap the button.
- **Check where a PR goes**: from a fork, GitHub's button aims at the *original* project. The line on top must say my repo if it's only for me.
- **Delete branches**: once per repo, Settings → General → "Automatically delete head branches".
- **New private repo**: ask for it in any session (not tried yet).
- **After a change in [`user-claude.md`](claude-code/cloud/colin1/config/user-claude.md)**: bump the date in the environment's setup script. Otherwise new sessions may get the old rules for up to a week.

## Posting upstream

- **Issue**: read, tap, submit.
- **PR**: read, tap, "Create **draft** pull request". Their tests run, and nobody has to look yet. All green: "Ready for review".
- **They answer**: any session in the same repo of mine can handle it, just paste the link.
- **Merged isn't released**: it helps at work only once it's on CRAN or PyPI.
