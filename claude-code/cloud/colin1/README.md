# Colin1 - R, full internet

Setup for the Claude Code cloud env of that name (Network access: Full).

## Folder layout

| Path | What | Edit when |
|---|---|---|
| `setup.sh` | the code: reads `config/` | steps change (rare) |
| `config/apt` | system libs (+ why) | an R pkg says `cannot open shared object libXYZ.so` |
| `config/cran` | extra R pkgs by category (extra to `tidyverse`) | you want a pkg preinstalled |
| `config/cran-archive` | pkgs archived on CRAN, pinned `pkg version`, installed via `remotes::install_version()` | a pkg is archived ("not available for this version of R"); drop the line when it's back on CRAN |
| `config/github` | R pkgs from GitHub, `owner/repo[/subdir]`; a pkg's `Remotes:` go above it | you want a non-CRAN R pkg |
| `config/pypi` | Python pkgs, `uv pip install` into `python3` | you want a Python pkg |
| `config/custom` | other installs (duckdb CLI, quarto, ...): each name runs `install_<name>()` in `setup.sh` | turn one on/off; new one = new function too |
| `config/Renviron` | env vars for every R session (appended to `Renviron.site`); empty for now. Cloud only, NOT the same file as `me/.Renviron/zone.Renviron` (that one has `ZONE_SECRET_KEY_*` + `TZ`, wrong for the cloud) | you want an env var |
| `config/Rprofile` | a link to `me/.Rprofile/zone.Rprofile`: ONE R profile for the Zone (hand-copied) and here. `setup.sh` downloads the real file from main and appends the part above `# ---- Zone only` to `Rprofile.site`. Edit through the link or in `me/`: same file | you want another `options()` line (Zone-only: below the marker) |
| `config/user-claude.md` | becomes `~/.claude/CLAUDE.md` in every cloud session | Claude needs to know something about the env |
| `scripts/pkg-inventory.R` -> `r-installed.csv` | every R pkg the setup installs: tidy-direct / oth-direct / both / indirect. Also loads each one (fails on a missing system lib). CI regenerates + commits it | never by hand: edit `config/` |
| `scripts/py-inventory.py` -> `py-installed.csv` | same for Python: every pkg `config/pypi` brings in, direct / both / indirect (from the installed pkgs' metadata; pkgs the image ships that nothing asked for are left out). Also imports each asked-for one. CI regenerates + commits it | never by hand: edit `config/pypi` |
| `scripts/check.sh` | tests, no R needed: bash syntax, shellcheck, spelling, apt/CRAN/PyPI names exist, GitHub DESCRIPTIONs + `Remotes:` order, `custom` names have a function, every system lib Posit says our R pkgs need is in `config/apt` (or on a `# skip:` line) | - |
| `notes.txt` | old drafts / scratch | whenever |

CI (`.github/workflows/cloud-setup.yml`) runs `check.sh`, then the whole
`setup.sh` on 2 runners, `ubuntu-24.04` (= the cloud's noble) and `ubuntu-latest` (26.04 today), with `STRICT=1` (any `WARN:` = red; in
sessions they're soft so one flaky pkg doesn't cost you R), then loads every R pkg.
CI gives `setup.sh` a Python 3.13 (`PYTHON=`), same as the cloud image's own `python3`
(the runners' Ubuntu `python3` is 3.12 / 3.14).
**Python pkg versions can be older in the cloud than in CI.** The cloud image ships ~75 Python
pkgs, and `uv pip install` keeps one that's already there if it's new enough; CI's Python starts
empty and gets the latest. E.g. 2026-12-24: python-dateutil 2.9.0 (cloud, needs `six`) vs 4.0.0
(CI, doesn't), so `six` is in the cloud but not in `py-installed.csv`. R has step 3b
(`update.packages()`) for this, Python has nothing: `uv --upgrade` could break the image's own
tools. Works in CI but breaks in the cloud? Check this first.
Runs only when something under `colin1/` that can change the env changes
(not this README, `notes.txt`, `config/user-claude.md` or the csv).
Those text files get `.github/workflows/docs.yml` instead: codespell + user-claude.md not empty, in seconds.
Run the quick part locally (as root or with sudo): `bash claude-code/cloud/colin1/scripts/check.sh`.

No build step: `setup.sh` downloads `config/` from main at runtime
(or uses `CFG_DIR=<dir>` if set, which CI does).

## setup.sh

Single source of truth for the cloud env. The env's "Setup script" field
holds only this bootstrap, which downloads + runs setup.sh from main:

    #!/bin/bash
    # v2026-12-04  <- bump after editing setup.sh or config/ (env cache only rebuilds when this text changes, or ~7 days; README etc. don't matter)
    set -euo pipefail
    curl -fsSL https://raw.githubusercontent.com/colin-ww/dotfiles/main/claude-code/cloud/colin1/setup.sh -o /tmp/setup.sh
    bash /tmp/setup.sh

Workflow: edit (branch) -> CI green -> merge to main -> bump the date line in the env field.

## Ideas, not done (yet)

- **Speed-ups, if setup creeps toward the ~5 min cache limit** (2026-12-23: 2m49 in
  the cloud, of which ~45 s was a slow PyPI check, now fixed; R steps ~100 s are the slow part):
  - **Run independent steps at the same time.** One Setup script field, but inside
    setup.sh a block can run in the background: `( ... ) > /tmp/bg.log 2>&1 &`, then
    `wait` + `cat /tmp/bg.log` before step 6. Don't need R: PyPI (step 4e; rpy2 only
    needs R from apt, step 2), quarto, micromamba, azcopy. Needs R: duckdb-cli (reads
    the R duckdb version). Saves ~20-25 s. Costs: interleaved/split log, the 4 vCPUs
    and the network shared. R's own downloads are parallel already (libcurl).
  - **Drop the biggest unused pkgs.** Python: pyarrow 165 MB, polars 164 MB, scipy
    81 MB. R: arrow, duckdb. Only if unused: check with `scan-repo-deps.R`.
  - **r2u** (CRAN as Ubuntu .debs via apt, Dirk Eddelbuettel): reportedly faster than
    PPM for big lists. NOT tested; would replace steps 3-4b, a big change.
  - Done: pip -> `uv pip install` (install 25 s -> 7 s, 2026-12-20); PyPI check in one Python
    instead of `pip show` per pkg (~45 s -> 0.1 s, 2026-12-23).
- **If the cloud env breaks while CI is green: run CI in a bare `ubuntu:24.04`
  container.** CI's runner image and the cloud image are both noble, but each
  has its own pile of preinstalled debs. A system lib that's preinstalled on the
  runner but NOT in the cloud image (and not in `config/apt`) passes CI and
  breaks the cloud env. A bare container has almost nothing, so any lib we rely on
  without listing it turns CI red. Cost: more debs to install (slower), and a
  bootstrap for `curl` + `ca-certificates` before `setup.sh`. In the workflow:
  `full-run:` -> `container: ubuntu:24.04`, drop `sudo`.
- **Weekly scheduled CI run** (`on: schedule: - cron: ...`). CI only runs when
  this folder changes, but CRAN changes daily and the cloud env rebuilds ~weekly
  on whatever CRAN has then. A scheduled run catches a breaking CRAN release
  before a cloud build does.
- **pak instead of install.packages(): tested 2026-11-23, slower here.** Full list
  into an empty library, cold cache, in a cloud session: install.packages()
  1m17, `pak::pkg_install()` 1m51 (2m09 with pak's own sysreqs apt step on).
  pak also leaves a ~600 MB download cache (would need `pak::cache_clean()`).
  Its plus: upgrades deps when a pkg needs a newer version. `update.packages()`
  (step 3b) covers that for us.
- **pak as a fallback only, for pkgs that don't load.** After step 4b, try
  `loadNamespace()` on each pkg in `config/cran`; for any that fails, run
  `pak::pkg_install(p, upgrade = TRUE)` as root with sysreqs ON. pak then
  apt-installs the system libs it knows the pkg needs, and upgrades deps that
  are too old. Then `warn` (STRICT turns CI red, so gaps still get fixed in
  `config/apt`), but cloud sessions heal themselves meanwhile. Cost:
  ~10 s per build for the load loop, even when nothing is broken. Mostly
  covered already: check.sh's sysreqs check (missing libs, before setup) +
  step 3b (old deps). Worth it if a cloud build ever breaks between CI runs.
