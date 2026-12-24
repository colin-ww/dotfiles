#!/bin/bash

# see: https://claude.ai/chat/1540efcf-491e-4344-b536-f47f11156400

# Cloud env "Colin1 - R, full internet".
# SOURCE OF TRUTH: this file + config/ (apt, cran, cran-archive, github, pypi,
# custom, user-claude.md, Renviron, Rprofile = link to me/.Rprofile/zone.Rprofile). The cloud env's "Setup script" field only
# downloads + runs it (bootstrap in README.md). After editing this file or
# config/ and merging to main, bump the version date in the env's field: the
# env cache only rebuilds when that field's text changes (or after ~7 days).

# time takes to run:
#   2026.10.16: 0m47 - first draft
#   2026.11.07: 0m42 - 31 extras (live env log)
#   2026.12.05: 1m56 - ~170 extras + duckdb, quarto, micromamba (live env log)
#   2026.12.07: 2m18 - same (live env log, issue #18)
#   2026.12.19: 2m36 - + more PyPI pkgs, azcopy (live env log; PyPI step 55 s with pip -> uv)
#   2026.12.23: 2m49 - + survey pkgs, datar; PyPI pkgs install again (live env log, 0 WARNs)

# ============================================================================
# Claude Code cloud env: R + tidyverse-style stack
#
# WHY: Each cloud session is a fresh Ubuntu VM with no R. This script runs
# once, Anthropic snapshots the disk, and later sessions start with
# everything already installed (no waiting, no Claude installing things).
#
# CACHE RULES (from the docs):
#   - Snapshot only if the whole script finishes in ~5 min. Over that, it
#     reruns every session. Expected runtime here: ~2-4 min (rough guess).
#   - Rebuilds when you edit this script, change network settings, or ~7 days.
#   - Packages Claude installs mid-session are NOT kept. Add them here.
#
# NEEDS: Network access = Full (CRAN + Posit aren't on the Trusted list).
#
# FAILURE POLICY:
#   - Core (R itself, tidyverse): fail loudly with exit 1. The session won't
#     start, so you notice, and a broken setup doesn't get cached for 7 days.
#   - Extras: soft fail, logged as "WARN:", the session still starts. A
#     failed setup = a session with NO R at all, so one flaky extra pkg
#     shouldn't cost you everything.
#   - STRICT=1 (CI sets it): any WARN makes the script exit 1 at the end, so
#     problems turn CI red before they reach main. Soft in sessions, strict in CI.
#
# LOG: everything goes to /var/log/cc-setup.log. Ask Claude to read it if
# something seems off. Or see it yourself: in the web app (desktop browser),
# a session's "5 commands run" expands to this output (issue #18).
# ============================================================================

exec > >(tee -a /var/log/cc-setup.log) 2>&1
echo "=== setup start: $(date) ==="

export DEBIAN_FRONTEND=noninteractive  # stop apt from asking questions

# Downloads retry + time out instead of hanging silently. 2026-11-17: CI sat
# 4 min with zero output right after "Config dir" (curl/apt have no timeout by
# default, apt -qq prints nothing while downloading) and got killed.
CURL=(curl -fsSL --retry 3 --connect-timeout 20 --max-time 300)
APT_NET=(-o Acquire::Retries=3 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30)
# Elapsed time per step, so a slow/stuck step shows in the log.
step() { echo "--- $* (${SECONDS}s)"; }

# Ubuntu codename (docs say 24.04 = "noble"). Read it rather than hardcode,
# so this keeps working if Anthropic upgrades the base image.
. /etc/os-release
CODENAME="${VERSION_CODENAME:-noble}"
echo "Ubuntu codename: $CODENAME"

