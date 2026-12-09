#!/usr/bin/env python3
"""Multi-seed Match Health Scorecard & deep analytics over Match Tapes.

Reads one or more `.tape.json` files (or directories of them) written by
`./run.sh record` and reports five pillars tied to watchable, realistic
football:

  1. Physical, Belief & Uncanny Sanity
  2. Flow, Progression & Shape (beside DFL Bundesliga references)
  3. Chances, Off-Ball Sync & Attack Variety
  4. Entertainment & Match Rhythm
  5. Price Calibration, Action Attribution & Tactical / Player Identity

Pure Python 3 standard library (no external packages).

Usage:
  python3 tools/tape_report.py runs/tapes/myrun/
  python3 tools/tape_report.py a.tape.json b.tape.json --save runs/before.json
  python3 tools/tape_report.py runs/tapes/after/ --against runs/before.json
  python3 tools/tape_report.py runs/tapes/myrun/ --dfl-export runs/sim_dfl_cache/
  python3 tools/tape_report.py runs/tapes/myrun/ --top-plays 5
"""
from __future__ import annotations

import argparse
from array import array
from collections import Counter, defaultdict
import glob
import json
import math
import os
import pickle
import sys
from typing import Any


DFL_SPEED_REF = (49.0, 36.0, 11.0, 3.0, 1.0)  # walk / jog / run / high / sprint %
DFL_SHAPE_REF = {
    "ip_len": (33.0, 38.0),
    "ip_wid": (43.0, 48.0),
    "oop_len": (30.0, 37.0),
    "oop_wid": (29.0, 39.0),
}
PASS_TOUCHES = {"ground_pass", "lofted_pass", "through_ball", "cross", "throw_in"}
DEF_TOUCHES = {"tackle", "block", "poke"}
RECIPES = [
    "worked build-up",
    "switch -> wide",
    "byline cut-back",
    "cross / aerial",
    "through-ball",
    "fast counter",
    "solo carry",
    "set piece",
    "scramble",
]


def load_tape_paths(inputs: list[str]) -> list[str]:
    paths: list[str] = []
    for item in inputs:
        if os.path.isdir(item):
            paths.extend(sorted(glob.glob(os.path.join(item, "*.tape.json"))))
        elif any(ch in item for ch in "*?["):
            paths.extend(sorted(glob.glob(item)))
        elif os.path.isfile(item):
            paths.append(item)
    return sorted(dict.fromkeys(paths))


def mean(xs: list[float]) -> float:
    return sum(xs) / len(xs) if xs else 0.0


def std(xs: list[float]) -> float:
    if len(xs) < 2:
        return 0.0
    m = mean(xs)
    return math.sqrt(sum((x - m) ** 2 for x in xs) / (len(xs) - 1))


def se(xs: list[float]) -> float:
    return std(xs) / math.sqrt(len(xs)) if len(xs) >= 2 else 0.0


def pct(xs: list[float], q: float) -> float:
    if not xs:
        return 0.0
    s = sorted(xs)
    idx = min(max(int(math.floor(q * (len(s) - 1))), 0), len(s) - 1)
    return s[idx]


def shannon_norm(counts: Counter[str], categories: list[str]) -> float:
    tot = sum(counts.get(c, 0) for c in categories)
    if tot <= 0 or len(categories) <= 1:
        return 0.0
    h = 0.0
    for c in categories:
        v = counts.get(c, 0)
        if v > 0:
            p = v / tot
            h -= p * math.log(p)
    return h / math.log(len(categories))


