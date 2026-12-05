"""Smoke test for the HordeSense addon against a stubbed WoW API, in Lua 5.1.

    pip install lupa
    python3 tests/run.py
"""
import os
from lupa import lua51

here = os.path.dirname(os.path.abspath(__file__))
L = lua51.LuaRuntime()
L.execute('arg = {[0] = %r}; REPO = %r; dofile(%r)' % (
    os.path.join(here, "run.lua"), os.path.dirname(here), os.path.join(here, "run.lua")))