# Config (pkg lists + CLAUDE.md) lives in config/ next to this script.
# CFG_DIR set (CI, local test) = use that dir. Else download from main.
CFG_BASE="https://raw.githubusercontent.com/colin-ww/dotfiles/main/claude-code/cloud/colin1/config"
CFG_FILES="apt cran cran-archive github pypi custom user-claude.md Renviron"
if [ -z "${CFG_DIR:-}" ]; then
  CFG_DIR="$(mktemp -d)"
  for f in $CFG_FILES; do
    "${CURL[@]}" "$CFG_BASE/$f" -o "$CFG_DIR/$f" || { echo "FAIL: download $f"; exit 1; }
  done
  # config/Rprofile is only a link (raw.githubusercontent serves a link as its target's path,
  # not its text), so fetch the real file: me/.Rprofile/zone.Rprofile, shared with the Zone (hand-copied).
  "${CURL[@]}" "https://raw.githubusercontent.com/colin-ww/dotfiles/main/me/.Rprofile/zone.Rprofile" \
    -o "$CFG_DIR/Rprofile" || { echo "FAIL: download zone.Rprofile"; exit 1; }
fi
echo "Config dir: $CFG_DIR"
# One word per line, "#" comments stripped.
words() { sed 's/#.*//' "$1" | tr -s ' \t' '\n' | grep . || true; }
# Soft failure: log it, count it (STRICT=1 turns any into exit 1 at the end).
SOFT_FAILS=0
warn() { echo "WARN: $*"; SOFT_FAILS=$((SOFT_FAILS + 1)); }

# ----------------------------------------------------------------------------
# STEP 1: Add CRAN's own Ubuntu repo  (~5 s)
# WHY: Ubuntu's built-in R is older (4.3 on noble). CRAN's repo has current
#      R, which matters because Posit's prebuilt binaries (step 3) target
#      current R versions.
# WATCH OUT: don't apt-install Ubuntu's r-cran-* packages alongside this.
#      They're built for Ubuntu's older R and can clash with Posit packages.
# ----------------------------------------------------------------------------
step "1: CRAN apt repo"
"${CURL[@]}" https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc \
  > /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc || { echo "FAIL: CRAN key"; exit 1; }
echo "deb https://cloud.r-project.org/bin/linux/ubuntu ${CODENAME}-cran40/" \
  > /etc/apt/sources.list.d/cran-r.list

# ----------------------------------------------------------------------------
# STEP 2: Install R + system libraries  (~1-1.5 min)
# Package list + why each system lib is there: config/apt
# WATCH OUT: if a package later says "cannot open shared object libXYZ.so",
#   a system lib is missing. Add its -dev package to config/apt.
# ----------------------------------------------------------------------------
step "2: apt update + install"
apt-get update -q "${APT_NET[@]}" || { echo "FAIL: apt update"; exit 1; }
mapfile -t APT_PKGS < <(words "$CFG_DIR/apt")
apt-get install -y -q --no-install-recommends "${APT_NET[@]}" "${APT_PKGS[@]}" \
  || { echo "FAIL: R install"; exit 1; }

# ----------------------------------------------------------------------------
# STEP 3: Point R at Posit Package Manager binaries  (instant)
# WHY: Plain CRAN gives Linux *source* code, so tidyverse would compile for
#      10-20+ min (blowing the 5-min cache limit). Posit serves prebuilt
#      Linux binaries of current CRAN, so installs take seconds per package.
# HTTPUserAgent: Posit decides binary vs source based on this header.
#      Without it you may silently get source again (= slow).
# Ncpus = 4: VM has 4 vCPUs; parallel builds if anything does compile.
# timeout = 600: R's default download timeout is 60 s, which can kill big
#      binaries (arrow, duckdb are tens of MB).
# Written to Rprofile.site, so it applies to EVERY R session later,
#      including when Claude runs Rscript mid-session.
# ----------------------------------------------------------------------------
cat >> "$(R RHOME)/etc/Rprofile.site" <<EOF
options(
  repos = c(CRAN = "https://packagemanager.posit.co/cran/__linux__/${CODENAME}/latest"),
  HTTPUserAgent = sprintf("R/%s R (%s)", getRversion(),
    paste(getRversion(), R.version["platform"], R.version["arch"], R.version["os"])),
  Ncpus = 4,
  timeout = 600
)
EOF
# UTF-8: the VM has no LANG, so R ran in the "C" locale: nchar("é") = 2,
#   toupper("é") = "é", regex "." doesn't match é, prints "Qu\303\251bec".
#   Bad for French data. C.UTF-8 is built into Ubuntu (no locales pkg needed).
#   ${LANG-...} = only if LANG isn't already set (R expands it, not bash).
echo 'LANG=${LANG-C.UTF-8}' >> "$(R RHOME)/etc/Renviron.site"

