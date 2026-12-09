#!/usr/bin/env python3
"""Generate a self-contained interactive 2D tactical HTML scrubber from a Match Tape.

Closes the off-ball blind spot of the live 3D overlay by displaying all 22
players across the full 105x68 pitch with toggleable tactical layers (errands,
off-ball intents, shape stations, move targets, marking, chasing, on-ball
softmax options, spell corridor, belief errors) and a clickable timeline of
goals, shots, switches, longest spells, and uncanny anomalies.

Usage:
  python3 tools/tape_viewer.py runs/tapes/myrun/seed1.tape.json [-o out.html]
"""
from __future__ import annotations

import argparse
import json
import os
import sys

# Reuse the exact uncanny & highlight analysis from tape_report.py.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tape_report  # noqa: E402


HTML_TEMPLATE = r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>footman2 Tactical Scrubber</title>
<style>
  :root {
    --bg: #0f1419;
    --panel: #171e26;
    --border: #27323f;
    --text: #e6edf3;
    --muted: #8b99a8;
    --accent: #f2c94c;
    --home: #e5484d;
    --away: #3b9eff;
    --good: #3fb950;
    --warn: #d29922;
    --bad: #f85149;
    --unc: #d966ff;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0; padding: 0; background: var(--bg); color: var(--text);
    font: 13px/1.4 ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    display: flex; flex-direction: column; height: 100vh; overflow: hidden;
  }
  header {
    display: flex; align-items: center; justify-content: space-between;
    padding: 8px 14px; background: var(--panel); border-bottom: 1px solid var(--border);
    gap: 12px; flex-wrap: wrap;
  }
  .scorebox { display: flex; align-items: center; gap: 10px; font-size: 15px; font-weight: 700; }
  .chip { display: inline-block; width: 10px; height: 10px; border-radius: 2px; }
  .clock { color: var(--accent); font-weight: 700; margin-left: 6px; }
  .meta { color: var(--muted); font-size: 12px; }
  .layers { display: flex; gap: 5px; flex-wrap: wrap; }
  .pill {
    background: #1f2933; color: var(--muted); border: 1px solid var(--border);
    border-radius: 4px; padding: 3px 8px; cursor: pointer; font: inherit; font-size: 11px;
  }
  .pill.on { background: #263547; color: var(--text); border-color: #4f7cac; }
  main { flex: 1; display: flex; min-height: 0; }
  .stage { flex: 1; display: flex; flex-direction: column; min-width: 0; padding: 10px; gap: 8px; }
  .canvas-wrap {
    flex: 1; min-height: 0; position: relative; display: flex;
    align-items: center; justify-content: center; background: #0b1116;
    border: 1px solid var(--border); border-radius: 6px; overflow: hidden;
  }
  canvas { display: block; cursor: crosshair; }
  .controls {
    background: var(--panel); border: 1px solid var(--border); border-radius: 6px;
    padding: 8px 10px; display: flex; flex-direction: column; gap: 6px;
  }
  .ctrl-row { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
  button.btn {
    background: #212c38; color: var(--text); border: 1px solid var(--border);
    border-radius: 4px; padding: 4px 9px; cursor: pointer; font: inherit; font-size: 12px;
  }
  button.btn:hover { background: #2b3a4a; }
  button.btn.active { border-color: var(--accent); color: var(--accent); }
  .timeline-wrap { position: relative; height: 34px; width: 100%; }
  #scrubber { width: 100%; margin: 0; accent-color: var(--accent); cursor: pointer; }
  #markers { position: relative; height: 14px; width: 100%; margin-top: 2px; background: #10161d; border-radius: 3px; }
  .mk {
    position: absolute; top: 1px; width: 5px; height: 12px; border-radius: 2px;
    cursor: pointer; transform: translateX(-2px); opacity: 0.9;
  }
  .mk:hover { transform: translateX(-2px) scaleY(1.3); opacity: 1; z-index: 4; }
  aside {
    width: 360px; background: var(--panel); border-left: 1px solid var(--border);
    display: flex; flex-direction: column; overflow-y: auto; padding: 10px; gap: 10px;
  }
  .card {
    background: #121820; border: 1px solid var(--border); border-radius: 6px; padding: 8px 10px;
  }
  .card h3 {
    margin: 0 0 6px 0; font-size: 11px; text-transform: uppercase;
    letter-spacing: 0.06em; color: var(--accent); display: flex; justify-content: space-between;
  }
  .opt-row {
    display: grid; grid-template-columns: 1fr 48px 46px 40px; gap: 4px;
    align-items: center; padding: 2px 0; font-size: 11px; color: var(--muted);
  }
  .opt-row.chosen { color: var(--accent); font-weight: 700; }
  .wbar { height: 7px; background: #25303d; border-radius: 2px; overflow: hidden; }
  .wbar > div { height: 100%; background: var(--accent); }
  .kv { display: flex; justify-content: space-between; font-size: 11px; padding: 1px 0; }
  .kv span:first-child { color: var(--muted); }
  .event-list { max-height: 220px; overflow-y: auto; display: flex; flex-direction: column; gap: 3px; }
  .ev-item {
    display: flex; gap: 6px; align-items: baseline; padding: 3px 5px;
    border-radius: 3px; cursor: pointer; font-size: 11px; background: #161e28;
  }
  .ev-item:hover { background: #223042; }
  .tag { font-size: 10px; padding: 1px 4px; border-radius: 3px; font-weight: 700; color: #0b0f14; }
  .cmd {
    font-size: 10px; color: var(--muted); background: #0c1015;
    padding: 4px 6px; border-radius: 4px; word-break: break-all; user-select: all;
  }
</style>
</head>
<body>
<header>
  <div class="scorebox">
    <span class="chip" id="homeChip"></span><span id="homeName">HOM</span>
    <span id="scoreText">0 - 0</span>
    <span id="awayName">AWY</span><span class="chip" id="awayChip"></span>
    <span class="clock" id="clockText">00:00</span>
    <span class="meta" id="metaText"></span>
  </div>
  <div class="layers" id="layerButtons"></div>
</header>
<main>
  <section class="stage">
    <div class="canvas-wrap" id="canvasWrap">
      <canvas id="pitch"></canvas>
    </div>
    <div class="controls">
      <div class="ctrl-row">
        <button class="btn" id="playBtn">Play [Space]</button>
        <button class="btn" id="stepBack">,&nbsp;Prev</button>
        <button class="btn" id="stepFwd">Next&nbsp;.</button>
        <button class="btn" id="jumpBack">-3s</button>
        <button class="btn" id="jumpFwd">+3s</button>
        <span style="color:var(--muted);margin-left:4px;">Speed:</span>
        <button class="btn spd" data-spd="0.25">0.25x</button>
        <button class="btn spd" data-spd="0.5">0.5x</button>
        <button class="btn spd active" data-spd="1">1x</button>
        <button class="btn spd" data-spd="2">2x</button>
        <button class="btn spd" data-spd="4">4x</button>
        <span class="meta" id="frameInfo" style="margin-left:auto;"></span>
      </div>
      <div class="timeline-wrap">
        <input type="range" id="scrubber" min="0" max="1" step="0.01" value="0" />
        <div id="markers"></div>
      </div>
    </div>
  </section>
  <aside>
    <div class="card">
      <h3><span>On-Ball Decision</span><span id="decTick" style="color:var(--muted)"></span></h3>
      <div id="decBody" class="meta">No decision yet</div>
    </div>
    <div class="card">
      <h3><span>Pinned Player (click pitch)</span><span id="pinClear" style="cursor:pointer;color:var(--muted)"></span></h3>
      <div id="pinBody" class="meta">Click any player to inspect off-ball errand, intent, stamina &amp; belief error.</div>
    </div>
    <div class="card">
      <h3><span>Match Moments &amp; Anomalies</span><span id="momFilter" style="color:var(--muted)"></span></h3>
      <div class="event-list" id="momentList"></div>
    </div>
    <div class="card">
      <h3><span>Reproduce in 3D</span></h3>
      <div class="cmd" id="replayCmd"></div>
    </div>
  </aside>
</main>
<script>
const TAPE = __TAPE_JSON__;
const MOMENTS = __MOMENTS_JSON__;

const META = TAPE.meta;
const ENUMS = TAPE.enums;
const FRAMES = TAPE.frames;
const DECISIONS = TAPE.decisions || [];
const EVENTS = TAPE.events || [];
const PLAYERS = META.players;
const HL = META.pitch.half_length;
const HW = META.pitch.half_width;
const PEN_D = META.pitch.penalty_depth;
const PEN_HW = META.pitch.penalty_half_width;
const GOAL_HW = META.pitch.goal_half_width;
const HZ = META.trace_hz || 5.0;

const HOME_COL = (META.teams[0].kit && META.teams[0].kit[0]) || '#e5484d';
const AWAY_COL = (META.teams[1].kit && META.teams[1].kit[0]) || '#3b9eff';
document.getElementById('homeChip').style.background = HOME_COL;
document.getElementById('awayChip').style.background = AWAY_COL;
document.getElementById('homeName').textContent = META.teams[0].short;
document.getElementById('awayName').textContent = META.teams[1].short;
document.getElementById('scoreText').textContent = `${META.score[0]} - ${META.score[1]}`;
document.getElementById('metaText').textContent =
  `seed ${META.seed} | ${META.teams[0].plan} vs ${META.teams[1].plan} | ${META.minutes}m @ ${META.clock_rate}x` +
  (META.exp ? ` | exp=${META.exp}` : '');

const LAYER_DEFS = [
  ['1', 'vel', '1 Vel/Face', true],
  ['2', 'offball', '2 Off-Ball', true],
  ['3', 'shape', '3 Shape/Target', false],
  ['4', 'mark', '4 Mark/Chase', true],
  ['5', 'opts', '5 Options', true],
  ['6', 'trail', '6 Ball Trail', true],
  ['7', 'belief', '7 Belief Err', false],
];
const layers = {};
const layerBox = document.getElementById('layerButtons');
LAYER_DEFS.forEach(([key, id, label, def]) => {
  layers[id] = def;
  const b = document.createElement('button');
  b.className = 'pill' + (def ? ' on' : '');
  b.textContent = label;
  b.dataset.id = id;
  b.onclick = () => { layers[id] = !layers[id]; b.classList.toggle('on', layers[id]); draw(); };
  layerBox.appendChild(b);
});

const INTENT_COLORS = {
  show: '#58d5ff',
  space: '#3fb950',
  behind: '#f2c94c',
  box: '#ff7b72',
  decoy: '#bc8cff',
  second: '#ffa657',
  wide: '#39d353',
  drop: '#79c0ff',
};

const MK_COLORS = {
  goal: '#f2c94c',
  shot: '#f85149',
  switch: '#58d5ff',
  spell: '#3fb950',
  uncanny: '#d966ff',
};

let playhead = 0; // floating frame index [0, FRAMES.length - 1]
let playing = false;
let speed = 1.0;
let pinnedId = -1;
let lastTs = null;

const scrubber = document.getElementById('scrubber');
scrubber.max = Math.max(FRAMES.length - 1, 1);

function tickToFrame(tick) {
  let lo = 0, hi = FRAMES.length - 1;
  while (lo < hi) {
    const mid = (lo + hi) >> 1;
    if (FRAMES[mid].t < tick) lo = mid + 1;
    else hi = mid;
  }
  return lo;
}

function fmtClock(sec) {
  const m = Math.floor(sec / 60);
  const s = Math.floor(sec % 60);
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

function latestDecisionAt(tick) {
  if (!DECISIONS.length) return null;
  let lo = 0, hi = DECISIONS.length - 1, ans = -1;
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (DECISIONS[mid].t <= tick) { ans = mid; lo = mid + 1; }
    else hi = mid - 1;
  }
  return ans >= 0 ? DECISIONS[ans] : null;
}

// Build clickable timeline markers & moment sidebar
const markersDiv = document.getElementById('markers');
const momentList = document.getElementById('momentList');
const maxTick = FRAMES.length ? FRAMES[FRAMES.length - 1].t : 1;
document.getElementById('momFilter').textContent = `${MOMENTS.length} items`;

MOMENTS.forEach(m => {
  const frac = Math.min(Math.max(m.t / Math.max(maxTick, 1), 0), 1);
  const mk = document.createElement('div');
  mk.className = 'mk';
  mk.style.left = (frac * 100).toFixed(2) + '%';
  mk.style.background = MK_COLORS[m.cat] || '#aaa';
  mk.title = `t${m.t} (${fmtClock(m.clock)}) [${m.tag}] ${m.label}`;
  mk.onclick = () => jumpToTick(Math.max(0, m.t - 150));
  markersDiv.appendChild(mk);

  const row = document.createElement('div');
  row.className = 'ev-item';
  row.innerHTML = `<span class="tag" style="background:${MK_COLORS[m.cat] || '#aaa'}">${m.tag}</span>` +
    `<span style="color:var(--muted)">${fmtClock(m.clock)}</span><span>${m.label}</span>`;
  row.onclick = () => jumpToTick(Math.max(0, m.t - 150));
  momentList.appendChild(row);
});

function jumpToTick(tick) {
  playhead = tickToFrame(tick);
  scrubber.value = playhead;
  draw();
}

const canvas = document.getElementById('pitch');
const ctx = canvas.getContext('2d');
const wrap = document.getElementById('canvasWrap');
let layout = { ox: 0, oy: 0, pw: 100, ph: 60, scale: 1 };

function resize() {
  const dpr = window.devicePixelRatio || 1;
  const w = wrap.clientWidth;
  const h = wrap.clientHeight;
  canvas.width = Math.max(1, Math.floor(w * dpr));
  canvas.height = Math.max(1, Math.floor(h * dpr));
  canvas.style.width = w + 'px';
  canvas.style.height = h + 'px';
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  const pad = 28;
  const scale = Math.min((w - pad * 2) / (HL * 2), (h - pad * 2) / (HW * 2));
  const pw = HL * 2 * scale;
  const ph = HW * 2 * scale;
  layout = { ox: (w - pw) / 2, oy: (h - ph) / 2, pw, ph, scale };
  draw();
}
window.addEventListener('resize', resize);

function toPx(x, z) {
  return [layout.ox + (x + HL) * layout.scale, layout.oy + (z + HW) * layout.scale];
}

function interpFrame(idx) {
  const i0 = Math.max(0, Math.min(Math.floor(idx), FRAMES.length - 1));
  const i1 = Math.min(i0 + 1, FRAMES.length - 1);
  const a = idx - i0;
  const f0 = FRAMES[i0], f1 = FRAMES[i1];
  if (i0 === i1 || !f0.in_play || !f1.in_play || f0.period !== f1.period) return f0;
  const ball = f0.ball.map((v, k) => v + (f1.ball[k] - v) * a);
  const p = f0.p.map((r0, pid) => {
    const r1 = f1.p[pid];
    if (!r0 || !r1) return r0;
    const out = r0.slice();
    // Smooth pos & vel; skip interpolation across restart teleports (>3m jump)
    if (Math.hypot(r1[0] - r0[0], r1[1] - r0[1]) < 3.0) {
      out[0] = r0[0] + (r1[0] - r0[0]) * a;
      out[1] = r0[1] + (r1[1] - r0[1]) * a;
      out[2] = r0[2] + (r1[2] - r0[2]) * a;
      out[3] = r0[3] + (r1[3] - r0[3]) * a;
    }
    return out;
  });
  return { ...f0, ball, p };
}

function drawPitch(fr) {
  const { ox, oy, pw, ph, scale } = layout;
  ctx.fillStyle = '#0b1116';
  ctx.fillRect(0, 0, canvas.clientWidth, canvas.clientHeight);
  // Grass with subtle alternating stripes
  ctx.fillStyle = '#1b4d26';
  ctx.fillRect(ox, oy, pw, ph);
  ctx.fillStyle = '#1f572b';
  const stripes = 12;
  for (let i = 0; i < stripes; i += 2) {
    ctx.fillRect(ox + (pw / stripes) * i, oy, pw / stripes, ph);
  }
  ctx.strokeStyle = 'rgba(230,245,235,0.75)';
  ctx.lineWidth = 1.4;
  ctx.strokeRect(ox, oy, pw, ph);
  // Halfway + centre circle
  ctx.beginPath();
  ctx.moveTo(ox + pw / 2, oy); ctx.lineTo(ox + pw / 2, oy + ph);
  ctx.stroke();
  ctx.beginPath();
  ctx.arc(ox + pw / 2, oy + ph / 2, 9.15 * scale, 0, Math.PI * 2);
  ctx.stroke();
  // Penalty & 6-yard boxes + goals
  [-1, 1].forEach(side => {
    const gx = side < 0 ? ox : ox + pw;
    const dir = side < 0 ? 1 : -1;
    ctx.strokeRect(side < 0 ? gx : gx - PEN_D * scale, oy + ph / 2 - PEN_HW * scale, PEN_D * scale, PEN_HW * 2 * scale);
    ctx.strokeRect(side < 0 ? gx : gx - 5.5 * scale, oy + ph / 2 - 9.16 * scale, 5.5 * scale, 18.32 * scale);
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 2.5;
    ctx.strokeRect(side < 0 ? gx - 2.2 * scale : gx, oy + ph / 2 - GOAL_HW * scale, 2.2 * scale, GOAL_HW * 2 * scale);
    ctx.strokeStyle = 'rgba(230,245,235,0.75)';
    ctx.lineWidth = 1.4;
    ctx.beginPath();
    ctx.arc(gx + dir * 11 * scale, oy + ph / 2, 2, 0, Math.PI * 2);
    ctx.fillStyle = '#fff';
    ctx.fill();
  });
  // Attack direction banners above pitch
  ctx.font = '11px ui-monospace, monospace';
  ctx.fillStyle = HOME_COL;
  const d0 = fr.dirs[0] > 0 ? '→' : '←';
  const d1 = fr.dirs[1] > 0 ? '→' : '←';
  ctx.fillText(`${META.teams[0].short} attacks ${d0}`, ox, oy - 8);
  ctx.fillStyle = AWAY_COL;
  ctx.fillText(`${META.teams[1].short} attacks ${d1}`, ox + pw - 115, oy - 8);
}

function draw() {
  if (!FRAMES.length) return;
  const i0 = Math.max(0, Math.min(Math.floor(playhead), FRAMES.length - 1));
  const fr = interpFrame(playhead);
  const dec = latestDecisionAt(fr.t);
  drawPitch(fr);

  // Layer 6: Ball trail & active spell lateral corridor
  if (layers.trail) {
    const spell = fr.spell;
    let minZ = Infinity, maxZ = -Infinity;
    const pts = [];
    for (let k = Math.max(0, i0 - 25); k <= i0; k++) {
      const f = FRAMES[k];
      pts.push([f.ball[0], f.ball[2], f.spell === spell]);
      if (f.spell === spell && f.in_play) {
        minZ = Math.min(minZ, f.ball[2]);
        maxZ = Math.max(maxZ, f.ball[2]);
      }
    }
    if (isFinite(minZ) && maxZ - minZ > 0.2) {
      const [, y0] = toPx(0, minZ);
      const [, y1] = toPx(0, maxZ);
      ctx.fillStyle = 'rgba(242, 201, 76, 0.08)';
      ctx.fillRect(layout.ox, y0, layout.pw, y1 - y0);
    }
    ctx.beginPath();
    pts.forEach(([x, z], idx) => {
      const [px, py] = toPx(x, z);
      if (idx === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
    });
    ctx.strokeStyle = 'rgba(255,255,255,0.45)';
    ctx.lineWidth = 1.6;
    ctx.stroke();
  }

  // Layer 5: On-ball decision options & softmax weights
  if (layers.opts && dec && Math.abs(fr.t - dec.t) <= 90) {
    const [sx, sy] = toPx(dec.pos[0], dec.pos[1]);
    (dec.options || []).forEach((opt, idx) => {
      const chosen = idx === dec.chosen;
      const [tx, ty] = toPx(opt.pt[0], opt.pt[1]);
      if (Math.hypot(tx - sx, ty - sy) < 4) return;
      ctx.beginPath();
      ctx.moveTo(sx, sy); ctx.lineTo(tx, ty);
      ctx.strokeStyle = chosen ? '#f2c94c' : `rgba(255,255,255,${(0.15 + opt.w * 0.65).toFixed(2)})`;
      ctx.lineWidth = chosen ? 3.0 : (1.0 + opt.w * 3.0);
      ctx.setLineDash(chosen ? [] : [4, 4]);
      ctx.stroke();
      ctx.setLineDash([]);
    });
  }

  // Layer 3: Formation stations & move targets
  if (layers.shape) {
    fr.p.forEach((row, pid) => {
      if (!row) return;
      if (pinnedId >= 0 && pinnedId !== pid && PLAYERS[pid].team !== PLAYERS[pinnedId].team) return;
      const [px, py] = toPx(row[0], row[1]);
      const [sx, sy] = toPx(row[14], row[15]);
      const [tx, ty] = toPx(row[16], row[17]);
      ctx.strokeStyle = 'rgba(180,200,220,0.28)';
      ctx.lineWidth = 1;
      ctx.setLineDash([3, 3]);
      ctx.beginPath(); ctx.moveTo(px, py); ctx.lineTo(sx, sy); ctx.stroke();
      ctx.setLineDash([]);
      ctx.strokeStyle = 'rgba(255,255,255,0.45)';
      ctx.beginPath(); ctx.moveTo(px, py); ctx.lineTo(tx, ty); ctx.stroke();
      ctx.fillStyle = 'rgba(255,255,255,0.45)';
      ctx.fillRect(tx - 2, ty - 2, 4, 4);
    });
  }

  // Layer 4: Marking links
  if (layers.mark) {
    fr.p.forEach((row, pid) => {
      if (!row) return;
      const mk = row[10];
      if (mk >= 0 && fr.p[mk]) {
        const [px, py] = toPx(row[0], row[1]);
        const [mx, my] = toPx(fr.p[mk][0], fr.p[mk][1]);
        ctx.strokeStyle = 'rgba(255,155,40,0.45)';
        ctx.lineWidth = 1.2;
        ctx.beginPath(); ctx.moveTo(px, py); ctx.lineTo(mx, my); ctx.stroke();
      }
    });
  }

  // Draw all 22 players
  const rBase = Math.max(7, layout.scale * 1.15);
  fr.p.forEach((row, pid) => {
    if (!row) return;
    const pl = PLAYERS[pid];
    const [px, py] = toPx(row[0], row[1]);
    const vx = row[2], vz = row[3], facing = row[4];
    const intentName = ENUMS.off_ball[row[9]] || 'none';
    const chase = row[11];
    const berr = row[18] || 0;

    // Layer 7: Belief error highlight
    if (layers.belief && berr >= 2.5) {
      ctx.beginPath();
      ctx.arc(px, py, rBase + 6, 0, Math.PI * 2);
      ctx.strokeStyle = berr >= 5.0 ? '#f85149' : '#d29922';
      ctx.lineWidth = 2.2;
      ctx.stroke();
    }

    // Layer 2: Off-ball intent halo
    if (layers.offball && intentName !== 'none') {
      ctx.beginPath();
      ctx.arc(px, py, rBase + 3.5, 0, Math.PI * 2);
      ctx.strokeStyle = INTENT_COLORS[intentName] || '#fff';
      ctx.lineWidth = 2.2;
      ctx.stroke();
    }

    // Layer 4: Chase ring
    if (layers.mark && chase > 0) {
      ctx.beginPath();
      ctx.arc(px, py, rBase + 5.5, 0, Math.PI * 2);
      ctx.strokeStyle = chase === 1 ? '#ffffff' : 'rgba(255,255,255,0.5)';
      ctx.lineWidth = chase === 1 ? 2.0 : 1.2;
      ctx.setLineDash([2, 2]);
      ctx.stroke();
      ctx.setLineDash([]);
    }

    // Layer 1: Velocity vector + hip-facing nose
    if (layers.vel) {
      const spd = Math.hypot(vx, vz);
      if (spd > 0.4) {
        ctx.beginPath();
        ctx.moveTo(px, py);
        ctx.lineTo(px + vx * layout.scale * 0.45, py + vz * layout.scale * 0.45);
        ctx.strokeStyle = 'rgba(255,255,255,0.65)';
        ctx.lineWidth = 1.5;
        ctx.stroke();
      }
      ctx.beginPath();
      ctx.moveTo(px, py);
      ctx.lineTo(px + Math.cos(facing) * (rBase + 4), py + Math.sin(facing) * (rBase + 4));
      ctx.strokeStyle = '#f2c94c';
      ctx.lineWidth = 2.0;
      ctx.stroke();
    }

    // Body circle
    ctx.beginPath();
    ctx.arc(px, py, rBase, 0, Math.PI * 2);
    ctx.fillStyle = pl.team === 0 ? HOME_COL : AWAY_COL;
    ctx.fill();
    ctx.lineWidth = (pid === pinnedId) ? 3.0 : (pid === fr.poss_player ? 2.4 : 1.2);
    ctx.strokeStyle = (pid === pinnedId) ? '#f2c94c' : (pl.keeper ? '#000' : '#fff');
    ctx.stroke();

    // Shirt number
    ctx.fillStyle = '#fff';
    ctx.font = `bold ${Math.max(9, Math.round(rBase * 0.95))}px ui-monospace, monospace`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(String(pl.shirt), px, py + 0.5);
    ctx.textAlign = 'left';
    ctx.textBaseline = 'alphabetic';

    // Tiny intent label under player
    if (layers.offball && intentName !== 'none') {
      ctx.font = '9px ui-monospace, monospace';
      ctx.fillStyle = INTENT_COLORS[intentName] || '#fff';
      ctx.textAlign = 'center';
      ctx.fillText(intentName.toUpperCase(), px, py + rBase + 11);
      ctx.textAlign = 'left';
    }
  });

  // Ball (radius grows slightly with height y)
  const [bx, by] = toPx(fr.ball[0], fr.ball[2]);
  const ballR = 4.2 + Math.min(Math.max(fr.ball[1], 0), 6) * 0.9;
  ctx.beginPath();
  ctx.arc(bx, by, ballR, 0, Math.PI * 2);
  ctx.fillStyle = '#ffffff';
  ctx.fill();
  ctx.strokeStyle = '#111';
  ctx.lineWidth = 1.4;
  ctx.stroke();

  updatePanels(fr, dec);
}

function updatePanels(fr, dec) {
  document.getElementById('clockText').textContent = fmtClock(fr.clock);
  const phaseName = ENUMS.phase[fr.phase] || '?';
  document.getElementById('frameInfo').textContent =
    `t${fr.t} | ${phaseName}${fr.in_play ? '' : ' (dead)'} | spell #${fr.spell} | ball y=${fr.ball[1].toFixed(1)}m`;
  document.getElementById('replayCmd').textContent =
    `./run.sh view3d --seed ${META.seed} --clock-rate ${META.clock_rate} --home ${META.home_quality} --away ${META.away_quality}` +
    (META.exp ? ` --exp ${META.exp}` : '') + `  # tick ${fr.t}`;

  // On-ball decision card
  const decBody = document.getElementById('decBody');
  const decTick = document.getElementById('decTick');
  if (!dec) {
    decTick.textContent = '';
    decBody.textContent = 'No decision yet';
  } else {
    const pl = PLAYERS[dec.p];
    decTick.textContent = `t${dec.t} (${fmtClock(dec.clock)})`;
    const exSectors = dec.exit_mask ? dec.exit_mask.toString(2).replace(/0/g, '').length : 0;
    let html = `<div style="margin-bottom:4px;color:var(--text);font-weight:700;">#${pl.shirt} ${pl.role} ${pl.name}</div>`;
    html += `<div class="kv"><span>press / time_free / opp_d</span><span>${dec.press.toFixed(1)} / ${dec.time_free.toFixed(2)}s / ${dec.opp_d.toFixed(1)}m</span></div>`;
    html += `<div class="kv"><span>safe exits >=0.85 / sectors</span><span>${dec.n_safe85} / ${exSectors} angles</span></div>`;
    html += `<div class="kv"><span>live runners (behind / box)</span><span>${dec.behind_runners} / ${dec.box_runners}</span></div>`;
    html += '<div style="margin-top:5px;">';
    (dec.options || []).forEach((opt, idx) => {
      const act = (ENUMS.action[opt.a] || '?').toLowerCase();
      const tg = opt.tg >= 0 ? ` -> #${PLAYERS[opt.tg].shirt}` : '';
      const cls = idx === dec.chosen ? 'opt-row chosen' : 'opt-row';
      const wPct = Math.round((opt.w || 0) * 100);
      html += `<div class="${cls}"><span>${idx === dec.chosen ? '> ' : '  '}${act}${tg}${opt.ft ? ' (1st)' : ''}</span>` +
        `<span>${opt.sc.toFixed(3)}</span><span>ok ${opt.ok.toFixed(2)}</span>` +
        `<div class="wbar"><div style="width:${wPct}%"></div></div></div>`;
    });
    html += '</div>';
    decBody.innerHTML = html;
  }

  // Pinned player card
  const pinBody = document.getElementById('pinBody');
  const pinClear = document.getElementById('pinClear');
  if (pinnedId < 0 || !fr.p[pinnedId]) {
    pinClear.textContent = '';
    pinBody.textContent = 'Click any player on the pitch to inspect their off-ball state.';
  } else {
    pinClear.textContent = '[unpin]';
    pinClear.onclick = () => { pinnedId = -1; draw(); };
    const pl = PLAYERS[pinnedId];
    const row = fr.p[pinnedId];
    const spd = Math.hypot(row[2], row[3]);
    const stDist = Math.hypot(row[0] - row[14], row[1] - row[15]);
    const tgDist = Math.hypot(row[0] - row[16], row[1] - row[17]);
    const mk = row[10] >= 0 ? `#${PLAYERS[row[10]].shirt} ${PLAYERS[row[10]].role}` : '-';
    const chaseNames = ['none', 'primary', 'support', 'second'];
    pinBody.innerHTML =
      `<div style="margin-bottom:4px;color:var(--text);font-weight:700;">#${pl.shirt} ${pl.role} ${pl.name} (${META.teams[pl.team].short})</div>` +
      `<div class="kv"><span>errand / off-ball</span><span>${ENUMS.errand[row[8]] || '?'} / ${ENUMS.off_ball[row[9]] || '?'}</span></div>` +
      `<div class="kv"><span>chase / marking</span><span>${chaseNames[row[11]] || '-'} / ${mk}</span></div>` +
      `<div class="kv"><span>anim / speed</span><span>${ENUMS.anim[row[7]] || '?'} / ${spd.toFixed(1)} m/s</span></div>` +
      `<div class="kv"><span>stamina / burst</span><span>${(row[12]*100).toFixed(0)}% / ${(row[13]*100).toFixed(0)}%</span></div>` +
      `<div class="kv"><span>off station / off target</span><span>${stDist.toFixed(1)} m / ${tgDist.toFixed(1)} m</span></div>` +
      `<div class="kv"><span>max visible belief err</span><span>${(row[18] || 0).toFixed(2)} m</span></div>`;
  }
}

// Click to pin nearest player
canvas.addEventListener('click', (ev) => {
  const rect = canvas.getBoundingClientRect();
  const mx = ev.clientX - rect.left;
  const my = ev.clientY - rect.top;
  const fr = interpFrame(playhead);
  let best = -1, bestD = 22;
  fr.p.forEach((row, pid) => {
    if (!row) return;
    const [px, py] = toPx(row[0], row[1]);
    const d = Math.hypot(px - mx, py - my);
    if (d < bestD) { bestD = d; best = pid; }
  });
  pinnedId = best;
  draw();
});

// Transport controls
const playBtn = document.getElementById('playBtn');
function togglePlay() {
  playing = !playing;
  playBtn.textContent = playing ? 'Pause [Space]' : 'Play [Space]';
  lastTs = null;
}
playBtn.onclick = togglePlay;
document.getElementById('stepBack').onclick = () => { playing = false; playhead = Math.max(0, Math.floor(playhead) - 1); scrubber.value = playhead; draw(); };
document.getElementById('stepFwd').onclick = () => { playing = false; playhead = Math.min(FRAMES.length - 1, Math.floor(playhead) + 1); scrubber.value = playhead; draw(); };
document.getElementById('jumpBack').onclick = () => { playhead = Math.max(0, playhead - 3 * HZ); scrubber.value = playhead; draw(); };
document.getElementById('jumpFwd').onclick = () => { playhead = Math.min(FRAMES.length - 1, playhead + 3 * HZ); scrubber.value = playhead; draw(); };
document.querySelectorAll('.spd').forEach(btn => {
  btn.onclick = () => {
    speed = parseFloat(btn.dataset.spd);
    document.querySelectorAll('.spd').forEach(b => b.classList.toggle('active', b === btn));
  };
});
scrubber.addEventListener('input', () => { playhead = parseFloat(scrubber.value); draw(); });

document.addEventListener('keydown', (ev) => {
  if (ev.key === ' ') { ev.preventDefault(); togglePlay(); }
  else if (ev.key === ',') { document.getElementById('stepBack').click(); }
  else if (ev.key === '.') { document.getElementById('stepFwd').click(); }
  else if (ev.key === '[') { document.getElementById('jumpBack').click(); }
  else if (ev.key === ']') { document.getElementById('jumpFwd').click(); }
  else {
    const def = LAYER_DEFS.find(d => d[0] === ev.key);
    if (def) {
      const btn = layerBox.querySelector(`[data-id="${def[1]}"]`);
      if (btn) btn.click();
    }
  }
});

function loop(ts) {
  if (playing && FRAMES.length > 1) {
    if (lastTs !== null) {
      const dt = Math.min((ts - lastTs) / 1000, 0.1);
      playhead += dt * HZ * speed;
      if (playhead >= FRAMES.length - 1) {
        playhead = FRAMES.length - 1;
        playing = false;
        playBtn.textContent = 'Play [Space]';
      }
      scrubber.value = playhead;
      draw();
    }
    lastTs = ts;
  }
  requestAnimationFrame(loop);
}

resize();
requestAnimationFrame(loop);
</script>
</body>
</html>
"""


def build_moments(tape: dict) -> list[dict]:
    meta = tape["meta"]
    enums = tape["enums"]
    ev_names = enums["ev"]
    players = meta["players"]
    teams = meta["teams"]
    moments: list[dict] = []

    # Goals, shots, flank switches
    for e in tape["events"]:
        ev = ev_names[int(e["ev"])]
        t = int(e["t"])
        clk = float(e.get("clock", 0.0))
        if ev == "goal":
            tm = int(e["team"])
            pid = int(e["p"])
            moments.append({
                "t": t, "clock": clk, "cat": "goal", "tag": "GOAL",
                "label": f"{teams[tm]['short']} #{players[pid]['shirt']} ({e.get('score_h',0)}-{e.get('score_a',0)})",
            })
        elif ev == "shot" and not bool(e.get("goal", False)):
            tm = int(e["team"])
            pid = int(e["p"])
            fate = str(e.get("fate", "shot"))
            miss = e.get("frame_miss_m")
            miss_s = f", miss {miss:.2f}m" if (miss is not None and not bool(e.get("on_target", False))) else ""
            moments.append({
                "t": t, "clock": clk, "cat": "shot", "tag": "SHOT",
                "label": f"{teams[tm]['short']} #{players[pid]['shirt']} {e.get('dist',0):.0f}m xG0={e.get('xg_base',0):.2f} ({fate}{miss_s})",
            })
        elif ev == "pass_attempt":
            fz, tz = e["from"][2], e["to"][2]
            if abs(tz - fz) >= 26.0 and fz * tz < 0.0:
                tm = int(e["team"])
                pid = int(e["p"])
                moments.append({
                    "t": t, "clock": clk, "cat": "switch", "tag": "SWCH",
                    "label": f"{teams[tm]['short']} #{players[pid]['shirt']} {abs(tz - fz):.0f}m switch",
                })

    # Uncanny anomalies via tape_report
    analysis = tape_report.analyze_tape(tape)
    seen_unc: dict[str, int] = {}
    for u in analysis["uncanny_moments"]:
        k = u["kind"]
        if k in seen_unc and u["t"] - seen_unc[k] < 360:
            continue
        seen_unc[k] = u["t"]
        clk = u["t"] / 60.0 * float(meta["clock_rate"])
        moments.append({
            "t": int(u["t"]), "clock": clk, "cat": "uncanny", "tag": k[:4].upper(),
            "label": u["msg"],
        })

    moments.sort(key=lambda m: m["t"])
    return moments


def main() -> int:
    ap = argparse.ArgumentParser(description="Build an interactive HTML5 2D tactical scrubber from a Match Tape.")
    ap.add_argument("tape", help="Path to a .tape.json file")
    ap.add_argument("-o", "--out", default="", help="Output HTML path (default: <tape>.html)")
    args = ap.parse_args()

    with open(args.tape, encoding="utf-8") as f:
        tape = json.load(f)
    moments = build_moments(tape)
    out_path = args.out or (args.tape[:-10] + ".html" if args.tape.endswith(".tape.json") else args.tape + ".html")
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    html = (HTML_TEMPLATE
            .replace("__TAPE_JSON__", json.dumps(tape, separators=(",", ":")))
            .replace("__MOMENTS_JSON__", json.dumps(moments, separators=(",", ":"))))
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(html)
    print(f"wrote {out_path} ({len(tape['frames'])} frames, {len(moments)} moments, {os.path.getsize(out_path) // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
