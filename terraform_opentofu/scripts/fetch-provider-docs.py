#!/usr/bin/env python3
"""Fetch LLM-friendly (raw Markdown) docs for the pinned bpg/proxmox provider.

The Terraform Registry web UI is JavaScript-rendered and has no llms.txt.
Its public API serves the exact Markdown files from the provider repository,
pinned to a provider version:

  1. GET https://registry.terraform.io/v1/providers/bpg/proxmox/<version>
     -> list of docs (id, slug, category, subcategory, path)
  2. GET https://registry.terraform.io/v2/provider-docs/<id>
     -> data.attributes.content (Markdown)

Usage:
  python3 scripts/fetch-provider-docs.py            # version from versions.tf
  python3 scripts/fetch-provider-docs.py --latest   # resolve latest version
  python3 scripts/fetch-provider-docs.py --version 0.127.0 --out /tmp/proxmox-docs --full
"""

import argparse
import concurrent.futures
import hashlib
import json
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

REGISTRY = "https://registry.terraform.io"
NAMESPACE = "bpg"
PROVIDER = "proxmox"
ROOT = Path(__file__).resolve().parent.parent


def get_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def pinned_version() -> str:
    # Seit dem Env-Root-Umbau (2026-12-28) liegen die Provider-Pins im
    # Root-Modul envs/prod/versions.tf – der frühere Root versions.tf ist weg.
    candidates = [ROOT / "envs" / "prod" / "versions.tf", ROOT / "versions.tf"]
    for versions_tf in candidates:
        if not versions_tf.exists():
            continue
        match = re.search(r'version\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"', versions_tf.read_text())
        if match:
            return match.group(1)
        sys.exit(f"Keine fix gepinnte Version in {versions_tf} gefunden")
    sys.exit(f"Keine versions.tf gefunden (gesucht: {[str(c) for c in candidates]})")


def fetch_doc(doc_id: str) -> tuple[str, str, bool]:
    data = get_json(f"{REGISTRY}/v2/provider-docs/{doc_id}")["data"]["attributes"]
    return data["content"], data["path"], data["truncated"]


def content_hash(content: str) -> str:
    return hashlib.sha256(content.encode("utf-8")).hexdigest()


def with_hash_header(content: str) -> str:
    """Prepend a content hash comment at the very top of the markdown file."""
    return f"<!-- sha256:{content_hash(content)} -->\n{content}"


def confirm_overwrite(out: Path, new_files: dict[Path, str]) -> bool:
    """Compare planned output with existing files and ask before overwriting."""
    existing = [p for p in new_files if p.exists()]
    if not existing:
        return True

    changed = [p for p in existing if p.read_text(encoding="utf-8") != new_files[p]]
    unchanged = len(existing) - len(changed)
    new = len(new_files) - len(existing)

    print(f"Ziel: {out}")
    print(f"  unverändert: {unchanged}  geändert: {len(changed)}  neu: {new}")

    if not changed and new == 0:
        print("Alles aktuell, nichts zu überschreiben.")
        return False

    if changed:
        for p in changed[:10]:
            print(f"  geändert: {p.relative_to(out)}")
        if len(changed) > 10:
            print(f"  ... und {len(changed) - 10} weitere")

    answer = input("Dateien überschreiben? [y/N] ").strip().lower()
    return answer in {"y", "yes", "j", "ja"}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default=None, help="Provider-Version (Default: versions.tf)")
    parser.add_argument("--latest", action="store_true", help="Latest-Version aus der Registry auflösen")
    parser.add_argument("--out", type=Path, default=ROOT / ".llm-docs" / "proxmox",
                        help="Zielverzeichnis (Default: .llm-docs/proxmox)")
    parser.add_argument("--full", action="store_true", help="zusätzlich llms-full.txt erzeugen")
    parser.add_argument("--jobs", type=int, default=8, help="parallel Requests")
    parser.add_argument("-y", "--yes", action="store_true", help="Überschreiben ohne Rückfrage")
    args = parser.parse_args()

    if args.latest:
        index = get_json(f"{REGISTRY}/v1/providers/{NAMESPACE}/{PROVIDER}")
        version = index["version"]
    else:
        version = args.version or pinned_version()
        index = get_json(f"{REGISTRY}/v1/providers/{NAMESPACE}/{PROVIDER}/{version}")

    docs = index["docs"]
    out = args.out / version

    # 1) Alle Docs in den Speicher laden.
    results: dict[str, tuple[str, str, bool]] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        futures = {pool.submit(fetch_doc, doc["id"]): doc for doc in docs}
        for future in concurrent.futures.as_completed(futures):
            doc = futures[future]
            content, path, truncated = future.result()
            results[doc["id"]] = (content, path, truncated)
            if truncated:
                print(f"WARN: gekürzt: {path}", file=sys.stderr)

    # 2) Geplante Ausgabe aufbauen (Pfad -> Inhalt), noch nichts schreiben.
    new_files: dict[Path, str] = {}
    for doc in docs:
        content, path, _ = results[doc["id"]]
        target = out / path
        # Hash des originalen Upstream-Inhalts als erste Zeile der Markdown-Datei.
        new_files[target] = with_hash_header(content) if target.suffix == ".md" else content

    lines = [
        f"# {NAMESPACE}/{PROVIDER} {version} – LLM-friendly docs",
        "",
        f"> Quelle: {REGISTRY}/providers/{NAMESPACE}/{PROVIDER}/{version} "
        "(Roh-Markdown über Registry API, identisch mit dem Provider-Repo).",
        f"> {len(docs)} Seiten, lokal unter `docs/`.",
        "",
    ]
    by_category: dict[str, list[dict]] = {}
    for doc in docs:
        by_category.setdefault(doc["category"], []).append(doc)

    for category in sorted(by_category):
        lines.append(f"## {category}")
        lines.append("")
        for doc in sorted(by_category[category], key=lambda d: d["slug"]):
            title = doc["title"]
            if doc.get("subcategory"):
                title += f" ({doc['subcategory']})"
            rel = Path(doc["path"]).relative_to("docs")
            lines.append(f"- [{title}](docs/{rel})")
        lines.append("")

    new_files[out / "llms.txt"] = "\n".join(lines)

    if args.full:
        corpus = []
        for doc in sorted(docs, key=lambda d: d["path"]):
            content, _, _ = results[doc["id"]]
            corpus.append(f"\n\n<!-- ===== {doc['path']} ===== -->\n\n{content}")
        new_files[out / "llms-full.txt"] = "".join(corpus)

    # 3) Mit vorhandenen Dateien vergleichen und vor dem Überschreiben fragen.
    if not args.yes and not confirm_overwrite(out, new_files):
        print("Abgebrochen, keine Dateien geschrieben.")
        return

    # 4) Schreiben.
    for target, content in new_files.items():
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")

    print(f"{len(docs)} Docs für {NAMESPACE}/{PROVIDER} {version} -> {out}")
    print(f"Index: {out / 'llms.txt'}")


if __name__ == "__main__":
    main()