def analyze_tape(tape: dict[str, Any]) -> dict[str, Any]:
    meta = tape["meta"]
    enums = tape["enums"]
    ev_names = enums["ev"]
    touch_names = enums["touch"]
    off_ball_names = enums["off_ball"]
    action_names = enums["action"]
    sp_names = enums["set_piece"]

    pitch = meta["pitch"]
    hl = float(pitch["half_length"])
    hw = float(pitch["half_width"])
    pen_d = float(pitch["penalty_depth"])
    pen_hw = float(pitch["penalty_half_width"])
    players = meta["players"]
    n_players = len(players)
    p_team = [int(p["team"]) for p in players]
    p_keeper = [bool(p["keeper"]) for p in players]
    p_role = [str(p["role"]) for p in players]
    p_shirt = [int(p["shirt"]) for p in players]
    team_ids = [[p["id"] for p in players if p["team"] == t] for t in (0, 1)]

    events = tape["events"]
    decisions = tape.get("decisions", [])
    frames = tape["frames"]
    trace_hz = float(meta.get("trace_hz", 5.0))
    dt = 1.0 / max(trace_hz, 0.1)
    ticks = max(int(meta.get("ticks", 1)), 1)
    sim_seconds = ticks / 60.0

    # Index frames by tick for fast lookup when evaluating line-breaking passes.
    frame_ticks = [int(f["t"]) for f in frames]

    def nearest_frame(tick: int) -> dict[str, Any] | None:
        if not frames:
            return None
        lo, hi = 0, len(frame_ticks) - 1
        while lo < hi:
            mid = (lo + hi) // 2
            if frame_ticks[mid] < tick:
                lo = mid + 1
            else:
                hi = mid
        if lo > 0 and abs(frame_ticks[lo - 1] - tick) < abs(frame_ticks[lo] - tick):
            lo -= 1
        return frames[lo]

    def in_opp_box(team: int, x: float, z: float, d: float) -> bool:
        ax = x * d
        return ax >= hl - pen_d and abs(z) <= pen_hw

    def in_zone14_or_halfspace(x: float, z: float, d: float) -> bool:
        ax = x * d
        return (hl - 32.0) <= ax <= (hl - pen_d) and abs(z) <= 18.0

    def at_byline(x: float, z: float, d: float) -> bool:
        ax = x * d
        return ax >= hl - 14.0 and abs(z) >= 16.0

    # --- 1. Uncanny detectors & frame-level shape / speed / off-ball sync ---
    speed_bins = [0, 0, 0, 0, 0]  # walk, jog, run, high, sprint
    ip_lens, ip_wids, oop_lens, oop_wids = [], [], [], []
    gap_gk_def, gap_def_mid, gap_mid_fwd, backline_std = [], [], [], []
    weak_side_total = 0
    weak_side_free = 0

    # Uncanny tracking
    crowd_hits = 0
    dither_hits = 0
    flock_hits = 0
    statue_hits = 0
    keeper_frozen_hits = 0
    loose_ball_hits = 0
    uncanny_moments: list[dict[str, Any]] = []

    last_dir: dict[int, tuple[float, float]] = {}
    dither_flips: dict[int, list[int]] = defaultdict(list)
    statue_streak: dict[int, int] = defaultdict(int)
    keeper_frozen_streak = [0, 0]
    still_ball_streak = 0
    prev_vel: dict[int, tuple[float, float]] = {}
    dead_cooldown = 0
    prev_poss_team = -1
    flip_cooldown = 0

    # Rolling 5s team mean speed for tempo contrast
    window_speeds: list[float] = []
    cur_win_sum = 0.0
    cur_win_n = 0
    win_frames = max(int(round(5.0 * trace_hz)), 1)

    # Off-ball run spans (BEHIND / BOX): track start/end ticks and runner id
    behind_idx = off_ball_names.index("behind") if "behind" in off_ball_names else -1
    box_idx = off_ball_names.index("box") if "box" in off_ball_names else -1
    active_runs: dict[tuple[int, int], dict[str, Any]] = {}
    finished_runs: list[dict[str, Any]] = []

    # Per-team decision ticks (for run-pass handshake overlap)
    dec_by_team: dict[int, list[dict[str, Any]]] = {0: [], 1: []}
    for d in decisions:
        dec_by_team[int(d["team"])].append(d)

    for fi, fr in enumerate(frames):
        t = int(fr["t"])
        in_play = bool(fr["in_play"])
        if not in_play:
            dead_cooldown = int(round(1.0 * trace_hz))
            prev_poss_team = -1
            flip_cooldown = 0
            last_dir.clear()
            dither_flips.clear()
            statue_streak.clear()
            keeper_frozen_streak = [0, 0]
            still_ball_streak = 0
            prev_vel.clear()
            for key, run in list(active_runs.items()):
                run["end_t"] = t
                finished_runs.append(run)
            active_runs.clear()
            continue

        just_restarted = dead_cooldown > 0
        if dead_cooldown > 0:
            dead_cooldown -= 1

        ball = fr["ball"]
        bx, by, bz, bvx, bvy, bvz = ball[0], ball[1], ball[2], ball[3], ball[4], ball[5]
        bspd = math.hypot(bvx, bvz)
        plist = fr["p"]
        dirs = fr["dirs"]
        poss_team = int(fr["poss_team"])
        if prev_poss_team != -1 and poss_team != -1 and poss_team != prev_poss_team:
            flip_cooldown = int(round(1.5 * trace_hz))
        if poss_team != -1:
            prev_poss_team = poss_team
        just_flipped = flip_cooldown > 0
        if flip_cooldown > 0:
            flip_cooldown -= 1

        # Loose ball untouched / sitting still
        if bspd < 1.8 and by < 0.5 and abs(bx) < hl - 0.5 and abs(bz) < hw - 0.5:
            still_ball_streak += 1
            if still_ball_streak == int(round(3.0 * trace_hz)):
                loose_ball_hits += 1
                uncanny_moments.append({"t": t, "kind": "loose_ball", "msg": "ball sits still >=3s"})
        else:
            still_ball_streak = 0

        # Crowd count
        near_ball = 0
        frame_spd_sum = 0.0
        frame_spd_n = 0
        team_dvs: list[list[tuple[float, float]]] = [[], []]

        for pid in range(n_players):
            row = plist[pid]
            if row is None:
                continue
            px, pz, vx, vz = row[0], row[1], row[2], row[3]
            spd = math.hypot(vx, vz)
            tm = p_team[pid]
            is_gk = p_keeper[pid]

            if not is_gk:
                frame_spd_sum += spd
                frame_spd_n += 1
                if spd < 2.0:
                    speed_bins[0] += 1
                elif spd < 4.0:
                    speed_bins[1] += 1
                elif spd < 5.5:
                    speed_bins[2] += 1
                elif spd < 7.0:
                    speed_bins[3] += 1
                else:
                    speed_bins[4] += 1

                d_ball = math.hypot(px - bx, pz - bz)
                if d_ball <= 12.0:
                    near_ball += 1

                # Dithering detector
                if not just_restarted and d_ball <= 16.0 and spd >= 1.5:
                    ux, uz = vx / spd, vz / spd
                    if pid in last_dir:
                        dot = ux * last_dir[pid][0] + uz * last_dir[pid][1]
                        if dot <= math.cos(math.radians(115.0)):
                            flips = dither_flips[pid]
                            flips.append(fi)
                            win_s = int(round(1.6 * trace_hz))
                            while flips and fi - flips[0] > win_s:
                                flips.pop(0)
                            if len(flips) == 2:
                                dither_hits += 1
                                uncanny_moments.append({
                                    "t": t, "kind": "dither",
                                    "msg": f"#{p_shirt[pid]} reverses twice near ball",
                                })
                    last_dir[pid] = (ux, uz)
                elif d_ball > 16.0:
                    last_dir.pop(pid, None)

                # Flock snap detector: ignore restarts, 1.5s post-turnover transitions,
                # and smooth high-speed curves (`TURN_GRIP * 0.2s = 1.8 m/s`).
                if not just_restarted and not just_flipped and pid in prev_vel:
                    dvx = vx - prev_vel[pid][0]
                    dvz = vz - prev_vel[pid][1]
                    dvm = math.hypot(dvx, dvz)
                    if dvm >= 2.2:
                        team_dvs[tm].append((dvx / dvm, dvz / dvm))
                prev_vel[pid] = (vx, vz)

                # Statue detector
                if not just_restarted and bspd >= 0.5 and 5.0 <= d_ball <= 15.0 and spd <= 0.35:
                    statue_streak[pid] += 1
                    if statue_streak[pid] == int(round(2.6 * trace_hz)):
                        statue_hits += 1
                        uncanny_moments.append({
                            "t": t, "kind": "statue",
                            "msg": f"#{p_shirt[pid]} motionless near play ({d_ball:.1f}m)",
                        })
                else:
                    statue_streak[pid] = 0

                # Off-ball run spans (BEHIND / BOX)
                intent = int(row[9])
                for rkind, label in ((behind_idx, "behind"), (box_idx, "box")):
                    key = (pid, rkind)
                    if rkind >= 0 and intent == rkind and poss_team == tm:
                        if key not in active_runs:
                            active_runs[key] = {
                                "pid": pid, "team": tm, "kind": label,
                                "start_t": t, "end_t": t, "peak_spd": spd, "frames": 1,
                            }
                        else:
                            r = active_runs[key]
                            r["end_t"] = t
                            r["frames"] += 1
                            if spd > r["peak_spd"]:
                                r["peak_spd"] = spd
                    elif key in active_runs:
                        finished_runs.append(active_runs.pop(key))
            else:
                # Keeper frozen in 6-yard box on slow loose ball
                gx = -hl * float(dirs[tm])
                in_six = abs(bx - gx) <= 5.5 and abs(bz) <= 9.16 and by < 1.5
                kdist = math.hypot(px - bx, pz - bz)
                if in_six and bspd < 2.0 and kdist > 1.8 and spd < 1.0:
                    keeper_frozen_streak[tm] += 1
                    if keeper_frozen_streak[tm] == int(round(1.0 * trace_hz)):
                        keeper_frozen_hits += 1
                        uncanny_moments.append({
                            "t": t, "kind": "keeper_frozen",
                            "msg": f"GK #{p_shirt[pid]} still during 6-yd loose ball",
                        })
                else:
                    keeper_frozen_streak[tm] = 0

        if near_ball >= 14:
            crowd_hits += 1
            if crowd_hits == 1 or (uncanny_moments and t - uncanny_moments[-1]["t"] > 300):
                uncanny_moments.append({"t": t, "kind": "crowd", "msg": f"{near_ball} outfielders within 12m"})

        for tm in (0, 1):
            dvs = team_dvs[tm]
            if len(dvs) >= 4:
                cs = 0.0
                pairs = 0
                for a in range(len(dvs)):
                    for b in range(a + 1, len(dvs)):
                        cs += dvs[a][0] * dvs[b][0] + dvs[a][1] * dvs[b][1]
                        pairs += 1
                align = cs / max(pairs, 1)
                if align >= 0.85:
                    flock_hits += 1
                    uncanny_moments.append({
                        "t": t, "kind": "flock",
                        "msg": f"team {tm}: {len(dvs)} players snap together (align {align:.2f})",
                    })

        if frame_spd_n > 0:
            cur_win_sum += frame_spd_sum / frame_spd_n
            cur_win_n += 1
            if cur_win_n >= win_frames:
                window_speeds.append(cur_win_sum / cur_win_n)
                cur_win_sum = 0.0
                cur_win_n = 0

        # Shape & internal line geometry (sampled every 1s = every `round(trace_hz)` frames)
        if poss_team in (0, 1) and fi % max(int(round(trace_hz)), 1) == 0:
            for tm in (0, 1):
                d = float(dirs[tm])
                depths = []
                zs = []
                gk_depth = None
                for pid in team_ids[tm]:
                    row = plist[pid]
                    if row is None:
                        continue
                    dep = row[0] * d + hl
                    if p_keeper[pid]:
                        gk_depth = dep
                    else:
                        depths.append(dep)
                        zs.append(row[1])
                if len(depths) >= 8:
                    depths.sort()
                    length = depths[-1] - depths[0]
                    width = max(zs) - min(zs)
                    if tm == poss_team:
                        ip_lens.append(length)
                        ip_wids.append(width)
                    else:
                        oop_lens.append(length)
                        oop_wids.append(width)
                        def4 = depths[:4]
                        mid3 = depths[4:7]
                        fwd3 = depths[7:]
                        def_m = mean(def4)
                        mid_m = mean(mid3)
                        fwd_m = mean(fwd3)
                        if gk_depth is not None:
                            gap_gk_def.append(def_m - gk_depth)
                        gap_def_mid.append(mid_m - def_m)
                        gap_mid_fwd.append(fwd_m - mid_m)
                        backline_std.append(std(def4))

            # Weak-side overload availability (ball wide, 5+ defenders shifted onto ball side)
            if abs(bz) > 14.0:
                opp = 1 - poss_team
                ball_sign = 1.0 if bz > 0 else -1.0
                opp_on_ball_side = 0
                opp_positions = []
                for oid in team_ids[opp]:
                    orow = plist[oid]
                    if orow is None or p_keeper[oid]:
                        continue
                    opp_positions.append((orow[0], orow[1]))
                    if orow[1] * ball_sign > -4.0:
                        opp_on_ball_side += 1
                if opp_on_ball_side >= 5:
                    weak_side_total += 1
                    has_free_weak = False
                    for mid in team_ids[poss_team]:
                        mrow = plist[mid]
                        if mrow is None or p_keeper[mid]:
                            continue
                        if mrow[1] * ball_sign < -10.0:
                            nearest_o = min(
                                (math.hypot(mrow[0] - ox, mrow[1] - oz) for ox, oz in opp_positions),
                                default=99.0,
                            )
                            if nearest_o >= 10.0:
                                has_free_weak = True
                                break
                    if has_free_weak:
                        weak_side_free += 1

    for run in active_runs.values():
        finished_runs.append(run)

    # --- 2. Event-level Spells, Progression, Line-Breaks, Shots & Goals ---
    spells: dict[int, dict[str, Any]] = {}
    self_interf_hits = 0
    keeper_parry_bad = 0
    passes_attempted = [0, 0]
    passes_completed = [0, 0]
    line_breaks_pass: list[int] = []
    line_breaks_carry: list[int] = []
    prog_passes = [0, 0]
    prog_carries = [0, 0]
    flank_switches = [0, 0]
    pass_loops = 0
    pass_pairs_total = 0

    # Player-level behavioral profiles
    player_stats: dict[int, dict[str, float]] = {
        pid: {
            "touches": 0.0, "passes": 0.0, "pass_len": 0.0, "prog_passes": 0.0,
            "crosses": 0.0, "carry_m": 0.0, "shots": 0.0, "aerials": 0.0, "duels": 0.0,
        }
        for pid in range(n_players)
    }

    # Highlights timeline (for dead stretches & drama)
    highlight_ticks: list[int] = []
    shots_all: list[dict[str, Any]] = []
    goals_all: list[dict[str, Any]] = []
    dramatic_saves = 0
    near_misses = 0
    score_events: list[tuple[int, int, int]] = [(0, 0, 0)]

    # Track active pass / carry per player
    prev_touch_in_spell: dict[int, dict[str, Any]] = {}
    pass_chain_in_spell: dict[int, list[tuple[int, int, float]]] = defaultdict(list)
    # Track which runners received a pass during their run
    passes_to_player: dict[int, list[int]] = defaultdict(list)

    for i, e in enumerate(events):
        ev = ev_names[int(e["ev"])]
        t = int(e["t"])
        sid = int(e.get("spell", 0))
        dirs = e.get("dirs", [1.0, -1.0])

        if ev == "touch":
            tm = int(e["team"])
            pid = int(e["p"])
            tk = touch_names[int(e["kind"])]
            fx, fy, fz = e["from"][0], e["from"][1], e["from"][2]
            d = float(dirs[tm])
            player_stats[pid]["touches"] += 1.0
            if tk in ("header", "chest"):
                player_stats[pid]["aerials"] += 1.0

            if tk not in DEF_TOUCHES and tk != "deflection" and sid > 0:
                sp = spells.get(sid)
                if sp is None:
                    sp = {
                        "id": sid, "team": tm, "dir": d, "origin": str(e.get("spell_origin", "")),
                        "start_t": t, "end_t": t, "start_x": fx * d, "end_x": fx * d,
                        "min_z": fz, "max_z": fz, "passes": 0, "touches": 0, "men": set(),
                        "opp_half": False, "final_third": False, "z14": False,
                        "byline": False, "box": False, "shot": False, "goal": False,
                        "had_switch": False, "had_through": False, "had_cross": False,
                        "had_byline_pass": False, "max_carry": 0.0, "cur_carry_from": None,
                        "cur_carry_p": -1, "opp_touch_before_shot": False,
                        "pass_events": [],
                    }
                    spells[sid] = sp
                sp["end_t"] = t
                sp["end_x"] = fx * d
                sp["min_z"] = min(sp["min_z"], fz)
                sp["max_z"] = max(sp["max_z"], fz)
                sp["touches"] += 1
                sp["men"].add(pid)
                ax = fx * d
                if ax > 0.0:
                    sp["opp_half"] = True
                if ax > hl / 3.0:
                    sp["final_third"] = True
                if in_zone14_or_halfspace(fx, fz, d):
                    sp["z14"] = True
                if at_byline(fx, fz, d):
                    sp["byline"] = True
                if in_opp_box(tm, fx, fz, d):
                    if not sp["box"]:
                        highlight_ticks.append(t)
                    sp["box"] = True

                # Track single-player carries for progressive carries & line-breaks
                prev = prev_touch_in_spell.get(sid)
                if prev is not None and prev["p"] == pid and tk == "dribble":
                    if sp["cur_carry_p"] != pid:
                        sp["cur_carry_p"] = pid
                        sp["cur_carry_from"] = (prev["x"], prev["z"], prev["t"])
                elif sp["cur_carry_p"] >= 0 and sp["cur_carry_from"] is not None:
                    cx0, cz0, ct0 = sp["cur_carry_from"]
                    cdist = math.hypot(fx - cx0, fz - cz0)
                    cprog = (fx - cx0) * d
                    player_stats[sp["cur_carry_p"]]["carry_m"] += cdist
                    if cdist > sp["max_carry"]:
                        sp["max_carry"] = cdist
                    if cprog >= 10.0:
                        prog_carries[tm] += 1
                    if cdist >= 5.0:
                        fr0 = nearest_frame(ct0)
                        if fr0 is not None:
                            opp = 1 - tm
                            x_lo = cx0 * d
                            x_hi = fx * d
                            if x_hi > x_lo + 1.0:
                                broke = 0
                                for oid in team_ids[opp]:
                                    orow = fr0["p"][oid]
                                    if orow is not None and not p_keeper[oid]:
                                        ox = orow[0] * d
                                        if x_lo < ox <= x_hi:
                                            broke += 1
                                line_breaks_carry.append(broke)
                    sp["cur_carry_p"] = -1
                    sp["cur_carry_from"] = None
                prev_touch_in_spell[sid] = {"p": pid, "x": fx, "z": fz, "t": t, "tk": tk}

        elif ev == "pass_attempt":
            tm = int(e["team"])
            pid = int(e["p"])
            tg = int(e.get("target", -1))
            tk = touch_names[int(e["kind"])]
            d = float(dirs[tm])
            fx, fz = e["from"][0], e["from"][2]
            tx, tz = e["to"][0], e["to"][2]
            plen = math.hypot(tx - fx, tz - fz)
            passes_attempted[tm] += 1
            player_stats[pid]["passes"] += 1.0
            player_stats[pid]["pass_len"] += plen
            if tk == "cross":
                player_stats[pid]["crosses"] += 1.0
            if tg >= 0:
                passes_to_player[tg].append(t)

            # Check self-interference on pass
            for j in range(i + 1, min(i + 24, len(events))):
                nx = events[j]
                if int(nx["t"]) - t > 90:
                    break
                if ev_names[int(nx["ev"])] != "touch":
                    continue
                if int(nx["t"]) == t and int(nx["p"]) == pid:
                    continue
                ntk = touch_names[int(nx["kind"])]
                if int(nx["team"]) == tm and int(nx["p"]) != tg and int(nx["p"]) != pid \
                        and ntk in ("deflection", "block"):
                    self_interf_hits += 1
                    uncanny_moments.append({
                        "t": int(nx["t"]), "kind": "self_interf",
                        "msg": f"#{p_shirt[pid]}'s pass hits teammate #{p_shirt[int(nx['p'])]}",
                    })
                break

            sp = spells.get(sid)
            if sp is not None and sp["team"] == tm:
                sp["passes"] += 1
                if tk == "through_ball":
                    sp["had_through"] = True
                elif tk == "cross":
                    sp["had_cross"] = True
                if at_byline(fx, fz, d) and in_opp_box(tm, tx, tz, d):
                    sp["had_byline_pass"] = True
                # Flank switch: lateral travel >= 26m crossing pitch center
                if abs(tz - fz) >= 26.0 and fz * tz < 0.0:
                    flank_switches[tm] += 1
                    sp["had_switch"] = True
                    highlight_ticks.append(t)
                # Reciprocity loop A -> B -> A with < 5m progression
                chain = pass_chain_in_spell[sid]
                if chain:
                    pass_pairs_total += 1
                    prev_p, prev_tg, prev_ax = chain[-1]
                    if prev_tg == pid and tg == prev_p and abs(tx * d - prev_ax) < 5.0:
                        pass_loops += 1
                chain.append((pid, tg, fx * d))
                sp["pass_events"].append((t, pid, fx, fz, tx, tz, d))

        elif ev == "pass_outcome":
            tm = int(e["team"])
            if bool(e.get("ok", False)):
                passes_completed[tm] += 1
                aidx = int(e.get("attempt_idx", -1))
                if 0 <= aidx < len(events):
                    att = events[aidx]
                    d = float(att.get("dirs", dirs)[tm])
                    fx, fz = att["from"][0], att["from"][2]
                    tx, tz = att["to"][0], att["to"][2]
                    prog = (tx - fx) * d
                    if prog >= 10.0:
                        prog_passes[tm] += 1
                        player_stats[int(att["p"])]["prog_passes"] += 1.0
                    # Packing / line-breaks: opponents strictly between start & end x
                    fr0 = nearest_frame(int(att["t"]))
                    if fr0 is not None:
                        x_lo = fx * d
                        x_hi = tx * d
                        broke = 0
                        if x_hi > x_lo + 1.0:
                            opp = 1 - tm
                            for oid in team_ids[opp]:
                                orow = fr0["p"][oid]
                                if orow is not None and not p_keeper[oid]:
                                    ox = orow[0] * d
                                    if x_lo < ox <= x_hi:
                                        broke += 1
                        line_breaks_pass.append(broke)

        elif ev == "shot":
            tm = int(e["team"])
            pid = int(e["p"])
            player_stats[pid]["shots"] += 1.0
            highlight_ticks.append(t)
            if str(e.get("fate", "")) == "own player":
                self_interf_hits += 1
                uncanny_moments.append({
                    "t": t, "kind": "self_interf",
                    "msg": f"#{p_shirt[pid]}'s shot hits own teammate",
                })
            # Check opponent touch inside 2s before shot (scramble)
            opp_2s = 0
            for j in range(i - 1, -1, -1):
                pr = events[j]
                if t - int(pr["t"]) > 120:
                    break
                if ev_names[int(pr["ev"])] == "touch" and int(pr["team"]) != tm:
                    opp_2s += 1
            e["_opp_2s"] = opp_2s
            shots_all.append(e)
            if not bool(e.get("goal", False)) and not bool(e.get("on_target", False)) \
                    and not bool(e.get("blocked", False)):
                miss = e.get("frame_miss_m")
                if miss is not None and float(miss) <= 0.8:
                    near_misses += 1
            sp = spells.get(sid)
            if sp is not None and sp["team"] == tm:
                sp["shot"] = True
                if opp_2s > 0:
                    sp["opp_touch_before_shot"] = True

        elif ev == "save":
            highlight_ticks.append(t)
            if not bool(e.get("caught", False)):
                dramatic_saves += 1

        elif ev == "parry":
            where = str(e.get("where", ""))
            if where in ("spilled", "front"):
                kteam = int(e["team"])
                for j in range(i + 1, min(i + 20, len(events))):
                    nx = events[j]
                    if int(nx["t"]) - t > 120:
                        break
                    if ev_names[int(nx["ev"])] == "touch" and int(nx["team"]) != kteam:
                        keeper_parry_bad += 1
                        uncanny_moments.append({
                            "t": t, "kind": "keeper_parry",
                            "msg": f"parry ({where}) falls to opp #{p_shirt[int(nx['p'])]}",
                        })
                        break

        elif ev == "goal":
            tm = int(e["team"])
            highlight_ticks.append(t)
            score_events.append((t, int(e.get("score_h", 0)), int(e.get("score_a", 0))))
            if not bool(e.get("own_goal", False)):
                goals_all.append(e)
            sp = spells.get(sid)
            if sp is not None and sp["team"] == tm:
                sp["goal"] = True

        elif ev == "duel":
            for k in ("winner", "loser"):
                dp = int(e.get(k, -1))
                if 0 <= dp < n_players:
                    player_stats[dp]["duels"] += 1.0

        elif ev == "feint":
            highlight_ticks.append(t)

    # --- 3. Spell aggregation, pinball streaks & attack recipes ---
    ordered_spells = sorted(spells.values(), key=lambda s: s["start_t"])
    ctrl_spells = [s for s in ordered_spells if s["touches"] >= 1]
    ctrl_passes = [float(s["passes"]) for s in ctrl_spells]
    ctrl_secs = [(s["end_t"] - s["start_t"]) / 60.0 for s in ctrl_spells]
    spells_3plus = sum(1 for s in ctrl_spells if s["passes"] >= 3)
    spells_5plus = sum(1 for s in ctrl_spells if s["passes"] >= 5)

    # Corridor width (multi-pass spells >= 2 passes) & trapped-flank share:
    # 3+ passes that stay wide on one flank (|mid_z| >= 14m, z-span <= 15m)
    # without breaking into the opponent box or producing a shot.
    multi_spans = [s["max_z"] - s["min_z"] for s in ctrl_spells if s["passes"] >= 2]
    trapped_num = sum(
        1 for s in ctrl_spells
        if s["passes"] >= 3
        and (s["max_z"] - s["min_z"]) <= 15.0
        and abs(0.5 * (s["min_z"] + s["max_z"])) >= 14.0
        and not s["box"] and not s["shot"]
    )
    trapped_den = max(spells_3plus, 1)

    # Pinball turnover streaks: 3+ consecutive spells lasting < 2.5s
    pinball_streaks = 0
    max_pinball = 0
    cur_pin = 0
    for s in ordered_spells:
        dur = (s["end_t"] - s["start_t"]) / 60.0
        if dur < 2.5 and not s["shot"] and not s["origin"].startswith("set_piece:"):
            cur_pin += 1
            max_pinball = max(max_pinball, cur_pin)
            if cur_pin == 3:
                pinball_streaks += 1
        else:
            cur_pin = 0

    # Zone funnel & attack recipes across all box-entering or shooting spells
    funnel = Counter()
    box_recipes: Counter[str] = Counter()
    goal_recipes: Counter[str] = Counter()
    replay_worthy_goals = 0

    def classify_spell(s: dict[str, Any]) -> str:
        orig = s["origin"]
        dur = (s["end_t"] - s["start_t"]) / 60.0
        if orig.startswith("set_piece:") and orig != "set_piece:kickoff" and dur < 8.0:
            return "set piece"
        if s["opp_touch_before_shot"]:
            return "scramble"
        if s["had_byline_pass"]:
            return "byline cut-back"
        if s["had_cross"]:
            return "cross / aerial"
        if s["had_switch"]:
            return "switch -> wide"
        if s["passes"] >= 4:
            return "worked build-up"
        if s["start_x"] < 0.0 and dur < 6.0 and (s["end_x"] - s["start_x"]) >= 35.0:
            return "fast counter"
        if s["had_through"]:
            return "through-ball"
        if s["max_carry"] >= 10.0:
            return "solo carry"
        return "scramble"

    for s in ctrl_spells:
        funnel["spells"] += 1
        if s["opp_half"]:
            funnel["opp_half"] += 1
        if s["final_third"]:
            funnel["final_third"] += 1
        if s["z14"]:
            funnel["z14"] += 1
        if s["byline"]:
            funnel["byline"] += 1
        if s["box"]:
            funnel["box"] += 1
        if s["shot"]:
            funnel["shot"] += 1
        if s["goal"]:
            funnel["goal"] += 1
        if s["box"] or s["shot"]:
            r = classify_spell(s)
            box_recipes[r] += 1
            if s["goal"]:
                goal_recipes[r] += 1
                if r not in ("scramble",):
                    replay_worthy_goals += 1

    # --- 4. Run-Pass Timing Handshake ---
    handshake = {"behind": [0, 0, 0, 0.0], "box": [0, 0, 0, 0.0]}  # [runs, dec_overlap, served, dur_sum]
    for r in finished_runs:
        dur = (r["end_t"] - r["start_t"]) / 60.0
        if dur < 0.4:
            continue
        k = r["kind"]
        handshake[k][0] += 1
        handshake[k][3] += dur
        tm = r["team"]
        pid = r["pid"]
        t0, t1 = r["start_t"], r["end_t"]
        # Did a teammate get a decision tick while this run was live?
        if any(t0 <= int(d["t"]) <= t1 and int(d["p"]) != pid for d in dec_by_team[tm]):
            handshake[k][1] += 1
        # Was a pass actually aimed at this runner during (or within 0.4s of) the run?
        if any(t0 <= pt <= t1 + 24 for pt in passes_to_player.get(pid, [])):
            handshake[k][2] += 1

    # --- 5. Entertainment: highlight gaps, tempo contrast, scoreline drama ---
    hl_sorted = sorted(highlight_ticks)
    # Merge highlights within 2s into single beats
    hl_beats: list[int] = []
    for ht in hl_sorted:
        if not hl_beats or ht - hl_beats[-1] >= 120:
            hl_beats.append(ht)
    gaps_s: list[float] = []
    if hl_beats:
        gaps_s.append(hl_beats[0] / 60.0)
        for a, b in zip(hl_beats, hl_beats[1:]):
            gaps_s.append((b - a) / 60.0)
        gaps_s.append(max(0.0, (ticks - hl_beats[-1]) / 60.0))
    else:
        gaps_s.append(sim_seconds)

    tempo_cv = (std(window_speeds) / mean(window_speeds)) if mean(window_speeds) > 0.1 else 0.0

    # Scoreline drama: share of match within 1 goal + lead changes
    close_ticks = 0
    lead_changes = 0
    prev_leader = 0
    for idx_s, (st, sh, sa) in enumerate(score_events):
        next_t = score_events[idx_s + 1][0] if idx_s + 1 < len(score_events) else ticks
        if abs(sh - sa) <= 1:
            close_ticks += max(0, next_t - st)
        leader = 1 if sh > sa else (-1 if sa > sh else 0)
        if leader != 0 and prev_leader != 0 and leader != prev_leader:
            lead_changes += 1
        if leader != 0:
            prev_leader = leader
    close_share = 100.0 * close_ticks / max(ticks, 1)

    # --- 6. Decision exits & Per-Act Calibration ---
    n_dec = len(decisions)
    zero_85 = sum(1 for d in decisions if int(d.get("n_safe85", 0)) == 0)
    tri_exits = sum(1 for d in decisions if bin(int(d.get("exit_mask", 0))).count("1") >= 2)
    act_cal: dict[str, list[tuple[float, float]]] = defaultdict(list)
    for d in decisions:
        ci = int(d.get("chosen", -1))
        opts = d.get("options", [])
        if ci < 0 or ci >= len(opts):
            continue
        opt = opts[ci]
        act = action_names[int(opt["a"])]
        if act == "SHOOT":
            continue
        kept = int(d.get("kept", -1))
        if kept in (0, 1):
            act_cal[act].append((float(opt["ok"]), float(kept)))
    for sh in shots_all:
        q = float(sh.get("quality", 0.0))
        if q > 0.0:
            act_cal["SHOOT"].append((q, 1.0 if bool(sh.get("goal", False)) else 0.0))

    # --- 7. Shot summary ---
    n_shots = len(shots_all)
    box_shots = sum(
        1 for s in shots_all
        if in_opp_box(int(s["team"]), s["from"][0], s["from"][2], float(s.get("dirs", [1, -1])[int(s["team"])]))
    )
    n_goals = int(meta["score"][0]) + int(meta["score"][1])
    n_on_target = sum(1 for s in shots_all if bool(s.get("on_target", False)))
    n_blocked = sum(1 for s in shots_all if bool(s.get("blocked", False)))
    n_saved = sum(1 for s in shots_all if str(s.get("fate", "")).startswith("keeper"))
    xg_fmt_vals = [float(s.get("quality", 0.0)) for s in shots_all if float(s.get("quality", 0.0)) > 0.0]
    xg_base_vals = [float(s.get("xg_base", 0.0)) for s in shots_all if float(s.get("xg_base", 0.0)) > 0.0]

    # --- 8. Empirical pitch-grid value (xT-lite) for action attribution ---
    # 8 x 5 attacking-frame grid: value(cell) = P(spell reaches box or shot) + 3 * P(spell scores)
    gx_n, gz_n = 8, 5
    cell_n = [[0] * gz_n for _ in range(gx_n)]
    cell_val = [[0.0] * gz_n for _ in range(gx_n)]

    def cell_of(x: float, z: float, d: float) -> tuple[int, int]:
        u = (x * d + hl) / (2.0 * hl)
        v = (z * d + hw) / (2.0 * hw)
        return (min(max(int(u * gx_n), 0), gx_n - 1), min(max(int(v * gz_n), 0), gz_n - 1))

    for s in ctrl_spells:
        reward = (1.0 if s["box"] or s["shot"] else 0.0) + (3.0 if s["goal"] else 0.0)
        seen_cells = set()
        for pe in s["pass_events"]:
            cx, cz = cell_of(pe[2], pe[3], pe[6])
            seen_cells.add((cx, cz))
        for cx, cz in seen_cells:
            cell_n[cx][cz] += 1
            cell_val[cx][cz] += reward

    # Per-team style vector (for plan separability when multiple plans are present)
    team_styles = []
    for tm in (0, 1):
        tm_spells = [s for s in ctrl_spells if s["team"] == tm]
        tm_passes = max(passes_attempted[tm], 1)
        tm_len = sum(player_stats[pid]["pass_len"] for pid in team_ids[tm]) / tm_passes
        tm_cross = sum(player_stats[pid]["crosses"] for pid in team_ids[tm])
        tm_carry = sum(player_stats[pid]["carry_m"] for pid in team_ids[tm])
        team_styles.append({
            "plan": meta["teams"][tm]["plan"],
            "poss": float(meta["possession"][tm]),
            "passes_per_spell": mean([float(s["passes"]) for s in tm_spells]),
            "pass_len": tm_len,
            "prog_pass_share": 100.0 * prog_passes[tm] / tm_passes,
            "switches": float(flank_switches[tm]),
            "crosses": float(tm_cross),
            "carry_m": float(tm_carry),
            "completion": 100.0 * passes_completed[tm] / tm_passes,
        })

    # Per-role player vectors for within-role diversity check
    role_vectors: dict[str, list[dict[str, float]]] = defaultdict(list)
    for pid in range(n_players):
        if p_keeper[pid]:
            continue
        ps = player_stats[pid]
        role_vectors[p_role[pid]].append({
            "touches": ps["touches"],
            "pass_len": ps["pass_len"] / max(ps["passes"], 1.0),
            "prog_passes": ps["prog_passes"],
            "carry_m": ps["carry_m"],
            "crosses": ps["crosses"],
            "shots": ps["shots"],
            "aerials": ps["aerials"],
        })

    audits = tape.get("audits", {})
    act_a = audits.get("act", {})
    bel_a = audits.get("belief", {})
    vis_b = bel_a.get("visible", {})
    off_b = bel_a.get("offside", {})
    tot_spd = max(sum(speed_bins), 1)
    # Normalise counting metrics per 90 match-clock minutes (same rule as SimMatchStats.per_90).
    mins_played = max(float(meta.get("elapsed_clock", meta["minutes"] * 60.0)) / 60.0, 1.0)
    per90 = 90.0 / mins_played

    return {
        "seed": int(meta["seed"]),
        "minutes": mins_played,
        "sim_seconds": sim_seconds,
        "clock_rate": float(meta["clock_rate"]),
        "exp": str(meta.get("exp", "")),
        "raw_counts": {
            "n_shots": n_shots, "box_shots": box_shots, "n_on_target": n_on_target,
            "n_blocked": n_blocked, "n_saved": n_saved,
            "xg_fmt_sum": sum(xg_fmt_vals), "xg_fmt_n": len(xg_fmt_vals),
            "xg_base_sum": sum(xg_base_vals), "xg_base_n": len(xg_base_vals),
            "n_goals_non_og": len(goals_all), "replay_worthy_goals": replay_worthy_goals,
            "trapped_num": trapped_num, "trapped_den": spells_3plus,
            "behind_runs": handshake["behind"][0], "behind_ov": handshake["behind"][1],
            "behind_sv": handshake["behind"][2],
            "box_runs": handshake["box"][0], "box_ov": handshake["box"][1],
            "box_sv": handshake["box"][2],
            "weak_free": weak_side_free, "weak_tot": weak_side_total,
            "spells_tot": len(ctrl_spells), "spells_3plus": spells_3plus, "spells_5plus": spells_5plus,
        },
        "metrics": {
            # Pillar 1: Sanity (counts per 90)
            "act_reach_flag": float(act_a.get("reach_flagged", 0)) * per90,
            "act_dir_flag": float(act_a.get("dir_flagged", 0)) * per90,
            "act_bearing_flag": float(act_a.get("bearing_flagged", 0)) * per90,
            "act_turn_flag": float(act_a.get("turn_flagged", 0)) * per90,
            "act_speed_flag": float(act_a.get("speed_flagged", 0)) * per90,
            "belief_vis_p95": float(vis_b.get("p95", 0.0)),
            "belief_vis_max": float(vis_b.get("max", 0.0)),
            "belief_off_p95": float(off_b.get("p95", 0.0)),
            "uncanny_loose": float(loose_ball_hits) * per90,
            "uncanny_crowd": float(crowd_hits) * per90,
            "uncanny_dither": float(dither_hits) * per90,
            "uncanny_flock": float(flock_hits) * per90,
            "uncanny_statue": float(statue_hits) * per90,
            "uncanny_self_interf": float(self_interf_hits) * per90,
            "uncanny_keeper": float(keeper_frozen_hits + keeper_parry_bad) * per90,
            # Pillar 2: Flow, Progression & Shape (counts per 90)
            "ctrl_spells_side": (len(ctrl_spells) / 2.0) * per90,
            "passes_per_spell": mean(ctrl_passes),
            "secs_per_spell": mean(ctrl_secs),
            "spells_3plus_pct": 100.0 * spells_3plus / max(len(ctrl_spells), 1),
            "spells_5plus_pct": 100.0 * spells_5plus / max(len(ctrl_spells), 1),
            "corridor_width_m": mean(multi_spans),
            "trapped_flank_pct": 100.0 * trapped_num / trapped_den,
            "switches_side": (sum(flank_switches) / 2.0) * per90,
            "line_breaks_pass": mean([float(x) for x in line_breaks_pass]),
            "line_breaks_carry": mean([float(x) for x in line_breaks_carry]),
            "prog_passes_side": (sum(prog_passes) / 2.0) * per90,
            "prog_carries_side": (sum(prog_carries) / 2.0) * per90,
            "exit_zero85_pct": 100.0 * zero_85 / max(n_dec, 1),
            "exit_triangle_pct": 100.0 * tri_exits / max(n_dec, 1),
            "pass_loop_pct": 100.0 * pass_loops / max(pass_pairs_total, 1),
            "pinball_streaks": float(pinball_streaks) * per90,
            "pinball_max": float(max_pinball),
            "ip_len": mean(ip_lens),
            "ip_wid": mean(ip_wids),
            "oop_len": mean(oop_lens),
            "oop_wid": mean(oop_wids),
            "gap_gk_def": mean(gap_gk_def),
            "gap_def_mid": mean(gap_def_mid),
            "gap_mid_fwd": mean(gap_mid_fwd),
            "backline_std": mean(backline_std),
            "weak_side_free_pct": 100.0 * weak_side_free / max(weak_side_total, 1),
            "spd_walk": 100.0 * speed_bins[0] / tot_spd,
            "spd_jog": 100.0 * speed_bins[1] / tot_spd,
            "spd_run": 100.0 * speed_bins[2] / tot_spd,
            "spd_high": 100.0 * speed_bins[3] / tot_spd,
            "spd_sprint": 100.0 * speed_bins[4] / tot_spd,
            # Pillar 3: Chances, Off-Ball Sync & Variety (counts per 90)
            "box_entries_side": (funnel["box"] / 2.0) * per90,
            "box_entry_rate_pct": 100.0 * funnel["box"] / max(funnel["spells"], 1),
            "byline_entries_side": (funnel["byline"] / 2.0) * per90,
            "z14_entries_side": (funnel["z14"] / 2.0) * per90,
            "shots_side": (n_shots / 2.0) * per90,
            "box_shots_pct": 100.0 * box_shots / max(n_shots, 1),
            "goals_match": float(n_goals) * per90,
            "xg_fmt_shot": mean(xg_fmt_vals),
            "xg_base_shot": mean(xg_base_vals),
            "xg_base_match": sum(xg_base_vals) * per90,
            "shot_on_target_pct": 100.0 * n_on_target / max(n_shots, 1),
            "shot_blocked_pct": 100.0 * n_blocked / max(n_shots, 1),
            "shot_saved_pct": 100.0 * n_saved / max(n_shots, 1),
            "variety_entropy": shannon_norm(box_recipes, RECIPES),
            "behind_runs": float(handshake["behind"][0]) * per90,
            "behind_overlap_pct": 100.0 * handshake["behind"][1] / max(handshake["behind"][0], 1),
            "behind_served_pct": 100.0 * handshake["behind"][2] / max(handshake["behind"][0], 1),
            "box_runs": float(handshake["box"][0]) * per90,
            "box_overlap_pct": 100.0 * handshake["box"][1] / max(handshake["box"][0], 1),
            "box_served_pct": 100.0 * handshake["box"][2] / max(handshake["box"][0], 1),
            # Pillar 4: Entertainment & Rhythm
            "highlights_match": float(len(hl_beats)) * per90,
            "max_dead_stretch_s": max(gaps_s) if gaps_s else 0.0,
            "mean_hl_gap_s": mean(gaps_s),
            "tempo_cv": tempo_cv,
            "close_game_pct": close_share,
            "lead_changes": float(lead_changes) * per90,
            "replay_goals_pct": 100.0 * replay_worthy_goals / max(len(goals_all), 1),
            "near_misses": float(near_misses) * per90,
            "dramatic_saves": float(dramatic_saves) * per90,
        },
        "funnel": dict(funnel),
        "box_recipes": dict(box_recipes),
        "goal_recipes": dict(goal_recipes),
        "act_cal": act_cal,
        "cell_n": cell_n,
        "cell_val": cell_val,
        "ctrl_spells_passes": [
            (s["id"], s["team"], pe, s["box"] or s["shot"], s["goal"])
            for s in ctrl_spells for pe in s["pass_events"]
        ],
        "team_styles": team_styles,
        "role_vectors": role_vectors,
        "uncanny_moments": uncanny_moments,
        "p_shirt": p_shirt,
    }


