#!/usr/bin/env python3
"""Export FastAPI OpenAPI schema to a JSON file.

Run from services/api:
  PYTHONPATH=. python scripts/export_openapi.py -o openapi.json
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(description="Write Practiqo API OpenAPI JSON")
    parser.add_argument(
        "-o",
        "--out",
        type=Path,
        default=Path("openapi.json"),
        help="Output path (default: openapi.json)",
    )
    args = parser.parse_args()

    from app.main import app

    spec = app.openapi()
    text = json.dumps(spec, indent=2, ensure_ascii=False) + "\n"
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(text, encoding="utf-8")
    print(f"Wrote {args.out.resolve()}", file=sys.stderr)


if __name__ == "__main__":
    main()
