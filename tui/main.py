#!/usr/bin/env python3
"""Entry point for the mqvhdl terminal interface."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mqvhdl.app import main

if __name__ == "__main__":
    raise SystemExit(main())