def calibration_stats(pairs: list[tuple[float, float]]) -> dict[str, float]:
    n = len(pairs)
    if n == 0:
        return {"n": 0, "said": 0.0, "got": 0.0, "brier": 0.0, "ece": 0.0}
    said = sum(p for p, _ in pairs) / n
    got = sum(y for _, y in pairs) / n
    brier = sum((p - y) ** 2 for p, y in pairs) / n
    buckets: list[list[tuple[float, float]]] = [[] for _ in range(5)]
    for p, y in pairs:
        b = min(int(p * 5.0), 4)
        buckets[b].append((p, y))
    ece = 0.0
    for b in buckets:
        if not b:
            continue
        bp = sum(p for p, _ in b) / len(b)
        by = sum(y for _, y in b) / len(b)
        ece += (len(b) / n) * abs(bp - by)
    return {"n": n, "said": said, "got": got, "brier": brier, "ece": ece}


def plan_separability(styles: list[dict[str, Any]]) -> tuple[float, dict[str, list[dict[str, Any]]]]:
    by_plan: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for s in styles:
        by_plan[str(s["plan"])].append(s)
    if len(by_plan) < 2:
        return (0.0, by_plan)
    feats = ["poss", "passes_per_spell", "pass_len", "prog_pass_share", "switches", "crosses", "carry_m", "completion"]
    # Standardize features across all samples
    means = {f: mean([float(s[f]) for s in styles]) for f in feats}
    stds = {f: max(std([float(s[f]) for s in styles]), 1e-6) for f in feats}
    vecs = [(str(s["plan"]), [(float(s[f]) - means[f]) / stds[f] for f in feats]) for s in styles]
    # Leave-one-out nearest-centroid accuracy
    ok = 0
    for i, (true_p, v) in enumerate(vecs):
        centroids: dict[str, list[float]] = {}
        for pl in by_plan:
            others = [ov for j, (op, ov) in enumerate(vecs) if j != i and op == pl]
            if others:
                centroids[pl] = [mean([ov[k] for ov in others]) for k in range(len(feats))]
        if not centroids:
            continue
        best_p = min(
            centroids.keys(),
            key=lambda pl: sum((v[k] - centroids[pl][k]) ** 2 for k in range(len(feats))),
        )
        if best_p == true_p:
            ok += 1
    return (100.0 * ok / max(len(vecs), 1), by_plan)


