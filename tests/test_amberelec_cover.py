#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import tempfile
import xml.etree.ElementTree as ET

spec = importlib.util.spec_from_file_location("cover", Path(__file__).resolve().parents[1] / "port/r36sromstore/bin/es_cover_amberelec.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    ports = root / "ports"
    ports.mkdir()
    app = ports / "r36sromstore_experimental"
    app.mkdir()
    for f in ("cover.png", "logo.png", "fanart.png"):
        (app / f).write_bytes(b"test asset")
    name = "R36S ROM STORE Experimental"
    (ports / (name + ".sh")).touch()
    cfg = root / "config.xml"
    original = '<gameList><!-- retain --><game><path>./PortMaster.sh</path><name>PortMaster</name><playcount>1</playcount></game><game><path>./R36S ROM STORE.sh</path><image>./official.png</image></game><game><path>./R36S ROM STORE Experimental.sh</path><playcount>4</playcount><gametime>3110</gametime><marquee>./custom.png</marquee></game></gameList>'
    cfg.write_text(original)
    images = ports / "images"
    images.mkdir()
    custom = images / (name + "-image.jpg")
    custom.write_bytes(b"custom image")
    path, _, _, pending = m.plan(ports, app, cfg)
    assert path == cfg and pending and cfg.read_text() == original
    assert custom.read_bytes() == b"custom image"
    assert (images / (name + "-thumb.png")).is_file()
    assert not (ports / "gamelist.xml").exists()
    calls = []
    def control(*args):
        calls.append(args)
        if args[0] == "is-active":
            return 3 if any(c[0] == "stop" for c in calls) else 0
        if args[0] == "stop":
            # Simulate the frontend saving its in-memory metadata at shutdown.
            cfg.write_text(original.replace("<playcount>4", "<playcount>5"))
        return 0
    m.repair(ports, app, cfg, control)
    assert [x[0] for x in calls] == ["is-active", "stop", "is-active", "start"]
    games = ET.parse(cfg).getroot().findall("game")
    assert games[0].findtext("name") == "PortMaster"
    assert games[1].findtext("image") == "./official.png"
    assert games[2].findtext("playcount") == "5"
    assert games[2].findtext("gametime") == "3110"
    assert games[2].findtext("marquee") == "./custom.png"
    assert games[2].findtext("image") == "./images/" + name + "-image.jpg"
    assert "<!-- retain -->" in cfg.read_text()
    assert (root / "config.xml.r36s-cover.bak").is_file()
    assert not m.plan(ports, app, cfg)[3]
    calls.clear()
    m.repair(ports, app, cfg, control)
    assert not calls
    primary = ports / "gamelist.xml"
    primary.write_text(original)
    assert m.metadata_path(ports, cfg) == primary
    def failed(*args):
        calls.append(args)
        return 1 if args[0] == "stop" else 0
    try:
        m.repair(ports, app, cfg, failed)
        raise AssertionError("stop failure accepted")
    except RuntimeError:
        pass
    assert primary.read_text() == original and calls[-1][0] == "start"
    primary.write_text("<invalid")
    try:
        m.plan(ports, app, cfg)
        raise AssertionError("invalid XML accepted")
    except ET.ParseError:
        pass
    assert primary.read_text() == "<invalid"
print("PASS: local images, active list priority, post-stop repair, custom artwork, metadata, backup, idempotence, restart on failure")
