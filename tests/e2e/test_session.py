"""What the MCP server gives an agent: sessions that replay, scenarios that save, the tools."""
import asyncio, json, runpy, shutil, subprocess, sys
import pytest
from otogi import HP, ROOT
from session import Session, failed, parse_condition, parse_inputs, save, settings_env

LEVEL = "Forbidden Mansion"


def test_inputs_and_conditions():
    assert parse_inputs("30 lup+a, 4 b,60") == [(30, "lup+a"), (4, "b"), (60, "")]
    for bad in ("", "lup", "0 a", "5 q", "99999"):
        with pytest.raises(ValueError):
            parse_inputs(bad)
    for bad in ("hp", "mana < 3", "level == Moon", "u32:0xFFFFFFFF == 1", "u64:0 == 1"):
        with pytest.raises(ValueError):
            parse_condition(bad)
    assert settings_env({"widescreen": 0}) == {"RECOMP_WIDESCREEN": "0"}
    with pytest.raises(ValueError):
        settings_env({"harness": 1})


def test_replays_and_saves(tmp_path):
    s = Session("session", LEVEL, pictures=False)
    try:
        s.step(20, "lup")
        for _ in range(10):  # split up on purpose: how it was stepped must not matter
            s.step(1, "lup")
        s.write(HP, "f32", 1500)  # it refills by itself, slowly
        at = s.g.ticks
        assert s.run_until("action != 0", 10, "b") is not None
        assert s.run_until("hp < 0", 5) is None
        # Through the pause menu, whose closing waits for the button to be let go.
        s.step(60)
        s.step(4, "start")
        s.step(34)
        for _ in range(6):
            s.step(1, "b")
        s.step(40)
        end = s.state()
        assert 1500 <= end["hp"] < 2000 and failed(s, ["hp < 2000", "x == 0"]) == ["x == 0"]

        path, bad = save(s, "saved_by_test", 'It\'s "quoted"', ["hp < 2000", f"tick == {end['tick']}"], tmp_path)
        assert not bad
        with pytest.raises(FileExistsError):
            save(s, "saved_by_test", "again", ["hp < 2000"], tmp_path)
        runpy.run_path(str(path))["test_saved_by_test"]()

        s = s.replayed(end["tick"])
        assert s.state() == end
        s = s.replayed(at)
        assert s.g.ticks == at and s.state()["hp"] == 2000  # before the write
    finally:
        s.close()


@pytest.mark.skipif(not shutil.which("ffmpeg"), reason="no ffmpeg")
def test_clip(tmp_path):
    s = Session("session_clip", LEVEL)
    try:
        t0 = s.g.ticks
        video, sheet = s.clip(tmp_path / "a.mp4", parse_inputs("35 lup, 10"))
        assert s.g.ticks == t0 + 45 and s.steps == [(35, "lup"), (10, "")]
        with pytest.raises(ValueError, match="a clip is"):
            s.clip(tmp_path / "b.mp4", [(2000, "")])
    finally:
        s.close()
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(video), "-vf", "scale=32:24", "-pix_fmt", "gray", "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    frames = [raw[i:i + 768] for i in range(0, len(raw), 768)]
    assert len(frames) == 45 and all(max(f) - min(f) > 30 for f in frames) and frames[0] != frames[-1]
    assert sheet.stat().st_size > 10_000 and video.stat().st_size < 10e6


def test_menus_by_name(tmp_path):
    s = Session("session_menus")
    try:
        s.step(400)
        assert s.state()["screen"] == "title"
        s.key("enter", True)
        s.step(4)
        s.key("enter", False)
        assert s.run_until("item == New Game", 300) is not None
        s.key("f10")
        with pytest.raises(ValueError, match="F10 is open"):
            s.step(1)
        s.click("Settings")
        s.click("opt-scale-3")
        s.key("esc")
        s.key("esc")
        s.step(5)
        path, bad = save(s, "menus_saved_by_test", "keys and clicks", ["screen == title menu", "question == None"], tmp_path)
        assert not bad
        runpy.run_path(str(path))["test_menus_saved_by_test"]()
        end = s.state()
        s = s.replayed(end["tick"])
        assert s.state() == end
    finally:
        s.close()


def test_mcp_server():
    mcp = pytest.importorskip("mcp", exc_type=ImportError)  # WSL borrows Windows' packages, and this one has DLLs

    async def play():
        server = mcp.StdioServerParameters(command=sys.executable, args=["tests/e2e/mcp_server.py"], cwd=ROOT)
        async with mcp.Client(server) as c:
            async def call(tool, /, error=False, **args):
                r = await c.call_tool(tool, args)
                assert r.is_error == error, r.content
                return r

            assert {t.name for t in (await c.list_tools()).tools} >= {"start", "step", "record", "replay", "save_scenario"}
            assert "call start" in (await call("state", error=True)).content[0].text
            assert "Bamboo Thicket" in (await call("start", error=True, level="m000")).content[0].text
            first = json.loads((await call("start", level=LEVEL, wav=True)).content[0].text)
            assert first["level"] == LEVEL and first["action"] == 0
            after = json.loads((await call("step", inputs="30 lup, 4 b")).content[0].text)
            assert after["tick"] == first["tick"] + 34 and after["action"] != 0
            picture = (await call("record", ticks=4, per_tick=2)).content
            assert [p.type for p in picture] == ["text", "image"] and picture[1].mime_type == "image/png"
            if shutil.which("ffmpeg"):
                video = (await call("clip", inputs="10 lup, 10", per_tick=2)).content
                assert video[0].text.endswith(".mp4") and video[1].type == "image"
            assert "tick" in (await call("screenshot")).content[0].text
            assert json.loads((await call("metrics")).content[0].text)["draws"] > 0
            await call("record", error=True, ticks=100)
            sound = json.loads((await call("heard", seconds=5)).content[0].text)
            assert len(sound["loudness"]) >= 5 and max(sound["loudness"]) > 300 and "noise" not in str(sound["faults"])
            shown = [json.loads(c.text) for c in (await call("key", name="f10")).content]
            assert {"b-resume", "b-settings"} <= {e["id"] for e in shown}
            await call("click", what="Settings")
            assert (await call("own_menus_picture")).content[1].type == "image"
            assert "F10 is open" in (await call("step", error=True, inputs="1")).content[0].text
            await call("key", name="f10")
            assert (await call("read_memory", address="0x13D8BA8", kind="f32")).structured_content == {"result": [2000.0]}
            assert json.loads((await call("replay", to_tick=after["tick"])).content[0].text) == after
            foe = json.loads((await call("enemies")).content[0].text)
            await call("place", x=after["position"][0], y=after["position"][1] + 200, z=after["position"][2], facing=90)
            moved = json.loads((await call("set_enemy", slot=foe["slot"], hp=300, hold=True)).content[0].text)
            assert moved["hp"] == 300
            await call("set_enemy", error=True, slot=63, hp=1)
            assert "freeze the world" in (await call("camera", error=True, at=[0, 0, 0], yaw=0)).content[0].text
            await call("freeze", on=True)
            await call("camera", at=after["position"], yaw=90, pitch=15, away=4000)
            assert json.loads((await call("left_out")).content[0].text)["points"] < 50
            await call("freeze", on=False)
            await call("stop")

    asyncio.run(asyncio.wait_for(play(), 100))