def export_dfl_cache(tape: dict[str, Any], out_dir: str) -> str:
    """Export tape into `tools/reference/dfl_parse.py`'s `.pkl` cache format."""
    os.makedirs(out_dir, exist_ok=True)
    meta = tape["meta"]
    frames = tape["frames"]
    players = meta["players"]
    hl = float(meta["pitch"]["half_length"])
    hw = float(meta["pitch"]["half_width"])

    dfl_role = {"GK": "TW", "CB": "IVZ", "FB": "LV", "DM": "DMZ", "CM": "ZM", "AM": "ZO", "W": "LA", "ST": "STZ"}
    team_keys = [f"SIM_T{t}" for t in (0, 1)]
    teams_dict = {}
    for t in (0, 1):
        pdict = {}
        for p in players:
            if int(p["team"]) == t:
                pdict[f"P{p['id']}"] = {
                    "pos": dfl_role.get(p["role"], p["role"]), "start": True, "name": p["name"],
                }
        teams_dict[team_keys[t]] = {
            "name": meta["teams"][t]["name"],
            "role": "home" if t == 0 else "guest",
            "lineup": meta["teams"][t]["formation"],
            "players": pdict,
        }

    halves: dict[str, dict[str, Any]] = {}
    for sec_idx, sec_name in ((0, "firstHalf"), (2, "secondHalf")):
        sec_frames = [f for f in frames if int(f["period"]) == sec_idx]
        if not sec_frames:
            continue
        obj: dict[str, tuple[str, array, array, list[tuple[int, int]]]] = {}
        bxs, bys, bextra = array("f"), array("f"), []
        pxs = [array("f") for _ in players]
        pys = [array("f") for _ in players]
        for fr in sec_frames:
            b = fr["ball"]
            bxs.append(float(b[0]))
            bys.append(float(b[2]))
            pt = int(fr["poss_team"])
            poss_code = 1 if pt == 0 else (2 if pt == 1 else 0)
            status = 1 if bool(fr["in_play"]) else 0
            bextra.append((poss_code, status))
            for pid in range(len(players)):
                row = fr["p"][pid]
                if row is None:
                    pxs[pid].append(float("nan"))
                    pys[pid].append(float("nan"))
                else:
                    pxs[pid].append(float(row[0]))
                    pys[pid].append(float(row[1]))
        obj["BALL"] = ("BALL", bxs, bys, bextra)
        for p in players:
            pid = int(p["id"])
            obj[f"P{pid}"] = (team_keys[int(p["team"])], pxs[pid], pys[pid], [])
        halves[sec_name] = {"n0": 0, "t0": 0.0, "obj": obj}

    dst = os.path.join(out_dir, f"sim_seed{meta['seed']}.pkl")
    with open(dst, "wb") as f:
        pickle.dump({"halves": halves, "events": [], "teams": teams_dict, "step": 5}, f)
    return dst