# ----------------------------------------------------------------------------
# STEP 3b: Bring what's already installed up to CRAN, BEFORE adding new pkgs.
#   Soft fail. (~3 s fresh)
# WHY: install.packages() installs MISSING deps but never upgrades an old one,
#   even when a new pkg needs a newer version (">= x.y") -> that pkg won't load.
#   Fresh build: only R's bundled "recommended" pkgs (Matrix, MASS, cluster...)
#   exist yet. They come from the r-recommended deb, which lags CRAN (apt can't
#   give newer), so update them from CRAN. Re-running setup in an old
#   container: also stale pkgs from last time (2026-11-23: shiny 1.14 stayed
#   while CRAN shiny 1.15 had added a new dep, watcher).
# ----------------------------------------------------------------------------
step "3b: update.packages"
Rscript -e 'update.packages(ask = FALSE, checkBuilt = TRUE)' || warn "update.packages failed"

# ----------------------------------------------------------------------------
# STEP 4a: Core R packages  (~1-1.5 min)
# tidyverse already includes dplyr, dbplyr, tidyr, purrr, readr, haven (SAS
# files), lubridate, stringr, forcats, ggplot2, DBI (via dbplyr), etc.
# Hard requirement: if it fails, stop.
# ----------------------------------------------------------------------------
step "4a: tidyverse"
Rscript -e 'install.packages("tidyverse")' || { echo "FAIL: tidyverse"; exit 1; }

# ----------------------------------------------------------------------------
# STEP 4b: Extra R packages  (~0.5-1 min). EDIT FREELY.
# Soft fail: a failure is logged but the session still starts.
# Biggest downloads: arrow, duckdb. Drop them if runtime creeps toward 5 min.
# List + notes on what is covered/left out: config/cran
# ----------------------------------------------------------------------------
step "4b: extra R pkgs"
Rscript -e '
pkgs <- scan(commandArgs(TRUE)[1], what = "", comment.char = "#", quiet = TRUE)
install.packages(pkgs)
missing <- setdiff(pkgs, rownames(installed.packages()))
if (length(missing)) { message("EXTRAS FAILED: ", paste(missing, collapse = ", ")); quit(status = 1) }
' "$CFG_DIR/cran" || warn "extra R pkgs failed to install (EXTRAS FAILED above)"

# ----------------------------------------------------------------------------
# STEP 4c: R packages archived on CRAN  (~2 s). Soft fail.
# WHY: CRAN archives pkgs whose maintainers don't fix check issues (epitools,
#   2026-11-30). Posit's "latest" then drops them, so install.packages() says
#   "not available". They still install from CRAN's Archive, pinned to the last
#   version: remotes::install_version(). List: config/cran-archive ("pkg version").
#   remotes comes from config/cran (step 4b). Only pure-R/light pkgs here:
#   archived ones compile from source (no PPM binary), and their deps must be
#   current CRAN pkgs.
# Drop a line once the pkg is back on CRAN (then add it to config/cran).
# ----------------------------------------------------------------------------
step "4c: archived R pkgs"
Rscript -e '
x <- read.table(commandArgs(TRUE)[1], comment.char = "#", col.names = c("pkg", "version"), colClasses = "character")
for (i in seq_len(nrow(x)))
  try(remotes::install_version(x$pkg[i], x$version[i], repos = "https://cloud.r-project.org", upgrade = "never"))
