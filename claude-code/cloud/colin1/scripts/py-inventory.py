"""Which Python pkgs does setup.sh install, and why? Python twin of pkg-inventory.R.

One csv row per pkg, alphabetical:
  direct   = asked for in config/pypi, no other asked-for pkg needs it
  both     = asked for in config/pypi AND a dependency of another asked-for pkg (eg numpy)
  indirect = only here because an asked-for pkg depends on it (any depth)
Computed from the INSTALLED pkgs' metadata (Requires-Dist, with the extras we ask for, eg
goodconf[toml,yaml]), so pkgs that were already in the Python (the cloud image ships ~75,
eg for Claude's own tools) but that nothing asked for are left out.
No version column, same as r-installed.csv: the csv only changes when the list does.
Then imports every asked-for pkg: exits 1 if one isn't installed or doesn't import.
CI regenerates + commits ../py-installed.csv when config/ changes.

  "$PYTHON" claude-code/cloud/colin1/scripts/py-inventory.py [out.csv]
"""

import csv
import importlib
import importlib.metadata as md
import re
import sys
from pathlib import Path

from packaging.requirements import Requirement

colin1 = Path(__file__).resolve().parent.parent
out = Path(sys.argv[1]) if len(sys.argv) > 1 else colin1 / "py-installed.csv"


def norm(name):  # PEP 503: Ruamel_Yaml / ruamel.yaml -> ruamel-yaml
    return re.sub(r"[-_.]+", "-", name).lower()


# config/pypi, same parsing as setup.sh's words(): "#" comments, whitespace-separated
asked = [Requirement(w) for w in re.sub(r"#.*", "", (colin1 / "config/pypi").read_text()).split()]
installed = {norm(d.metadata["Name"]): d for d in md.distributions()}


def deps(name, extras=()):
    """Direct deps of an installed pkg, with markers evaluated (this Python + the given extras)."""
    reqs = [Requirement(r) for r in installed[name].requires or []] if name in installed else []
    return {
        norm(r.name)
        for r in reqs
        if r.marker is None or any(r.marker.evaluate({"extra": e}) for e in ("", *extras))
    }


# Everything the asked-for pkgs pull in, any depth (an asked-for pkg's extras count at depth 1 only)
needed, todo = set(), [d for r in asked for d in deps(norm(r.name), r.extras)]
while todo:
    if (p := todo.pop()) not in needed:
        needed.add(p)
        todo.extend(deps(p))

listed = {norm(r.name) for r in asked}
rows = sorted(
    (p, "both" if p in listed and p in needed else "direct" if p in listed else "indirect")
    for p in listed | needed
)
with out.open("w", newline="") as f:
    csv.writer(f, lineterminator="\n").writerows([("package", "how"), *rows])
print(len(rows), "pkgs ->", out)
for how in ("direct", "both", "indirect"):
    print(f"  {how:<8} {sum(h == how for _, h in rows)}")

# After setup.sh, every asked-for pkg must be installed AND import. Importing catches a
# missing system lib or a broken wheel. Module names often differ from pkg names
# (beautifulsoup4 -> bs4), so map them through the installed files.
modules = {}
for mod, dists in md.packages_distributions().items():
    for d in dists:
        modules.setdefault(norm(d), []).append(mod)
problems = {}
for p in sorted(listed):
    if p not in installed:
        problems[p] = "not installed"
        continue
    # The module named like the pkg if there is one (duckdb also ships adbc_driver_duckdb, which
    # needs an optional extra), else all its public ones. Only a CLI (ruff) = no module: fine.
    mods = [m for m in modules.get(p, []) if not m.startswith("_") and m.isidentifier()]
    for mod in [m for m in mods if norm(m) == p] or mods:
        try:
            importlib.import_module(mod)
        except Exception as e:  # noqa: BLE001 (any import failure counts)
            problems[p] = f"import {mod}: {type(e).__name__}: {e}"
            break
if problems:
    print("\nNOT INSTALLED OR DOESN'T IMPORT:", *(f" - {p}: {m}" for p, m in problems.items()), sep="\n")
    sys.exit(1)
print("All", len(listed), "asked-for pkgs installed and import")
