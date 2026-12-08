"""Check tracked files, Git object history, and local Markdown links.

This is a guardrail, not a substitute for human review or dedicated secret scanning.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

ROOT = Path(__file__).resolve().parents[1]
BLOCKED_NAMES = {
    "google-services.json",
    "GoogleService-Info.plist",
    "firebase_options.dart",
    "key.properties",
    ".env",
}
BLOCKED_SUFFIXES = {".jks", ".keystore", ".p12", ".p8", ".pem", ".mobileprovision"}
PATTERNS = {
    "Google API key": re.compile(r"AIza[0-9A-Za-z_-]{30,}"),
    "GitHub token": re.compile(r"gh[pousr]_[0-9A-Za-z]{20,}"),
    "private key": re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "Stripe secret": re.compile(r"sk_(?:live|test)_[0-9A-Za-z]{12,}"),
    "generic secret key": re.compile(r"\bsk_[A-Za-z0-9]{20,}\b"),
    "JWT": re.compile(r"\beyJ[A-Za-z0-9_-]{20,}\.eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{16,}\b"),
    "credential assignment": re.compile(
        r"(?im)^\s*(?:api[_-]?key|client[_-]?secret|access[_-]?token|password)\s*[:=]\s*['\"]?[^\s'\"#]{16,}"
    ),
}
LINK = re.compile(r"(?<!!)\[[^\]]+\]\(([^)]+)\)")


def files() -> list[Path]:
    result = subprocess.run(
        ["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True
    )
    return [ROOT / Path(p.decode()) for p in result.stdout.split(b"\0") if p]


def git(*args: str) -> bytes:
    return subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, check=True
    ).stdout


def history() -> tuple[set[str], set[str]]:
    """Include reachable paths and every local blob, including dangling objects."""
    paths: set[str] = set()
    for commit in git("rev-list", "--all").decode().splitlines():
        tree = git("ls-tree", "-r", "-z", "--name-only", commit)
        paths.update(p.decode() for p in tree.split(b"\0") if p)
    blobs: set[str] = set()
    objects = git("cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)")
    for line in objects.decode().splitlines():
        oid, kind = line.split()
        if kind == "blob":
            blobs.add(oid)
    return paths, blobs


def audit() -> list[str]:
    problems: list[str] = []
    historical_paths, blobs = history()
    for name in sorted(historical_paths):
        path = Path(name)
        if path.name in BLOCKED_NAMES or path.suffix in BLOCKED_SUFFIXES:
            problems.append(f"blocked historical file: {name}")
    for oid in sorted(blobs):
        raw = git("cat-file", "blob", oid)
        try:
            content = raw.decode("utf-8")
        except UnicodeDecodeError:
            problems.append(f"non-UTF8 historical blob: {oid[:12]}")
            continue
        for label, pattern in PATTERNS.items():
            if pattern.search(content):
                problems.append(f"possible {label} in Git blob {oid[:12]}")
    for path in files():
        rel = path.relative_to(ROOT)
        if path.name in BLOCKED_NAMES or path.suffix in BLOCKED_SUFFIXES:
            problems.append(f"blocked file: {rel}")
            continue
        if path.suffix not in {".dart", ".md", ".yaml", ".yml", ".py", ".swift", ".json"}:
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            problems.append(f"non-UTF8 text: {rel}")
            continue
        for label, pattern in PATTERNS.items():
            if pattern.search(text):
                problems.append(f"possible {label}: {rel}")
        if path.suffix == ".md":
            for target in LINK.findall(text):
                target = target.strip().split(" ", 1)[0]
                if target.startswith("#"):
                    continue
                parsed = urlparse(target)
                if parsed.scheme in {"http", "https", "mailto"}:
                    continue
                if parsed.scheme or target.startswith("//"):
                    problems.append(f"unexpected link scheme: {rel}: {target}")
                    continue
                local = (path.parent / unquote(parsed.path)).resolve()
                if not local.is_relative_to(ROOT) or not local.exists():
                    problems.append(f"broken local link: {rel}: {target}")
    return problems


if __name__ == "__main__":
    findings = audit()
    for finding in findings:
        print(finding, file=sys.stderr)
    if findings:
        raise SystemExit(1)
    paths, blobs = history()
    print(f"Audit passed: {len(files())} tracked files, {len(paths)} historical paths, "
          f"{len(blobs)} local Git blobs, local links and common secret patterns.")