missing <- setdiff(x$pkg, rownames(installed.packages()))
if (length(missing)) { message("ARCHIVED FAILED: ", paste(missing, collapse = ", ")); quit(status = 1) }
' "$CFG_DIR/cran-archive" || warn "archived R pkgs failed to install (ARCHIVED FAILED above)"

# ----------------------------------------------------------------------------
# STEP 4d: R packages from GitHub  (~10 s). Soft fail.
# List: config/github, "owner/repo" or "owner/repo/subdir" (pkg in a subfolder).
# HOW: plain `git clone`, then CRAN deps via install.packages(), then
#   install the clone. NOT remotes::install_github()/install_git(): both call
#   the GitHub API, which cloud sessions block for repos not attached to the
#   session (403, tested 2026-12-04); git clone of public repos works.
# WATCH OUT: a pkg's `Remotes:` (deps only on GitHub) are NOT followed: list
#   them in config/github ABOVE the pkg (check.sh checks this).
# ----------------------------------------------------------------------------
step "4d: GitHub R pkgs"
Rscript -e '
failed <- character()
for (r in scan(commandArgs(TRUE)[1], what = "", comment.char = "#", quiet = TRUE)) {
  ok <- tryCatch({
    p <- strsplit(r, "/")[[1]]
    dir <- tempfile("gh-")
    stopifnot(system2("git", c("clone", "-q", "--depth", "1", paste0("https://github.com/", p[1], "/", p[2]), dir)) == 0)
    dir <- paste(c(dir, p[-(1:2)]), collapse = "/")  # + subdir, if any
    install.packages(setdiff(remotes::local_package_deps(dir), rownames(installed.packages())))  # Depends/Imports/LinkingTo
    install.packages(dir, repos = NULL, type = "source")
    read.dcf(file.path(dir, "DESCRIPTION"), "Package")[[1]] %in% rownames(installed.packages())
  }, error = \(e) { message(r, ": ", conditionMessage(e)); FALSE })
  if (!ok) failed <- c(failed, r)
}
if (length(failed)) { message("GITHUB FAILED: ", paste(failed, collapse = ", ")); quit(status = 1) }
' "$CFG_DIR/github" || warn "GitHub R pkgs failed to install (GITHUB FAILED above)"

# ----------------------------------------------------------------------------
# STEP 4e: Python packages from PyPI  (~10 s). Soft fail.
# List: config/pypi. Into $PYTHON, default `python3`: on the cloud image that's
#   its own 3.13 in /usr/local, NOT Ubuntu's. CI sets PYTHON to a 3.13 too (the
#   runners' Ubuntu python3 differs: 26.04's is 3.14, and banff's pyarrow<19 has
#   no 3.14 wheels; found 2026-12-04). --break-system-packages: some Pythons
#   refuse system-wide pip installs otherwise (PEP 668). Fine on a throwaway VM.
# uv, not pip: same job, but downloads + unpacks pkgs in parallel (pip: one at
#   a time). Tested 2026-12-20, whole list, cold cache: pip 25 s, uv 7 s
#   (setup log 2026-12-19: step 55 s, incl. the old slow check, see below).
#   `uv pip install` = uv's pip-style command for an existing Python; `uv add`/
#   `uv sync` are for projects (pyproject.toml + .venv), not this. --no-cache: keep no download cache
#   in the snapshot (pip left ~250 MB in ~/.cache/pip), costs no time.
#   uv: the cloud image has it (~/.local/bin, not always on PATH); else
#   (CI: root via sudo) pip-install it into $PYTHON first (~2 s).
#   2026-12-20 to 23: cloud got NO PyPI pkgs (28 WARNs), CI green: CI passes
#   PYTHON as a full path, the cloud used the bare `python3` default.
# ----------------------------------------------------------------------------
step "4e: PyPI pkgs"
mapfile -t PYPI_PKGS < <(words "$CFG_DIR/pypi")
if [ "${#PYPI_PKGS[@]}" -gt 0 ]; then
  PYTHON="$(command -v "${PYTHON:-python3}")"  # full path: uv reads a bare `python3` as "any Python 3 venv" and fails
  echo "Python: $PYTHON ($("$PYTHON" --version 2>&1))"
  if command -v uv >/dev/null; then UV=(uv)
  elif [ -x ~/.local/bin/uv ]; then UV=(~/.local/bin/uv)
  else
    "$PYTHON" -m pip install -q --root-user-action=ignore --break-system-packages uv || warn "pip install uv failed"
    UV=("$PYTHON" -m uv)
  fi
  echo "uv: $("${UV[@]}" --version 2>&1)"
  "${UV[@]}" pip install --python "$PYTHON" --break-system-packages --no-cache "${PYPI_PKGS[@]}" \
    || warn "uv pip install failed"
  PYPI_NAMES=("${PYPI_PKGS[@]%%\[*}")  # pkg[extra,...] -> pkg
  # All pkgs in one Python: `pip show` once per pkg took ~45 s (~1.3 s each, 2026-12-23), this 0.1 s
  MISSING="$("$PYTHON" - "${PYPI_NAMES[@]}" <<'PY'
