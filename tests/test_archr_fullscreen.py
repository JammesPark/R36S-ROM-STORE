#!/usr/bin/env python3
import importlib.util
from pathlib import Path
root = Path(__file__).resolve().parents[1]
path = root / "port/r36sromstore/bin/archr_fullscreen.py"
spec = importlib.util.spec_from_file_location("fullscreen", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
def node(pid, cid, name="R36S ROM STORE EXPERIMENTAL", mode=0, app="love"):
    return dict(type="con", pid=pid, id=cid, name=name, fullscreen_mode=mode,
                app_id=app, nodes=[], floating_nodes=[])
def tree(*nodes):
    return dict(type="root", nodes=[dict(type="workspace", nodes=list(nodes))])
other = node(41, 99)
mine = node(42, 17, app="org.love2d.love")
assert mod.windows(tree(other, mine), 42)["id"] == 17
assert mod.windows(dict(type="root", floating_nodes=[mine]), 42)["id"] == 17
assert mod.windows(tree(other), 42) is None
assert mod.windows(tree(mine, node(42, 18)), 42) is None
assert mod.windows(tree(mine, node(42, 18, "Splash")), 42)["id"] == 17
assert mod.windows(tree(node(42, -7)), 42) is None
assert mod.windows(tree(node(42, 17, app=None) | {"window": 512}), 42)["id"] == 17
def simulate(sequence, results=None, alive=lambda p: "same"):
    calls, ticks = [], [0.0]
    it = iter(sequence)
    last = tree(other)
    def query(*args):
        nonlocal last
        calls.append(args)
        if args == ("-t", "get_tree"):
            last = next(it, last)
            return last
        return results if results is not None else [{"success": True}]
    def sleep(dt):
        ticks[0] += dt
    state = mod.ensure_fullscreen(42, budget=3, clock=lambda:ticks[0],
                                  pause=sleep, identity=alive, query=query)
    return state, calls
state, calls = simulate([tree(other), tree(other, mine), tree(other, node(42,17,mode=1))])
assert state == "confirmed"
assert [c for c in calls if c[0] != "-t"] == [("[con_id=17] fullscreen enable",)]
state, calls = simulate([tree(other, node(42,17,mode=1))])
assert state == "confirmed" and all(c[0]=="-t" for c in calls)
state, calls = simulate([tree(other)])
assert state == "not_confirmed" and all(c[0]=="-t" for c in calls)
state, calls = simulate([tree(mine)])
assert state == "not_confirmed" and calls.count(("[con_id=17] fullscreen enable",)) == 1
state, calls = simulate([tree(mine)], [{"success":False}])
assert state == "not_confirmed"
state, calls = simulate([tree(mine)], alive=lambda p:None)
assert state == "process_exited" and not calls
ids=iter(["same","same","reused"])
state,calls=simulate([tree(mine)],alive=lambda p:next(ids,"reused"))
assert state=="process_exited" and all(c[0]=="-t" for c in calls)
launcher=(root/"port/R36S ROM STORE.sh").read_text()
assert "archr|arch-r)" in launcher and 'DEVICE_HAS_DUAL_SCREEN:-false' in launcher
assert 'wait "$love_pid"' in launcher and 'pm_platform_helper "$R36S_LOVE_BINARY"' in launcher
assert 'kill "$fullscreen_pid"' in launcher
assert 'archr_fullscreen.py" "$love_pid"' in launcher
print("ArchR fullscreen: PID and container isolation, delayed window, already fullscreen, failure, PID reuse, cleanup and fallback: OK")
