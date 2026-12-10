# List localizable keys the compiler extracted from Swift that have no English entry in
# the matching Drawerly/Resources/<table>.xcstrings (Localizable, AppShortcuts). Exit 1 if any
# are missing.
#
# Usage: python3 -I tools/l10n-missing.py   (from the repo root, after `make build`)
# Needs: build/ from `make build` (SWIFT_EMIT_LOC_STRINGS writes *.stringsdata there);
#   xcodebuild does not sync the catalog itself, only the Xcode IDE does.
import json
import pathlib
import sys

keys = set()
for f in pathlib.Path("build").rglob("*.stringsdata"):
    for table, entries in json.loads(f.read_text()).get("tables", {}).items():
        keys.update((table, e["key"]) for e in entries)
if not keys:
    sys.exit("no *.stringsdata under build/; run `make build` first")
catalogs = {}
for table in {t for t, _ in keys}:
    path = pathlib.Path(f"Drawerly/Resources/{table}.xcstrings")
    catalogs[table] = json.loads(path.read_text())["strings"] if path.exists() else {}
missing = sorted(
    (t, k) for t, k in keys if "en" not in catalogs[t].get(k, {}).get("localizations", {})
)
for t, k in missing:
    print(f"missing en in {t}: {k!r}")
sys.exit(1 if missing else 0)