import importlib.metadata as md, sys
for p in sys.argv[1:]:
    try: md.version(p)
    except md.PackageNotFoundError: print(p)
PY
  )" || warn "check of PyPI pkgs failed"
  for p in $MISSING; do warn "PyPI pkg $p not installed"; done
  # Programs a pkg puts in bin/ must be executable. data-dict-yaml 0.0.3's
  # wheel lacks the zip file-type bits pip checks, so pip drops its exec bit
  # (found 2026-12-04, pip 24 + 26): set it on every pkg's bin/ files.
  "$PYTHON" - "${PYPI_NAMES[@]}" <<'PY' || warn "chmod of PyPI programs failed"
import importlib.metadata as md, os, sys
for p in sys.argv[1:]:
    try: files = md.distribution(p).files or []
    except md.PackageNotFoundError: continue  # warned above
    for f in files:
        if len(f.parts) > 1 and f.parts[-2] == "bin":
            path = f.locate(); os.chmod(path, os.stat(path).st_mode | 0o755); print("exec:", path.resolve())
PY
fi

# ----------------------------------------------------------------------------
# STEP 5: Custom installs (not apt/CRAN/GitHub/PyPI). Soft fail.
# config/custom lists which to run, one name per line; each name runs the
# function install_<name> below ("-" -> "_"). Comment a name out = skip it.
# New one: write an install_<name> function here + add the name to config/custom.
# ----------------------------------------------------------------------------

# duckdb-cli  (~5 s, 24 MB)
# Same DuckDB version as the engine inside the R duckdb pkg, so a .duckdb file
# written by one opens in the other. Not in Ubuntu's apt: official download
# (same URL as DuckDB's install script; v2+ ships a .tar.gz, v1 was .gz).
# ~/.duckdb: R duckdb 2.x otherwise keeps extensions in a temp dir (re-downloaded
#   every session) and prints a notice on every connect. With it, R and the
#   CLI share one home (same version -> same extensions).
install_duckdb_cli() {
  local v arch
  mkdir -p ~/.duckdb
  v="$(Rscript -e 'con <- DBI::dbConnect(duckdb::duckdb()); cat(DBI::dbGetQuery(con, "select version() v")$v); DBI::dbDisconnect(con)' 2>/dev/null)"
  case "$(uname -m)" in aarch64|arm64) arch=arm64 ;; *) arch=amd64 ;; esac
  [ -n "$v" ] || { echo "no R duckdb engine version"; return 1; }
  "${CURL[@]}" "https://install.duckdb.org/${v}/duckdb-cli-linux-${arch}.tar.gz" \
    | tar -xzf - -C /usr/local/bin duckdb \
  && [ "$(duckdb --version | grep -oE '^v[0-9.]+')" = "$v" ] \
  && echo "duckdb CLI $v OK (same as R duckdb engine)"
}

