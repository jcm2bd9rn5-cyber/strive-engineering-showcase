"""追跡ファイル、Gitオブジェクトの履歴、Markdownのローカルリンクを検査する。

公開前の確認を補助するためのスクリプト。専用の秘密情報スキャンや目視確認と併用する。
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

# スクリプトの実行ディレクトリに依存しないよう、ファイルの位置からリポジトリルートを特定する。
ROOT = Path(__file__).resolve().parents[1]
# 公開リポジトリに含めないFirebase設定、環境変数、署名用ファイルなどを名前・拡張子で定義する。
BLOCKED_NAMES = {
    "google-services.json",
    "GoogleService-Info.plist",
    "firebase_options.dart",
    "key.properties",
    ".env",
}
BLOCKED_SUFFIXES = {".jks", ".keystore", ".p12", ".p8", ".pem", ".mobileprovision"}
# 秘密情報に見られる文字列を正規表現で検査する。代表的な形式を対象とする。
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
# Markdown内の通常のリンクからリンク先を抽出する。
LINK = re.compile(r"(?<!!)\[[^\]]+\]\(([^)]+)\)")


# Gitで追跡されているファイルを取得する。NUL区切りを使い、空白を含む名前も扱う。
def files() -> list[Path]:
    result = subprocess.run(
        ["git", "ls-files", "-z"], cwd=ROOT, capture_output=True, check=True
    )
    return [ROOT / Path(p.decode()) for p in result.stdout.split(b"\0") if p]


# リポジトリルートでGitコマンドを実行し、標準出力をバイト列として取得する。
def git(*args: str) -> bytes:
    return subprocess.run(
        ["git", *args], cwd=ROOT, capture_output=True, check=True
    ).stdout


def history() -> tuple[set[str], set[str]]:
    """参照できる履歴上のパスと、参照されなくなったオブジェクトを含む全ローカルblobを集める。"""
    # すべての参照から辿れるコミットについて、過去に存在したファイル名を集める。
    paths: set[str] = set()
    for commit in git("rev-list", "--all").decode().splitlines():
        tree = git("ls-tree", "-r", "-z", "--name-only", commit)
        paths.update(p.decode() for p in tree.split(b"\0") if p)
    # ローカルの全Gitオブジェクトを調べ、ファイルの内容にあたるblobのIDを集める。
    blobs: set[str] = set()
    objects = git("cat-file", "--batch-all-objects", "--batch-check=%(objectname) %(objecttype)")
    for line in objects.decode().splitlines():
        oid, kind = line.split()
        if kind == "blob":
            blobs.add(oid)
    return paths, blobs


# 現在の追跡ファイルとGit履歴を検査し、検出した問題を一覧で返す。
def audit() -> list[str]:
    problems: list[str] = []
    historical_paths, blobs = history()
    # 過去のコミットに公開禁止対象のファイル名が含まれていないか確認する。
    for name in sorted(historical_paths):
        path = Path(name)
        if path.name in BLOCKED_NAMES or path.suffix in BLOCKED_SUFFIXES:
            problems.append(f"blocked historical file: {name}")
    # 現在削除済みのファイルでもGitに残っていれば検出できるよう、全blobの内容を検査する。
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
    # 現在の追跡ファイルを検査し、まだコミットされていない変更も確認する。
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
        # Markdownの相対リンクがリポジトリ内の実在ファイルを指すか確認する。
        if path.suffix == ".md":
            for target in LINK.findall(text):
                target = target.strip().split(" ", 1)[0]
                if target.startswith("#"):
                    continue
                parsed = urlparse(target)
                # Webやメールのリンクは対象外とし、ローカルパスと許可したURL形式を判別する。
                if parsed.scheme in {"http", "https", "mailto"}:
                    continue
                if parsed.scheme or target.startswith("//"):
                    problems.append(f"unexpected link scheme: {rel}: {target}")
                    continue
                local = (path.parent / unquote(parsed.path)).resolve()
                if not local.is_relative_to(ROOT) or not local.exists():
                    problems.append(f"broken local link: {rel}: {target}")
    return problems


# 単体で実行された場合、全検出結果を表示する。1件でも問題があれば終了コード1でCIを失敗させる。
if __name__ == "__main__":
    findings = audit()
    for finding in findings:
        print(finding, file=sys.stderr)
    if findings:
        raise SystemExit(1)
    paths, blobs = history()
    print(f"Audit passed: {len(files())} tracked files, {len(paths)} historical paths, "
          f"{len(blobs)} local Git blobs, local links and common secret patterns.")
