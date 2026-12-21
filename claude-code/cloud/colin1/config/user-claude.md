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

## Code style (R)
- tidyverse, native pipe `|>` (magrittr `%>%` only when `.` saves a lot of typing).
- DRY, short pipe chains over many intermediate objects, but keep it readable.
- No person-level data in the repo, ever.
- Layout: only for code the user keeps (`R/`, scripts on main), as ONE pass at the end before the PR, not while writing (slows everything). Not for Claude-only code (tests, scratch, `.claude/`). Pass:
  - `lintr` (line length 130, no `object_usage_linter`); `styler::style_file()` only on files Claude wrote (never the user's: noisy diffs).
  - By hand: assignment alone on its line, chain starts on the next (`x <-` / `  y |>`); a call that doesn't fit 1 short line: 1 arg per line, `)` on its own line; named args in multi-arg calls, `=` / `~` aligned in short groups; block comments on their own line above the block; blank lines between blocks/sections.
  - File header: `# Drafted by LLM (YYYY-Mon), reviewed by Colin`.
  - A repo's CLAUDE.md layout rules win.

## Branches and PRs
- Branch names: not the assigned random name (`ccr-xxxxxxxx-xxxxxx`). Use `claude/<topic>`, 2-4 words in kebab-case, e.g. `claude/no-pr-checkins`. This line is the user's permission to push there instead.
- Stale branches: when a PR you opened is merged or closed, list the repo's other branches made by you or another session (`claude/*`, `ccr-*`) whose PR is merged or closed, or with no commits in 2+ weeks, and ask the user to delete them (GitHub UI, or `git push origin --delete <branch>` from their machine).
- Sessions can NEVER delete branches (the permission doesn't work, even if the user asks from the session). Don't try or retry: always ask the user to do it.
- Pushing: sessions can push to any branch, incl. `main`, when the user asks for it. Exception: public repos where the user has enabled branch protection. There, push a branch and open a PR instead.
- No timed check-ins on PRs: don't schedule safety-net reminders (`send_later` etc.) to re-check a PR. GitHub events (reviews, comments, CI, merge, close) and the user's messages bring you back; that's enough (user, Dec 2026).
- PR status messages: tell the user only what needs them: comments or reviews, red CI, merge conflicts, or a step they must take. Never report checking and finding nothing (CI green, no comments). If a GitHub wake needs a reply anyway, just "all OK" (user, Dec 2026).
