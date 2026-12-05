"""Tests for MageKit against a stubbed WoW API, in Lua 5.1.

    pip install lupa
    python3 tests/run.py
"""
import os
import sys
from lupa import lua51

here = os.path.dirname(os.path.abspath(__file__))
L = lua51.LuaRuntime()
ok = L.execute('REPO = %r; HERE = %r; return dofile(%r)' % (
    os.path.dirname(here), here, os.path.join(here, "run.lua")))
sys.exit(0 if ok else 1)
