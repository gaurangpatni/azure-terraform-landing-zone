"""Command line entry point.

  python -m tools.lzconfig template      build a fresh workbook with example rows
  python -m tools.lzconfig generate      workbook -> lock file + tfvars.json files
  python -m tools.lzconfig check         CI: fail if generated files are out of date
  python -m tools.lzconfig release KEY   free the IP range of a destroyed app
  python -m tools.lzconfig matrix        CI: which roots to deploy for changed files
"""

import argparse
import json
import sys
from pathlib import Path

from . import ipam, model, render, workbook

ROOT = Path(__file__).resolve().parents[2]
WORKBOOK = Path("config/landing-zone.xlsx")
LOCK = Path("config/ipam.lock.json")
GENERATED = Path("config/generated")

# Code that every application landing zone uses. A change here redeploys all apps.
APP_CODE = ("application/", "modules/naming/", "modules/spoke/", "modules/database/",
            "modules/pattern-")
PLATFORM_CODE = ("platform/", "modules/naming/", "modules/hub/", "modules/governance/")


def build(root, lock_override=None):
    """Validate the workbook and return (files, warnings)."""
    raw_platform, raw_apps = workbook.read(root / WORKBOOK)
    platform = model.check_platform(raw_platform)
    apps, warnings = model.check_apps(raw_apps, platform)
    lock_path = root / LOCK
    if lock_override is not None:
        lock = lock_override
    elif lock_path.exists():
        lock = json.loads(lock_path.read_text())
    else:
        lock = ipam.empty_lock(platform["spoke_address_pool"])
    lock = ipam.allocate(lock, apps, platform["spoke_address_pool"])
    return render.render(platform, apps, lock), warnings


def existing_generated(root):
    files = {}
    for path in sorted((root / GENERATED).rglob("*.tfvars.json")):
        files[path.relative_to(root).as_posix()] = path.read_text()
    if (root / LOCK).exists():
        files[LOCK.as_posix()] = (root / LOCK).read_text()
    return files


def cmd_generate(root):
    files, warnings = build(root)
    for old in (root / GENERATED / "apps").glob("*.tfvars.json"):
        if old.relative_to(root).as_posix() not in files:
            old.unlink()  # row removed: the app is no longer deployed by the pipeline
    for rel, text in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    for w in warnings:
        print(f"warning: {w}")
    apps = sum(1 for f in files if "/apps/" in f)
    print(f"ok: platform + {apps} app landing zones written to {GENERATED}/")
    return 0


def cmd_check(root):
    expected, warnings = build(root)
    actual = existing_generated(root)
    stale = sorted(k for k in set(expected) | set(actual) if expected.get(k) != actual.get(k))
    for w in warnings:
        print(f"warning: {w}")
    if stale:
        print("Generated files do not match config/landing-zone.xlsx:")
        for name in stale:
            print(f"  {name}")
        print("Run `python -m tools.lzconfig generate` and commit the result.")
        return 1
    print(f"ok: {len(expected)} generated files match the workbook")
    return 0


def cmd_release(root, key):
    lock_path = root / LOCK
    lock = json.loads(lock_path.read_text())
    lock_path.write_text(render.dumps(ipam.release(lock, key)))
    print(f"ok: {key} released; its range can be reused")
    return 0


def changed_targets(root, changed):
    """Decide what to deploy from a list of changed file paths."""
    apps_dir = root / GENERATED / "apps"
    all_apps = sorted(p.name.removesuffix(".tfvars.json") for p in apps_dir.glob("*.tfvars.json"))
    platform = any(c.startswith(PLATFORM_CODE) or c.endswith("generated/platform.tfvars.json")
                   for c in changed)
    if any(c.startswith(APP_CODE) for c in changed):
        apps = all_apps
    else:
        apps = sorted({
            Path(c).name.removesuffix(".tfvars.json") for c in changed
            if c.startswith("config/generated/apps/") and Path(c).name.removesuffix(".tfvars.json") in all_apps
        })
    # Each app carries its environment so the pipeline can pick the GitHub
    # environment (and its required reviewers) for the approval.
    app_targets = [{
        "key": k,
        "environment": k.rsplit("-", 1)[1],
        "root": "application",
        "var_file": f"../config/generated/apps/{k}.tfvars.json",
        "state_key": f"apps/{k}.tfstate",
    } for k in apps]
    platform_target = [{
        "key": "platform",
        "environment": "platform",
        "root": "platform",
        "var_file": "../config/generated/platform.tfvars.json",
        "state_key": "platform.tfstate",
    }] if platform else []
    return {"platform": platform, "apps": app_targets, "targets": platform_target + app_targets}


def main(argv=None):
    parser = argparse.ArgumentParser(prog="python -m tools.lzconfig", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("template", help="write config/landing-zone.xlsx with example rows")
    sub.add_parser("generate", help="validate the workbook and write generated files")
    sub.add_parser("check", help="fail if generated files are out of date")
    rel = sub.add_parser("release", help="free the IP range of a destroyed app")
    rel.add_argument("key", help="<app>-<env>, for example crm-dev")
    mat = sub.add_parser("matrix", help="print deploy targets for changed files (one path per line on stdin)")
    mat.add_argument("--all", action="store_true", help="deploy everything")
    args = parser.parse_args(argv)
    root = args.root.resolve()

    try:
        if args.command == "template":
            workbook.build_template(root / WORKBOOK)
            print(f"ok: wrote {WORKBOOK}")
            return 0
        if args.command == "generate":
            return cmd_generate(root)
        if args.command == "check":
            return cmd_check(root)
        if args.command == "release":
            return cmd_release(root, args.key)
        if args.command == "matrix":
            changed = ["application/"] if args.all else [l.strip() for l in sys.stdin if l.strip()]
            targets = changed_targets(root, changed)
            if args.all:
                targets["platform"] = True
            print(json.dumps(targets))
            return 0
    except model.ConfigError as err:
        print("The workbook has problems. Fix these and run the command again:")
        for p in err.problems:
            print(f"  - {p}")
        return 2
    return 1


if __name__ == "__main__":
    sys.exit(main())
