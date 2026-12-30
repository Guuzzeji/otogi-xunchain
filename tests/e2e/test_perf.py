"""The sums of perf.py, on made-up frames; and one real map from a short play."""
import perf
from otogi import Game, enter_level, take_control


def frames(costs, step=100):
    return [dict(frame=i, level=1, x=i * step, y=0, z=0, eye_x=0, eye_y=0, eye_z=0, yaw=0, game_ms=1, render_ms=c, total_ms=33, longest_gap_ms=17, shown=2, draws=10, uploads=0)
            for i, c in enumerate(costs)]


def test_sums():
    rows = frames([2] * 100 + [30] + [2] * 100 + [9] * 20 + [2] * 79)  # a hiccup of one frame, and a slow place
    assert perf.worst([2] * 199 + [10]) == 6  # the mean of the worst two of 200
    first, second = perf.spots(rows, 2)
    assert 201 <= first["frame"] <= 220 and first["cost"] == 9 and second["cost"] == 2
    assert sum(map(len, perf.cells(rows).values())) == 300 and len(perf.cells(rows)) == 15
    assert perf.slower(10, 11.5) and not perf.slower(10, 10.5) and not perf.slower(0.5, 0.7)


def test_a_benchmark_plays_what_the_tour_did():
    whole = [held for held, n in perf.inputs(700, 7) for _ in range(n)]
    before, window = perf.split(500, 7)
    flat = lambda part: [held for held, n in part for _ in range(n)]
    assert flat(before) == whole[:500] and flat(window) == whole[500:500 + perf.WINDOW]
    assert perf.split(4, "3 rt, 5 b") == ([("rt", 3), ("b", 1)], [("b", 4)])
    assert all(sum(n for _, n in perf.split(at, seed)[1]) == perf.WINDOW for _, seed, at in perf.json.loads(perf.MOMENTS.read_text()))


def test_map_of_a_play(tmp_path):
    """frame_log = 1, as a player sets it."""
    with Game("frame_log", timeout=60, env={"RECOMP_FRAME_LOG": "1"}) as g:
        enter_level(g, "Forbidden Mansion")
        take_control(g)
        g.step(60, "lup")
        rows = perf.logged(g, 0)
    assert rows[-1]["frame"] == g.ticks and {perf.NAMES[r["level"]] for r in rows} >= {"Forbidden Mansion"}
    walked = rows[-60:]
    assert abs(walked[-1]["x"] - walked[0]["x"]) + abs(walked[-1]["z"] - walked[0]["z"]) > 3000
    assert all(perf.cost(r) > 0 and r["draws"] > 100 for r in walked)
    page = perf.report({"Forbidden Mansion": walked}, tmp_path / "map.html").read_text(encoding="utf-8")
    assert page.count("<rect") == len(perf.cells(walked)) and "Forbidden Mansion" in page