def print_scorecard(results: list[dict[str, Any]], top_plays: int = 0) -> dict[str, Any]:
    n = len(results)
    keys = list(results[0]["metrics"].keys())
    pooled = {k: [r["metrics"][k] for r in results] for k in keys}
    means = {k: mean(pooled[k]) for k in keys}
    ses = {k: se(pooled[k]) for k in keys}

    # Pool conditional ratios by summing numerators and denominators across matches
    # so short matches with 0 shots or 0 goals do not bias percentages downward.
    rc = Counter()
    for r in results:
        for k, v in r.get("raw_counts", {}).items():
            rc[k] += v
    if rc["n_shots"] > 0:
        means["box_shots_pct"] = 100.0 * rc["box_shots"] / rc["n_shots"]
        means["shot_on_target_pct"] = 100.0 * rc["n_on_target"] / rc["n_shots"]
        means["shot_blocked_pct"] = 100.0 * rc["n_blocked"] / rc["n_shots"]
        means["shot_saved_pct"] = 100.0 * rc["n_saved"] / rc["n_shots"]
    if rc["xg_fmt_n"] > 0:
        means["xg_fmt_shot"] = rc["xg_fmt_sum"] / rc["xg_fmt_n"]
    if rc["xg_base_n"] > 0:
        means["xg_base_shot"] = rc["xg_base_sum"] / rc["xg_base_n"]
    if rc["n_goals_non_og"] > 0:
        means["replay_goals_pct"] = 100.0 * rc["replay_worthy_goals"] / rc["n_goals_non_og"]
    if rc["trapped_den"] > 0:
        means["trapped_flank_pct"] = 100.0 * rc["trapped_num"] / rc["trapped_den"]
    if rc["behind_runs"] > 0:
        means["behind_overlap_pct"] = 100.0 * rc["behind_ov"] / rc["behind_runs"]
        means["behind_served_pct"] = 100.0 * rc["behind_sv"] / rc["behind_runs"]
    if rc["box_runs"] > 0:
        means["box_overlap_pct"] = 100.0 * rc["box_ov"] / rc["box_runs"]
        means["box_served_pct"] = 100.0 * rc["box_sv"] / rc["box_runs"]
    if rc["weak_tot"] > 0:
        means["weak_side_free_pct"] = 100.0 * rc["weak_free"] / rc["weak_tot"]
    if rc["spells_tot"] > 0:
        means["spells_3plus_pct"] = 100.0 * rc["spells_3plus"] / rc["spells_tot"]
        means["spells_5plus_pct"] = 100.0 * rc["spells_5plus"] / rc["spells_tot"]

    mins = mean([r["minutes"] for r in results])
    cr = mean([r["clock_rate"] for r in results])
    exps = sorted(set(r["exp"] for r in results if r["exp"]))
    print(f"Match Health Scorecard  ({n} matches, {mins:.0f} min @ clock_rate {cr:.0f}x; counts normalised per 90"
          + (f", exp={','.join(exps)}" if exps else "") + ")")
    print("=" * 78)

    def row(label: str, key: str, fmt: str = ".2f", unit: str = "", ref: str = "") -> None:
        m_v = means[key]
        s_v = ses[key]
        se_str = f" ± {s_v:{fmt}}" if n > 1 else " " * (len(f" ± {0.0:{fmt}}"))
        ref_str = f"   [{ref}]" if ref else ""
        print(f"  {label:<34} {m_v:8{fmt}}{se_str} {unit:<5}{ref_str}")

    print("\n1. PHYSICAL, BELIEF & UNCANNY SANITY  (per 90 unless noted)")
    print(f"  {'act-audit flags (reach/dir/bear/turn/spd)':<34} "
          f"{means['act_reach_flag']:.1f} / {means['act_dir_flag']:.1f} / {means['act_bearing_flag']:.1f} / "
          f"{means['act_turn_flag']:.1f} / {means['act_speed_flag']:.1f}")
    print(f"  {'belief error visible (p95 / max)':<34} "
          f"{means['belief_vis_p95']:6.2f} m / {max(pooled['belief_vis_max']):5.2f} m   "
          f"(offside line p95 {means['belief_off_p95']:.2f} m)")
    row("loose ball untouched >=3s", "uncanny_loose", ".2f")
    row("crowd >=14 within 12m (frames)", "uncanny_crowd", ".1f")
    row("player dithering near ball", "uncanny_dither", ".1f")
    row("synchronized flock snaps", "uncanny_flock", ".1f")
    row("off-ball statues near play", "uncanny_statue", ".1f")
    row("teammate self-interference", "uncanny_self_interf", ".2f")
    row("keeper uncanny (frozen/spill)", "uncanny_keeper", ".2f")

    print("\n2. FLOW, PROGRESSION & SHAPE  (vs DFL Bundesliga reference)")
    row("controlled spells / side", "ctrl_spells_side", ".1f")
    row("passes / controlled spell", "passes_per_spell", ".2f", "", "real ~5.3")
    row("seconds / controlled spell", "secs_per_spell", ".2f", "s", "real med ~14s")
    row("spells with 3+ / 5+ passes", "spells_3plus_pct", ".1f", "%",
        f"5+: {means['spells_5plus_pct']:.1f}%")
    row("corridor width (2+ pass spell)", "corridor_width_m", ".1f", "m", "pitch 68m")
    row("trapped-flank spells (<=15m z)", "trapped_flank_pct", ".1f", "%", "lower = less stuck")
    row("flank switches (>=26m) / side", "switches_side", ".2f")
    row("line-breaking opps / pass", "line_breaks_pass", ".2f", "", f"carry: {means['line_breaks_carry']:.2f}")
    row("progressive passes / side", "prog_passes_side", ".1f", "", f"carries: {means['prog_carries_side']:.1f}")
    row("decisions w/ 0 safe >=0.85 exits", "exit_zero85_pct", ".1f", "%", "lower = better support")
    row("decisions w/ >=2 exit angles", "exit_triangle_pct", ".1f", "%", "triangles")
    row("A->B->A non-progressive loops", "pass_loop_pct", ".1f", "%")
    row("pinball turnover streaks (3+)", "pinball_streaks", ".2f", "", f"max streak {max(pooled['pinball_max']):.0f}")
    print(f"  {'shape IP (len / wid)':<34} {means['ip_len']:5.1f} / {means['ip_wid']:5.1f} m"
          f"   [DFL 33-38 / 43-48]")
    print(f"  {'shape OOP (len / wid)':<34} {means['oop_len']:5.1f} / {means['oop_wid']:5.1f} m"
          f"   [DFL 30-37 / 29-39]")
    print(f"  {'OOP line gaps GK-D / D-M / M-F':<34} "
          f"{means['gap_gk_def']:4.1f} / {means['gap_def_mid']:4.1f} / {means['gap_mid_fwd']:4.1f} m"
          f"   (back-4 std {means['backline_std']:.1f} m)")
    row("weak-side attacker free (flank)", "weak_side_free_pct", ".1f", "%")
    print(f"  {'speed bands W/J/R/H/S %':<34} "
          f"{means['spd_walk']:4.1f} / {means['spd_jog']:4.1f} / {means['spd_run']:4.1f} / "
          f"{means['spd_high']:4.1f} / {means['spd_sprint']:4.1f}   [DFL 49/36/11/3/1]")

    print("\n3. CHANCES, OFF-BALL SYNC & ATTACK VARIETY")
    tot_f = Counter()
    for r in results:
        tot_f.update(r["funnel"])
    sp_tot = max(tot_f["spells"], 1)
    print(f"  {'zone funnel (% of spells)':<34} opp-half {100*tot_f['opp_half']/sp_tot:4.1f}% -> "
          f"final3rd {100*tot_f['final_third']/sp_tot:4.1f}% -> Z14 {100*tot_f['z14']/sp_tot:4.1f}% -> "
          f"byline {100*tot_f['byline']/sp_tot:4.1f}% -> box {100*tot_f['box']/sp_tot:4.1f}% -> "
          f"shot {100*tot_f['shot']/sp_tot:4.1f}%")
    row("box entries / side", "box_entries_side", ".1f", "", "format sketch ~15-18")
    row("shots / side (in box %)", "shots_side", ".1f", "", f"in box {means['box_shots_pct']:.0f}%")
    row("goals / match", "goals_match", ".2f", "", "format target 3.0-4.0")
    print(f"  {'xG per shot (format / base u=0)':<34} "
          f"{means['xg_fmt_shot']:6.3f} / {means['xg_base_shot']:6.3f}   "
          f"(base xG/match {means['xg_base_match']:.2f})")
    print(f"  {'shot fate (on-tgt / blk / saved)':<34} "
          f"{means['shot_on_target_pct']:4.1f}% / {means['shot_blocked_pct']:4.1f}% / {means['shot_saved_pct']:4.1f}%")
    tot_br = Counter()
    tot_gr = Counter()
    for r in results:
        tot_br.update(r["box_recipes"])
        tot_gr.update(r["goal_recipes"])
    ent_pooled = shannon_norm(tot_br, RECIPES)
    print(f"  {'attack variety entropy (0..1)':<34} {ent_pooled:6.3f}   (mean/match {means['variety_entropy']:.3f})")
    br_n = max(sum(tot_br.values()), 1)
    top_br = ", ".join(f"{k} {100*v/br_n:.0f}%" for k, v in tot_br.most_common(6))
    print(f"    box-entry recipes:  {top_br}")
    if tot_gr:
        gr_n = sum(tot_gr.values())
        top_gr = ", ".join(f"{k} {100*v/gr_n:.0f}%" for k, v in tot_gr.most_common(5))
        print(f"    goal recipes ({gr_n}):   {top_gr}")
    print(f"  {'run-pass handshake BEHIND':<34} {means['behind_runs']:4.1f}/m  "
          f"dec-overlap {means['behind_overlap_pct']:4.0f}%  served {means['behind_served_pct']:4.0f}%")
    print(f"  {'run-pass handshake BOX':<34} {means['box_runs']:4.1f}/m  "
          f"dec-overlap {means['box_overlap_pct']:4.0f}%  served {means['box_served_pct']:4.0f}%")

    print("\n4. ENTERTAINMENT & MATCH RHYTHM")
    row("highlight beats / match", "highlights_match", ".1f")
    row("longest dead stretch (sim s)", "max_dead_stretch_s", ".1f", "s",
        f"mean gap {means['mean_hl_gap_s']:.1f}s")
    row("tempo contrast (5s speed CV)", "tempo_cv", ".3f", "", "higher = breathes more")
    row("time within 1 goal", "close_game_pct", ".1f", "%", f"lead changes {means['lead_changes']:.2f}")
    row("replay-worthy goals", "replay_goals_pct", ".1f", "%")
    print(f"  {'dramatic saves / near-misses':<34} {means['dramatic_saves']:5.2f} / {means['near_misses']:5.2f} per match")

    print("\n5. PRICE CALIBRATION, ATTRIBUTION & IDENTITY")
    merged_cal: dict[str, list[tuple[float, float]]] = defaultdict(list)
    for r in results:
        for act, pairs in r["act_cal"].items():
            merged_cal[act].extend(pairs)
    print(f"  {'act':<14} {'n':>6} {'said':>7} {'got':>7} {'gap':>7} {'Brier':>7} {'ECE':>7}")
    for act in ["GROUND_PASS", "LOFTED_PASS", "THROUGH_BALL", "CROSS", "DRIBBLE", "HOLD", "SET", "SHOOT"]:
        if act not in merged_cal:
            continue
        st = calibration_stats(merged_cal[act])
        print(f"  {act.lower():<14} {st['n']:6d} {st['said']:7.3f} {st['got']:7.3f} "
              f"{st['said'] - st['got']:+7.3f} {st['brier']:7.3f} {st['ece']:7.3f}")

    # Empirical xT grid pooled across matches -> top value-adding passes
    gx_n, gz_n = 8, 5
    tot_cn = [[0] * gz_n for _ in range(gx_n)]
    tot_cv = [[0.0] * gz_n for _ in range(gx_n)]
    for r in results:
        for ix in range(gx_n):
            for iz in range(gz_n):
                tot_cn[ix][iz] += r["cell_n"][ix][iz]
                tot_cv[ix][iz] += r["cell_val"][ix][iz]
    grid = [[tot_cv[ix][iz] / max(tot_cn[ix][iz], 1) for iz in range(gz_n)] for ix in range(gx_n)]

    all_styles = [s for r in results for s in r["team_styles"]]
    acc, by_plan = plan_separability(all_styles)
    if len(by_plan) >= 2:
        print(f"\n  plan separability (LOO centroid):  {acc:.1f}% across {sorted(by_plan.keys())}")
    else:
        only_p = next(iter(by_plan.keys())) if by_plan else "?"
        print(f"\n  plan separability:                 (single plan '{only_p}' in tape set)")

    # Within-role behavioral spread (mean CV across roles)
    role_all: dict[str, list[dict[str, float]]] = defaultdict(list)
    for r in results:
        for role, vecs in r["role_vectors"].items():
            role_all[role].extend(vecs)
    role_cvs = []
    for role, vecs in role_all.items():
        if len(vecs) < 4:
            continue
        cvs = []
        for f in ("touches", "pass_len", "carry_m", "prog_passes"):
            vals = [v[f] for v in vecs]
            m_f = mean(vals)
            if m_f > 0.5:
                cvs.append(std(vals) / m_f)
        if cvs:
            role_cvs.append((role, mean(cvs)))
    if role_cvs:
        spread_s = ", ".join(f"{r} {cv:.2f}" for r, cv in sorted(role_cvs))
        print(f"  within-role behavior spread (CV):  {spread_s}")

    if top_plays > 0:
        hl = 52.5
        hw = 34.0
        scored_passes = []
        for r in results:
            for sid, tm, pe, box_hit, goal_hit in r["ctrl_spells_passes"]:
                t_p, pid, fx, fz, tx, tz, d = pe
                c0 = (min(max(int(((fx * d + hl) / (2 * hl)) * gx_n), 0), gx_n - 1),
                      min(max(int(((fz * d + hw) / (2 * hw)) * gz_n), 0), gz_n - 1))
                c1 = (min(max(int(((tx * d + hl) / (2 * hl)) * gx_n), 0), gx_n - 1),
                      min(max(int(((tz * d + hw) / (2 * hw)) * gz_n), 0), gz_n - 1))
                dv = grid[c1[0]][c1[1]] - grid[c0[0]][c0[1]]
                scored_passes.append((dv, r["seed"], t_p, r["p_shirt"][pid], fx, fz, tx, tz, goal_hit))
        scored_passes.sort(reverse=True)
        print(f"\nTop {top_plays} value-creating passes (empirical pitch-grid ΔxT):")
        for dv, sd, tp, sh, fx, fz, tx, tz, gh in scored_passes[:top_plays]:
            print(f"  seed {sd} t{tp:<6d} #{sh:<2d}  Δval {dv:+.3f}  ({fx:+.0f},{fz:+.0f})->({tx:+.0f},{tz:+.0f})"
                  + ("  [GOAL SPELL]" if gh else ""))
        all_unc = [(r["seed"], u["t"], u["kind"], u["msg"]) for r in results for u in r["uncanny_moments"]]
        if all_unc:
            print(f"\nSample uncanny moments ({len(all_unc)} total, first {top_plays}):")
            for sd, tu, kd, msg in all_unc[:top_plays]:
                print(f"  seed {sd} t{tu:<6d} [{kd}]  {msg}")

    return {
        "n": n,
        "seeds": [r["seed"] for r in results],
        "per_match": {k: pooled[k] for k in keys},
        "means": means,
        "ses": ses,
    }


