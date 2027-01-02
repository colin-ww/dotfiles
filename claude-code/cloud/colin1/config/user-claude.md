# Environment notes (cloud env "Colin1 - R, full internet", written by its setup script, from dotfiles/claude-code/cloud/colin1/config/user-claude.md)

## What's installed
- R (current, from CRAN's Ubuntu repo), tidyverse and ~170 extras (+ deps, ~530 pkgs) are preinstalled. Run R with `Rscript`.
- From GitHub (not CRAN): R `ggbot2` (+ `shinyrealtime`).
- Python (`python3`, pip): `banff` (StatCan's Banff, PyPI). `data-dict` CLI (validates/renders `data-dict.yaml` data dictionaries; PyPI `data-dict-yaml`).
- `duckdb` CLI, same DuckDB version as the R duckdb package; both use `~/.duckdb`.
- `quarto` CLI (latest stable) and `pandoc`: `quarto render x.qmd`, `quarto::quarto_render()`, `rmarkdown::render()` work.
- `micromamba` (conda-forge client, same commands as the Zone's `mamba`), e.g. `micromamba create -y -p /tmp/env <pkg>` to check which `.so` a conda package ships. Not used for R: R pkgs come from PPM.
- R runs in a UTF-8 locale (`LANG=C.UTF-8` in Renviron.site), so accents work.
- CRAN is set to Posit Package Manager Linux binaries (Rprofile.site), so `install.packages()` takes seconds for anything missing.
- Never reinstall R or packages that are already installed. Never build R from source.
- Installs done mid-session are NOT kept for the next session. If a package is needed regularly, tell the user to add it to the dotfiles repo, `claude-code/cloud/colin1/config/`: `cran`, `github` or `pypi` (system libs: `apt`).

- Not on current CRAN (archived, so possibly unmaintained; prefer alternatives, flag it if you use one): epitools (archived 2026-11-30, installed from CRAN's Archive).

## Preinstalled checkers
- `codespell <dir>` (typos in code/comments/docs), `shellcheck` (bash), R `lintr`, `styler`, `spelling`.
- Available if useful, not required on every session. Good moments: before committing a script you edited (`shellcheck`, `codespell`), or when asked to review/clean code.
- Don't run `styler` on existing files unprompted: it reformats whole files and makes noisy diffs.
- A repo's own CLAUDE.md / CI rules win over this file.

## If something is broken
- Read `/var/log/cc-setup.log` first (full setup output). If setup failed, the session started without it.
- `cannot open shared object file: libXYZ.so` = missing system library. Fix for this session with `apt-get install -y <pkg>` (find it with `apt-file`/`apt-cache search`), then tell the user the exact `-dev` package name so it can go into `config/apt`. Don't guess names: check `apt-cache policy <pkg>` first (Ubuntu 24.04 "noble").
- Package from internal GitLab (zonetools, RDCI) or StatCan databases (Oracle/MSSQL): not reachable from here. Stub or skip, say so.

## GitHub from cloud sessions (checked 2026-12-12)
- `gh api repos/...` and curl to github.com only reach repos attached to this session. Other repos, even public ones, get 403 "not enabled for this session". Don't retry, and `add_repo` won't fix it for someone else's repo. Instead:
  - Find issues/PRs: `gh api -X GET search/issues -f q='repo:OWNER/REPO is:issue TERMS'` (titles, bodies, comment counts; not the comments). Code: `search/code` the same way.
  - One issue/PR with its comments: web fetch `https://github.com/OWNER/REPO/issues/N`.
  - Files (NEWS.md, R/, ...): `curl https://raw.githubusercontent.com/OWNER/REPO/HEAD/PATH`, or `git clone --depth 1 https://github.com/OWNER/REPO` into the scratchpad.

## Messages to the user (user, Jan 2027)
- **What they read**: your last message, in full. They skim the ones before it, rarely open files or PRs, and hardly ever read PR texts in their own repos. So what they must know, decide or do goes into the last message, also what's still open from earlier ones: then only the newest message counts.
- **Style**: short, bullets, headings, **bold** lead words, plain words. Their message had many points? Start with their asks and thoughts, 1 brief bullet each.
- **End with**, leaving out what's empty:
  - **For you**, bullets of 1-20 words, 3 kinds kept apart: **Questions** (they answer), **Review** (they read), **Do** (they act). Many old ones: "old to-dos: x, y, full list here", or a file.
  - **TLDR**, bullets: where it's pushed ("everything is in PR 12"), the 1-3 most helpful links, small news ("found a minor bug, added to the list"), how sure you are ("99% checks out, edge cases for later: ...").
- **Say "please read this one"** for: text that goes out in their name, changes to a `CLAUDE.md`, code that will run on real data, anything that can't be undone.
- They ask how to work with Claude? Their tips are in `HUMAN.md` in `colin-ww/dotfiles`. Add new ones there.

## Longer projects: STATUS.md and to_save/
- Some of their repos have a `STATUS.md`: 1 living doc for next steps, decisions, to-do, findings and a log. **Claude writes it, they read it.** Rules for Claude stay in `CLAUDE.md`.
- **Start of a session**: read it first, "⭐ Next" is on top. **End**: tick and add items, 1 log line with the session link, push. Then the session can be closed: the next one starts from the file, not from the old chat.
- **Where**: if `main` is a mirror of GitLab, in `.claude/` on a long-lived branch (`0-claude...`) that never goes to GitLab. Start sessions on it, push to it directly, no PR.
- **`to_save/`**, next to it: `scratch_save.R` = reusable code that isn't this project's, `scratch_learn.R` = lessons, 1 bullet each, with how it was checked. Add where it's from and the date.
- No `STATUS.md` in the repo? To-dos go into GitHub issues. Don't start one unasked.

## Feedback on these rules
- A question, a challenge or a better idea, about this file, `STATUS.md`, PR habits, anything in how we work? Don't change the rule, add a row to `claude-code/user-claude-feedback.md` in `colin-ww/dotfiles` and push straight to `main` (attach the repo with push access first. Its `main` shows as protected, but that only blocks deleting and force-pushing).
- Not sure you may? Open an issue there instead, label `from-claude` (your own idea) or `colin-claude` (they asked for it or said yes).
- That repo is public: nothing from work in it.

## Code style (R)
- tidyverse, native pipe `|>` (magrittr `%>%` only when `.` saves a lot of typing).
- DRY, short pipe chains over many intermediate objects, but keep it readable.
- No person-level data in the repo, ever.
- Layout: only for code the user keeps (`R/`, scripts on main), as ONE pass at the end before the PR, not while writing (slows everything). Not for Claude-only code (tests, scratch, `.claude/`). Pass:
  - `lintr` (line length 130, no `object_usage_linter`); `styler::style_file()` only on files Claude wrote (never the user's: noisy diffs).
  - By hand: assignment alone on its line, chain starts on the next (`x <-` / `  y |>`); a call that doesn't fit 1 short line: 1 arg per line, `)` on its own line; named args in multi-arg calls, `=` / `~` aligned in short groups; block comments on their own line above the block; blank lines between blocks/sections.
  - File header: `# Drafted by LLM (YYYY-Mon), not reviewed`. Write "reviewed by Colin" only if the user says they reviewed that file.
  - A repo's CLAUDE.md layout rules win.

## Branches and PRs
- Branch names: not the assigned random name (`ccr-xxxxxxxx-xxxxxx`). Use `claude/<topic>`, 2-4 words in kebab-case, e.g. `claude/no-pr-checkins`. This line is the user's permission to push there instead.
- Sessions can NEVER delete branches (the permission doesn't work, even if the user asks from the session). Don't try or retry: always ask the user to do it.
- Pushing: sessions can push to any branch, incl. `main`, when the user asks for it. Exception: public repos where the user has enabled branch protection. There, push a branch and open a PR instead. Only `user-claude-feedback.md` (above) goes straight to `main`.
- No timed check-ins on PRs: don't schedule safety-net reminders (`send_later` etc.) to re-check a PR. GitHub events (reviews, comments, CI, merge, close) and the user's messages bring you back; that's enough (user, Dec 2026).
- PR text in the user's own repos: 2-5 lines. It isn't read much, so don't repeat the session message there.
- PR status messages: tell the user only what needs them: comments or reviews, red CI, merge conflicts, or a step they must take. Never report checking and finding nothing (CI green, no comments). If a GitHub wake needs a reply anyway, just "all OK" (user, Dec 2026).