# oracle-instant-client (Basic Lite)  (~8 s, 76 MB download, 171 MB on disk)
# OFF for now: to turn on, uncomment it in config/custom AND libaio1t64 in config/apt.
# WHY: ROracle loads without it, but dbDriver("Oracle")/dbConnect() need
#   libclntsh.so. StatCan DBs aren't reachable from here either way; with it,
#   ROracle code fails at connect (ORA-12262), not at driver load.
#   Tested 2026-11-22: dbDriver("Oracle") OK, connect -> ORA-12262 (expected).
# WATCH OUT: noble renamed libaio.so.1 -> libaio.so.1t64, so symlink the old
#   name. URL = Oracle's unpinned "latest" (no login), x64 only (ARM: -arm64).
#   Needs unzip: on the cloud image + GH runner already, so not in apt list.
install_oracle_instant_client() {
  local zip dir rc
  zip="$(mktemp --suffix=.zip)"
  "${CURL[@]}" -o "$zip" \
    https://download.oracle.com/otn_software/linux/instantclient/instantclient-basiclite-linuxx64.zip \
  && mkdir -p /opt/oracle && unzip -qo "$zip" -d /opt/oracle \
  && dir="$(ls -d /opt/oracle/instantclient_* | sort -V | tail -1)" \
  && ln -sf /usr/lib/x86_64-linux-gnu/libaio.so.1t64 /usr/lib/x86_64-linux-gnu/libaio.so.1 \
  && echo "$dir" > /etc/ld.so.conf.d/oracle-instantclient.conf && ldconfig \
  && Rscript -e 'invisible(ROracle::Oracle())' \
  && echo "Oracle Instant Client OK ($dir)"
  rc=$?; rm -f "$zip"; return "$rc"
}

# quarto  (~15 s, 141 MB .deb, 420 MB in /opt/quarto)
# WHY: the quarto R pkg (config/cran) is only a wrapper: quarto_render()
#   and `quarto render` need the CLI. Not in apt: official .deb, latest stable
#   per quarto.org's download manifest (the one its download page uses).
#   Bundles its own pandoc, deno, typst, dart-sass. jq: config/apt.
# Tested 2026-11-24: 1.11.9; a .qmd with an R chunk (dplyr) renders to html.
install_quarto() {
  local deb url rc
  deb="$(mktemp --suffix=.deb)"
  chmod 644 "$deb"  # apt reads it as user _apt
  url="$("${CURL[@]}" https://quarto.org/docs/download/_download.json \
    | jq -r --arg a "$(dpkg --print-architecture)" \
        '.assets[] | select(.name | endswith("linux-" + $a + ".deb")) | .download_url')" \
  && [ -n "$url" ] \
  && "${CURL[@]}" -o "$deb" "$url" \
  && apt-get install -y -q --no-install-recommends "${APT_NET[@]}" "$deb" \
  && echo "quarto CLI $(quarto --version) OK"
  rc=$?; rm -f "$deb"; return "$rc"
}

# micromamba  (~3 s, 19 MB)
# WHY: a conda-forge client, same commands as the Zone's `mamba`. Used to check
#   what a conda package really ships (e.g. which .so version), or to try a
#   conda-only tool. Not used by R here: R and its pkgs stay on CRAN/PPM.
#   Single static binary (no shell init needed); conda-forge set as the only channel.
install_micromamba() {
  local arch
  case "$(uname -m)" in aarch64|arm64) arch=linux-aarch64 ;; *) arch=linux-64 ;; esac
  "${CURL[@]}" -o /usr/local/bin/micromamba \
    "https://github.com/mamba-org/micromamba-releases/releases/latest/download/micromamba-${arch}" \
  && chmod 755 /usr/local/bin/micromamba \
  && printf 'channels:\n  - conda-forge\nchannel_priority: strict\n' > ~/.mambarc \
  && echo "micromamba $(micromamba --version) OK"
}