def print_diff(now: dict[str, Any], base: dict[str, Any]) -> None:
    print("\nDiff against baseline  (* is |t| >= 2.0)")
    print(f"  {'metric':<32} {'base':>9} {'now':>9} {'delta':>9} {'se':>7} {'t':>6}")
    paired = (now.get("seeds") == base.get("seeds") and len(now.get("seeds", [])) >= 2)
    shown = 0
    for k in now["means"]:
        if k not in base["means"]:
            continue
        xs = now["per_match"][k]
        ys = base["per_match"][k]
        m_now = mean(xs)
        m_base = mean(ys)
        delta = m_now - m_base
        if paired:
            diffs = [a - b for a, b in zip(xs, ys)]
            s_d = se(diffs)
        else:
            s_d = math.sqrt(se(xs) ** 2 + se(ys) ** 2)
        t_val = delta / s_d if s_d > 1e-9 else 0.0
        if abs(t_val) >= 1.5 or (abs(delta) > 1e-6 and len(xs) == 1):
            star = "  *" if abs(t_val) >= 2.0 else ""
            print(f"  {k:<32} {m_base:9.2f} {m_now:9.2f} {delta:+9.2f} {s_d:7.2f} {t_val:6.1f}{star}")
            shown += 1
    if shown == 0:
        print("  (no metric moved by 1.5 standard errors or more)")


