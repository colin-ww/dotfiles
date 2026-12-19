#!/bin/bash
# CI / local check for the cloud setup (any Ubuntu; release read from /etc/os-release).
#   bash claude-code/cloud/colin1/scripts/check.sh
# Catches the typos that break the cloud env: bash errors, apt names that don't
# exist (eg libglpk40-dev, 2026-11-13), R pkgs not on CRAN, system libs an R
# pkg needs that config/apt forgot (eg libpoppler-cpp-dev, 2026-11-23), GitHub/PyPI
# names that don't exist, custom installs with no function in setup.sh.
# Needs no R: runs in seconds, before setup.sh.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1  # colin1/
fail=0
bad() { echo "FAIL: $*"; fail=1; }
# A missing tool skips its check locally, but FAILS in CI (GitHub sets CI=true):
# a silently skipped check is how shellcheck slipped past once.
have() {
  command -v "$1" >/dev/null && return 0
  if [ -n "${CI:-}" ]; then bad "$1 not installed (CI must run every check)"; else echo "($1 not installed, skipped)"; fi
  return 1
}
words() { sed 's/#.*//' "$1" | tr -s ' \t' '\n' | grep . || true; }
SUDO=""; [ "$(id -u)" = 0 ] || SUDO="sudo"
. /etc/os-release  # ID=ubuntu, VERSION_ID=24.04, VERSION_CODENAME=noble
PPM="https://packagemanager.posit.co"
R_PKGS="tidyverse $(words config/cran)"

echo "== bash syntax + shellcheck"
bash -n setup.sh scripts/check.sh || bad "bash syntax"
if have shellcheck; then shellcheck -S warning setup.sh scripts/check.sh || bad "shellcheck"; fi

echo "== spelling (codespell: pip install codespell)"
if have codespell; then codespell --skip="*.csv" .. ../../../.github || bad "codespell"; fi

echo "== config files present"
# CFG_FILES = what setup.sh downloads from main: each must exist, and every config/ file must be in it.
cfg=$(sed -n 's/^CFG_FILES="\(.*\)"/\1/p' setup.sh)
[ -n "$cfg" ] || bad "no CFG_FILES line in setup.sh"
for f in $cfg; do [ -f "config/$f" ] || bad "setup.sh downloads $f but config/$f isn't in the repo"; done
for f in config/*; do [ "$f" = config/Rprofile ] && continue  # a link, setup.sh downloads its target from me/
  tr " " "\n" <<<"$cfg" | grep -qxF "${f#config/}" || bad "$f isn't in setup.sh's CFG_FILES (wouldn't be downloaded)"; done
for f in apt cran user-claude.md; do [ -s "config/$f" ] || bad "config/$f empty"; done
# config/Rprofile = a link (only so you see it in config/); setup.sh downloads its target, me/.Rprofile/zone.Rprofile.
[ -L config/Rprofile ] && [ -s config/Rprofile ] \
  && [ "$(readlink -f config/Rprofile)" = "$(readlink -f ../../../me/.Rprofile/zone.Rprofile)" ] \
  || bad "config/Rprofile must be a link to a non-empty me/.Rprofile/zone.Rprofile (setup.sh appends that to Rprofile.site)"

echo "== apt names exist"
$SUDO apt-get update -qq || bad "apt update"
# r-base* come from CRAN's repo, which setup.sh adds at runtime: skip here.
for p in $(words config/apt | grep -v '^r-base'); do
  apt-cache show "$p" >/dev/null 2>&1 || bad "apt package '$p' not found (typo? virtual pkg? wrong Ubuntu release?)"
done

echo "== R packages exist on CRAN (Posit Package Manager)"
idx=$(mktemp)
curl -fsSL "$PPM/cran/__linux__/$VERSION_CODENAME/latest/src/contrib/PACKAGES" -o "$idx" \
  || bad "download CRAN index"
for p in $R_PKGS; do
  grep -q "^Package: $p\$" "$idx" || bad "R package '$p' not on CRAN"
done

echo "== archived R packages: pinned version exists in CRAN's Archive, and the pkg isn't back on CRAN"
while read -r p v; do
  curl -fsSIo /dev/null "https://cloud.r-project.org/src/contrib/Archive/$p/${p}_$v.tar.gz" || bad "archived pkg $p $v not in CRAN Archive"
  grep -q "^Package: $p\$" "$idx" && bad "$p is on CRAN again: move it from config/cran-archive to config/cran"
done < <(sed 's/#.*//' config/cran-archive | grep .)

echo "== GitHub R packages: DESCRIPTION exists, its Remotes: are listed above it"
# raw.githubusercontent.com, not the API (cloud sessions block the API for
# repos not attached to the session; setup.sh doesn't use it either).
seen=""
for r in $(words config/github); do
  IFS=/ read -r owner repo sub <<<"$r"
  if desc=$(curl -fsSL "https://raw.githubusercontent.com/$owner/$repo/HEAD/${sub:+$sub/}DESCRIPTION"); then
    # Remotes: "owner/repo[/subdir][@ref]", maybe "github::" in front, comma-separated, may span lines
    for rem in $(awk '/^Remotes:/ {f = 1; sub(/^Remotes:/, ""); print; next} f && /^[ \t]/ {print; next} {f = 0}' <<<"$desc" |
                 tr ',' '\n' | sed 's/^ *github:://; s/@.*//; s/ //g' | grep .); do
      grep -qxF "$rem" <<<"$seen" || bad "$r needs Remotes: $rem: add it to config/github ABOVE $r"
    done
  else
    bad "github: $r has no DESCRIPTION (typo? private? not an R pkg?)"
  fi
  seen+="$r"$'\n'
done

echo "== PyPI names exist"
for p in $(words config/pypi); do
  # name[extra,...] -> name (extras aren't PyPI names)
  curl -fsSIo /dev/null "https://pypi.org/pypi/${p%%\[*}/json" || bad "PyPI package '$p' not found"
done

echo "== custom installs: each name has its install_<name> function in setup.sh"
for c in $(words config/custom); do
  grep -q "^install_${c//-/_}() {" setup.sh || bad "config/custom: $c, but no install_${c//-/_}() in setup.sh"
done

echo "== system libs covered (Posit sysreqs: our R pkgs + all their deps)"
# Same idea as pak::pkg_sysreqs(), but via Posit's API: no R needed here.
# Each deb must be in config/apt: installed, or on a "# skip:" line.
if have jq; then
  q=$(printf '&pkgname=%s' $R_PKGS)  # unquoted on purpose: one per pkg
  if sr=$(curl -fsSL "$PPM/__api__/repos/cran/sysreqs?all=false&distribution=$ID&release=$VERSION_ID$q"); then
    covered=$({ words config/apt; sed -n 's/^# *skip: *//p' config/apt | sed 's/ --.*//' | tr -s ' \t' '\n'; } | sort -u)
    missing=$(jq -r '.requirements[] | .name as $p | .requirements.packages[] | "\(.)\t\($p)"' <<<"$sr" |
      awk -F'\t' 'NR == FNR {ok[$1]; next} !($1 in ok) {need[$1] = need[$1] " " $2} END {for (d in need) print "  " d " <-" need[d]}' \
        <(echo "$covered") - | sort)
    [ -z "$missing" ] || { echo "$missing"; bad "debs above not in config/apt: add them, or a '# skip: <deb> -- why' line"; }
  else
    bad "Posit sysreqs API"
  fi
fi

[ "$fail" = 0 ] && echo "ALL OK" || { echo "CHECKS FAILED"; exit 1; }