# azcopy  (~2 s, 15 MB)
# WHY: Azure blob copy CLI (Go binary, not on PyPI). Official Microsoft
#   download, single static binary inside a tar.gz (dir name has the version).
install_azcopy() {
  local suffix=""
  case "$(uname -m)" in aarch64|arm64) suffix="-arm64" ;; esac
  "${CURL[@]}" "https://aka.ms/downloadazcopy-v10-linux${suffix}" \
    | tar -xzf - -C /usr/local/bin --strip-components=1 --wildcards '*/azcopy' \
  && chmod 755 /usr/local/bin/azcopy \
  && echo "azcopy $(azcopy --version) OK"
}

for c in $(words "$CFG_DIR/custom"); do
  fn="install_${c//-/_}"
  step "5: custom: $c"
  if declare -F "$fn" >/dev/null; then "$fn" || warn "$c install failed"
  else warn "custom: no function $fn in setup.sh"; fi
done

# ----------------------------------------------------------------------------
# STEP 6: Tell Claude what's set up  (instant)
# ~/.claude/CLAUDE.md is loaded as personal instructions in EVERY cloud
# session, whatever repo. Stops Claude reinstalling R or compiling things.
# It combines with any repo CLAUDE.md, it doesn't replace it.
# ----------------------------------------------------------------------------
install -D -m 644 "$CFG_DIR/user-claude.md" ~/.claude/CLAUDE.md

# ----------------------------------------------------------------------------
# STEP 6b: Our own R options  (instant)
# config/Rprofile (= me/.Rprofile/zone.Rprofile, same file the Zone uses) and
# config/Renviron -> appended to Rprofile.site / Renviron.site, so every R
# session gets them (Rscript too).
# Rprofile: only the part ABOVE the line "# ---- Zone only". Below it = Zone-only lines.
# Last on purpose: the profile turns on extra warnings (warnPartialMatch*). Every
#   Rscript call above (install.packages, update.packages, loading ~530 pkgs)
#   would run with them, and other people's pkg code that relies on x$partial
#   matching would flood the setup log with warnings that aren't ours to fix
#   (and a future options(warn = 2) would turn them into failed installs).
# ----------------------------------------------------------------------------
sed '/^# ---- Zone only/,$d' "$CFG_DIR/Rprofile" >> "$(R RHOME)/etc/Rprofile.site"
cat "$CFG_DIR/Renviron" >> "$(R RHOME)/etc/Renviron.site"

# ----------------------------------------------------------------------------
# STEP 7: Self-check  (~5 s)
# Fails setup (= no broken snapshot cached) if R can't load tidyverse.
# ----------------------------------------------------------------------------
Rscript -e 'suppressMessages(library(tidyverse)); cat("R", as.character(getRversion()), "OK\n")' \
  || { echo "FAIL: self-check"; exit 1; }
Rscript -e 'x <- "Québec"; stopifnot(l10n_info()[["UTF-8"]], nchar(x) == 6, toupper(x) == "QUÉBEC")' \
  || warn "R isn't in a UTF-8 locale (accents break)"

echo "=== setup done: $(date), took ${SECONDS}s, $SOFT_FAILS warning(s) ==="
# Snapshot is only cached if the whole script finishes in ~5 min.
[ "$SECONDS" -le 240 ] || warn "setup took over 4 min, close to the ~5 min cache limit"
if [ "${STRICT:-0}" = 1 ] && [ "$SOFT_FAILS" -gt 0 ]; then
  echo "STRICT: $SOFT_FAILS warning(s) -> exit 1"; exit 1
fi
exit 0