def main() -> int:
    ap = argparse.ArgumentParser(description="Match Health Scorecard over Match Tapes.")
    ap.add_argument("inputs", nargs="+", help="One or more .tape.json files or directories")
    ap.add_argument("--save", default="", help="Save pooled metrics JSON for later --against diffs")
    ap.add_argument("--against", default="", help="Compare against a saved baseline JSON")
    ap.add_argument("--dfl-export", default="", help="Export tapes to DFL-compatible .pkl cache dir")
    ap.add_argument("--top-plays", type=int, default=0, help="Show top N value-adding passes & uncanny moments")
    args = ap.parse_args()

    paths = load_tape_paths(args.inputs)
    if not paths:
        print("tape_report: no .tape.json files found", file=sys.stderr)
        return 1

    results = []
    for p in paths:
        with open(p, encoding="utf-8") as f:
            tape = json.load(f)
        if args.dfl_export:
            dst = export_dfl_cache(tape, args.dfl_export)
            print(f"dfl-export: {dst}")
        results.append(analyze_tape(tape))

    summary = print_scorecard(results, top_plays=args.top_plays)
    if args.save:
        os.makedirs(os.path.dirname(os.path.abspath(args.save)), exist_ok=True)
        with open(args.save, "w", encoding="utf-8") as f:
            json.dump(summary, f, indent=2)
        print(f"\nsaved scorecard summary to {args.save}")
    if args.against:
        with open(args.against, encoding="utf-8") as f:
            base = json.load(f)
        print_diff(summary, base)
    return 0


if __name__ == "__main__":
    sys.exit(main())
