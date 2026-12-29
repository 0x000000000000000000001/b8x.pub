#!/usr/bin/env node
// Generate dark Neon DSO SVG bar charts for b8x/README.md (matching gopurs, mu, purlog, polypurs).
// Supports --check to verify generated SVGs and README.md ?v=<sha8> cache-busting refs are in sync.
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../", import.meta.url));
const README_PATH = join(ROOT, "README.md");
const OUT_DIR = join(ROOT, "docs/assets");
const checkOnly = process.argv.includes("--check");
if (!checkOnly) mkdirSync(OUT_DIR, { recursive: true });

// Neon DSO phosphor palette (best green -> lime -> yellow -> orange -> worst red)
const NEON_PALETTE = {
  green:  { stroke0: "#28CA90", stroke1: "#63F5BF", fill0: "#14523E", fill1: "#30D99B", glow: "#3AE8A7", text: "#73F7C4" },
  lime:   { stroke0: "#82CE26", stroke1: "#BFF74A", fill0: "#2E4A11", fill1: "#90DF2E", glow: "#A3E635", text: "#C8F57A" },
  yellow: { stroke0: "#DFAD12", stroke1: "#FDE047", fill0: "#4F390B", fill1: "#EAB308", glow: "#FACC15", text: "#FDE68A" },
  orange: { stroke0: "#E87622", stroke1: "#FCAF5B", fill0: "#54260D", fill1: "#F2802E", glow: "#FB923C", text: "#FDBA74" },
  red:    { stroke0: "#E44B4B", stroke1: "#FF8080", fill0: "#56181E", fill1: "#F04B4B", glow: "#F87171", text: "#FCA5A5" },
};

const DSO_THEME = {
  bgCenter: "#0E1822",
  bgEdge: "#080D13",
  border: "#1E3245",
  innerBorder: "#2D4A64",
  bracket: "#3F6485",
  subGrid: "#0F1C28",
  gridMajor: "#1B2F42",
  gridHoriz: "#132231",
  crosshair: "#2D4A64",
  axisLine: "#2C4862",
  tickMajor: "#4D7396",
  tickMinor: "#284158",
  trackFill: "#0A121B",
  trackStroke: "#172838",
  axisText: "#7B9AB6",
  captionText: "#6E8DA8",
  label: "#C4D5E5",
  labelBold: "#F3F9FF",
  valueMuted: "#BACDE0",
  refLine: "#E6F6FF",
  refGlow: "#38BDF8",
  refBadgeBg: "#0B1D2C",
  refBadgeStroke: "#52C7FA",
  refText: "#E8F8FF",
  fillOp0: "0.28",
  fillOp1: "0.46",
  fillOp0Bold: "0.35",
  fillOp1Bold: "0.56",
  glowOp: "0.58",
  glowOpBold: "0.80",
  sheenOp: "0.20",
  valBackdrop: "#0A121B",
};

const CHARTS = [
  {
    id: "bench-page-latency",
    ariaLabel: "Page response latency: b8x PureScript event-sourced (70 microseconds) vs Legacy WordPress (5 seconds), log scale (lower is better)",
    unit: "ms",
    title: "Page response time",
    caption: "load test",
    forceLog: true,
    rows: [
      { label: "b8x (PureScript)", value: 0.07, display: "70 µs (71,400× faster)" },
      { label: "Legacy (WordPress)", value: 5000, display: "~5 s" },
    ],
  },
  {
    id: "bench-concurrency",
    ariaLabel: "Sustained concurrency: b8x PureScript event-sourced (1,500 reqs/sec) vs Legacy WordPress (10 users/sec) (higher is better)",
    unit: "req/s",
    title: "Sustained throughput",
    caption: "higher is better",
    higherIsBetter: true,
    forceLinear: true,
    rows: [
      { label: "b8x (PureScript)", value: 1500, display: "1,500 reqs/sec (150×)" },
      { label: "Legacy (WordPress)", value: 10, display: "10 users/sec (max)" },
    ],
  },
  {
    id: "bench-polyglot-ipc",
    ariaLabel: "Warm local Unix-socket RPC latency across b8x active octopurs workers: Go (0.05 ms), Rust (0.06 ms), PHP (0.09 ms) (lower is better)",
    unit: "ms",
    title: "Warm UDS worker RPC",
    caption: "mean of 200 calls",
    rows: [
      { label: "@Go (HTML excerpt)", value: 0.051, display: "0.05 ms" },
      { label: "@Rust (xxhash64 ETag)", value: 0.059, display: "0.06 ms" },
      { label: "@PHP (PASETO v3.local)", value: 0.088, display: "0.09 ms" },
    ],
  },
  {
    id: "bench-compile-b8x",
    ariaLabel: "Cold compilation time on b8x (2,711 modules, Test.Main): purjs, phpurs, gopurs, octopurs 4-runtime polyglot, and upstream purs JS (lower is better)",
    unit: "s",
    title: "Cold build (2,711 mod.)",
    caption: "polypurs · M4 Pro",
    forceLinear: true,
    highlight: "4 runtimes, octopurs",
    rows: [
      { label: "JS, purjs --dev", value: 0.52, display: "0.52 s" },
      { label: "JS, purjs", value: 3.34, display: "3.34 s" },
      { label: "PHP, phpurs", value: 5.87, display: "5.87 s" },
      { label: "Go, gopurs --dev", value: 5.96, display: "5.96 s" },
      { label: "4 runtimes, octopurs --dev", value: 7.86, display: "7.86 s" },
      { label: "4 runtimes, octopurs", value: 12.09, display: "12.09 s" },
      { label: "Go, gopurs", value: 14.20, display: "14.20 s" },
      { label: "JS, purs (official)", value: 25.92, display: "25.92 s" },
    ],
  },
  {
    id: "bench-compile-octopurs-inc",
    ariaLabel: "Multi-tier octopurs --dev 1-file incremental edits vs cold 4-runtime build on b8x (2,711 modules, 0 ms early cutoff on untouched targets) (lower is better)",
    unit: "s",
    title: "octopurs --dev (4 runtimes)",
    caption: "0 ms slice cache",
    forceLinear: true,
    rows: [
      { label: "Edit PHP worker FFI", value: 0.196, display: "196 ms" },
      { label: "Edit Go worker FFI", value: 0.454, display: "454 ms" },
      { label: "Edit Rust worker FFI", value: 0.651, display: "651 ms" },
      { label: "Edit JS entry (Test.Main)", value: 0.781, display: "781 ms" },
      { label: "Edit JS shared utility", value: 0.791, display: "791 ms" },
      { label: "Edit JS ↔ Rust boundary", value: 3.25, display: "3.25 s" },
      { label: "Cold build (all 4 runtimes)", value: 7.86, display: "7.86 s" },
    ],
  },
];

const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

function hasPartialCoverage(label) {
  const m = label.match(/\((\d+)\/(\d+)\)/);
  return Boolean(m && Number(m[1]) < Number(m[2]));
}

function fmtTick(v, isRatio) {
  if (v === 0) return "0";
  if (v >= 1000 && Number.isInteger(v)) return String(v);
  if (v >= 1) return Number(v.toPrecision(3)).toString();
  return Number(v.toPrecision(2)).toString();
}

function fitLinearAxis(maxVal, plotWidth, labelReservePx, refValue = 0) {
  const needed = Math.max(maxVal, refValue);
  const barFracMax = Math.max(0.45, (plotWidth - labelReservePx) / plotWidth);
  const minAxisMax = needed / barFracMax;
  const mag = 10 ** Math.floor(Math.log10(minAxisMax));
  const candidates = [1, 2, 2.5, 5, 10];
  let best = null;
  for (const mult of [0.1, 0.2, 0.25, 0.5, 1, 2, 2.5, 5]) {
    const step = Number((mag * mult).toPrecision(10));
    const count = Math.ceil(minAxisMax / step);
    if (count >= 4 && count <= 7) {
      const axisMax = Number((count * step).toPrecision(10));
      const ticks = [];
      for (let i = 0; i <= count; i++) ticks.push(Number((i * step).toPrecision(10)));
      best = { axisMax, ticks };
      break;
    }
  }
  if (!best) {
    for (const c of candidates) {
      const step = Number((mag * c * 0.2).toPrecision(10));
      const count = Math.ceil(minAxisMax / step);
      if (count >= 3 && count <= 8) {
        const axisMax = Number((count * step).toPrecision(10));
        const ticks = [];
        for (let i = 0; i <= count; i++) ticks.push(Number((i * step).toPrecision(10)));
        best = { axisMax, ticks };
        break;
      }
    }
  }
  if (!best) {
    const step = mag * 2;
    const count = Math.ceil(minAxisMax / step);
    const axisMax = Number((count * step).toPrecision(10));
    const ticks = [];
    for (let i = 0; i <= count; i++) ticks.push(Number((i * step).toPrecision(10)));
    best = { axisMax, ticks };
  }
  return {
    isLog: false,
    ticks: best.ticks,
    axisMax: best.axisMax,
    toX: (v) => (v / best.axisMax) * plotWidth,
  };
}

function fitLogAxis(minVal, maxVal, plotWidth, labelReservePx) {
  const niceLogPoints = [];
  for (let exp = -5; exp <= 7; exp++) {
    niceLogPoints.push(10 ** exp);
    niceLogPoints.push(3 * 10 ** exp);
  }
  let floorVal = niceLogPoints[0];
  for (const p of niceLogPoints) {
    if (Math.log10(minVal) - Math.log10(p) >= 0.20) floorVal = p;
  }
  const logMin = Math.log10(floorVal);
  const barFracMax = Math.max(0.45, (plotWidth - labelReservePx) / plotWidth);
  const reqLogMax = logMin + (Math.log10(maxVal) - logMin) / barFracMax;

  let ceilVal = 10 ** Math.ceil(reqLogMax);
  for (const p of niceLogPoints) {
    if (Math.log10(p) >= reqLogMax) {
      ceilVal = p;
      break;
    }
  }
  const useDecadesOnly = Math.log10(ceilVal) - logMin > 3.6;
  if (useDecadesOnly) {
    floorVal = 10 ** Math.floor(Math.log10(minVal));
    if (Math.log10(minVal) - Math.log10(floorVal) < 0.15) floorVal /= 10;
    const lm = Math.log10(floorVal);
    const rlm = lm + (Math.log10(maxVal) - lm) / barFracMax;
    ceilVal = 10 ** Math.ceil(rlm);
  }

  const finalLogMin = Math.log10(floorVal);
  const finalLogMax = Math.log10(ceilVal);
  const ticks = useDecadesOnly
    ? niceLogPoints.filter((p) => {
        const lp = Math.log10(p);
        return Math.abs(lp - Math.round(lp)) < 1e-6 && lp >= finalLogMin - 1e-6 && lp <= finalLogMax + 1e-6;
      })
    : niceLogPoints.filter((p) => {
        const lp = Math.log10(p);
        return lp >= finalLogMin - 1e-6 && lp <= finalLogMax + 1e-6;
      });

  return {
    isLog: true,
    ticks,
    axisMin: floorVal,
    axisMax: ceilVal,
    toX: (v) => ((Math.log10(v) - finalLogMin) / (finalLogMax - finalLogMin)) * plotWidth,
  };
}

// Color rule:
//   Lower is better: t = ((v - min) / max) linearly, or log-normalized * ((max - min) / max).
//   Higher is better: symmetric around max -> best (max) maps to t = 0 (green), worst (min) maps to (max - min) / max.
function assignColor(v, minVal, maxVal, isLog = false, higherIsBetter = false) {
  if (maxVal <= minVal || maxVal <= 0) return "green";
  const span = (maxVal - minVal) / maxVal;
  let rawT;
  if (higherIsBetter) {
    rawT = isLog && minVal > 0 && v > 0
      ? ((Math.log10(maxVal) - Math.log10(v)) / (Math.log10(maxVal) - Math.log10(minVal))) * span
      : (maxVal - v) / maxVal;
  } else {
    rawT = isLog && minVal > 0 && v > 0
      ? ((Math.log10(v) - Math.log10(minVal)) / (Math.log10(maxVal) - Math.log10(minVal))) * span
      : (v - minVal) / maxVal;
  }
  const t = Math.max(0, rawT);
  if (t < 0.2) return "green";
  if (t < 0.4) return "lime";
  if (t < 0.6) return "yellow";
  if (t < 0.8) return "orange";
  return "red";
}

function buildMinorTicks(axis) {
  const majorXs = axis.ticks.map((t) => axis.toX(t));
  const nearMajor = (x) => majorXs.some((mx) => Math.abs(mx - x) < 1.5);
  const minors = [];
  if (axis.isLog) {
    const logMin = Math.log10(axis.axisMin);
    const logMax = Math.log10(axis.axisMax);
    for (let exp = Math.floor(logMin); exp <= Math.ceil(logMax); exp++) {
      for (let m = 2; m <= 9; m++) {
        const val = m * 10 ** exp;
        const lv = Math.log10(val);
        if (lv > logMin + 1e-6 && lv < logMax - 1e-6) {
          const x = axis.toX(val);
          if (!nearMajor(x)) minors.push({ x, mid: m === 5 });
        }
      }
    }
  } else {
    for (let i = 0; i < axis.ticks.length - 1; i++) {
      const t0 = axis.ticks[i];
      const t1 = axis.ticks[i + 1];
      const x0 = axis.toX(t0);
      const x1 = axis.toX(t1);
      const spanPx = x1 - x0;
      if (spanPx < 24) continue;
      const step = t1 - t0;
      const firstDigit = Number(step.toExponential()[0]);
      const divs = spanPx < 52 ? 2 : firstDigit === 2 || firstDigit === 4 || firstDigit === 8 ? 4 : 5;
      for (let k = 1; k < divs; k++) {
        const x = x0 + (spanPx * k) / divs;
        if (!nearMajor(x)) minors.push({ x, mid: divs % 2 === 0 && k === divs / 2 });
      }
    }
  }
  return minors;
}

function renderSvg(spec) {
  const th = DSO_THEME;
  const higher = Boolean(spec.higherIsBetter);
  const rows = [...spec.rows].sort((a, b) => (higher ? b.value - a.value : a.value - b.value));
  const vals = rows.map((r) => r.value);
  const minVal = Math.min(...vals);
  const maxVal = Math.max(...vals);
  const isLog = spec.forceLinear ? false : Boolean(spec.forceLog) || (minVal > 0 && maxVal / minVal > 40);
  const isRatio = spec.unit === "x";
  const fullCaption = [spec.caption, isLog ? "log scale" : ""].filter(Boolean).join(" · ");

  const width = 860;
  const padTop = spec.title ? 40 : 24;
  const padBottom = 42;
  const compact = rows.length >= 10;
  const rowPitch = compact ? 34 : 40;
  const barHeight = compact ? 20 : 24;
  const maxLabelChars = Math.max(...rows.map((r) => r.label.length), spec.title ? spec.title.length : 0);
  const plotLeft = maxLabelChars > 24 ? Math.ceil(maxLabelChars * 7.2 + 26) : 204;
  const plotWidth = 832 - plotLeft;
  const plotRight = plotLeft + plotWidth;
  const rowsHeight = rows.length * rowPitch;
  const height = padTop + rowsHeight + padBottom;
  const axisY = padTop + rowsHeight + 6;
  const gridTop = padTop - 4;

  const maxRow = rows.reduce((acc, r) => (r.value > acc.value ? r : acc), rows[0]);
  const maxValStr = maxRow.display || `${maxRow.value} ${spec.unit}`;
  const labelReservePx = maxValStr.length * 7.8 + 30;
  const axis = isLog
    ? fitLogAxis(minVal, maxVal, plotWidth, labelReservePx)
    : fitLinearAxis(maxVal, plotWidth, labelReservePx, spec.refValue || 0);
  const minorTicks = buildMinorTicks(axis);

  const completeRows = rows.filter((r) => !hasPartialCoverage(r.label));
  const colorMinVal = completeRows.length > 0 ? Math.min(...completeRows.map((r) => r.value)) : minVal;
  const colorMaxVal = completeRows.length > 0 ? Math.max(...completeRows.map((r) => r.value)) : maxVal;
  const firstCompleteIdx = rows.findIndex((r) => !hasPartialCoverage(r.label));
  const firstBoldIdx = spec.highlight
    ? rows.findIndex((r) => r.label === spec.highlight)
    : firstCompleteIdx >= 0
      ? firstCompleteIdx
      : 0;
  const coloredRows = rows.map((r, i) => ({
    ...r,
    color: assignColor(r.value, colorMinVal, colorMaxVal, isLog, higher),
    bold: i === firstBoldIdx,
  }));

  const font = `-apple-system, BlinkMacSystemFont, 'Segoe UI', Helvetica, Arial, sans-serif`;
  const mono = `ui-monospace, SFMono-Regular, 'SF Mono', Menlo, Consolas, monospace`;

  const defs = [
    `    <radialGradient id="dso-bg" cx="55%" cy="45%" r="72%">`,
    `      <stop offset="0%" stop-color="${th.bgCenter}"/>`,
    `      <stop offset="100%" stop-color="${th.bgEdge}"/>`,
    `    </radialGradient>`,
    `    <clipPath id="panel-clip">`,
    `      <rect x="1" y="1" width="${width - 2}" height="${height - 2}" rx="11.5"/>`,
    `    </clipPath>`,
    `    <pattern id="dso-subgrid" x="${plotLeft}" y="${padTop}" width="${rowPitch}" height="${rowPitch}" patternUnits="userSpaceOnUse">`,
    `      <path d="M ${rowPitch} 0 L 0 0 0 ${rowPitch}" fill="none" stroke="${th.subGrid}" stroke-width="0.75"/>`,
    `    </pattern>`,
    `    <filter id="neon-glow" filterUnits="userSpaceOnUse" x="0" y="0" width="${width}" height="${height}">`,
    `      <feGaussianBlur stdDeviation="3.4"/>`,
    `    </filter>`,
    `    <filter id="neon-glow-strong" filterUnits="userSpaceOnUse" x="0" y="0" width="${width}" height="${height}">`,
    `      <feGaussianBlur stdDeviation="4.6"/>`,
    `    </filter>`,
    `    <filter id="ref-glow" filterUnits="userSpaceOnUse" x="0" y="0" width="${width}" height="${height}">`,
    `      <feGaussianBlur stdDeviation="2.4"/>`,
    `    </filter>`,
  ];

  const usedColors = [...new Set(coloredRows.map((r) => r.color))];
  for (const c of usedColors) {
    const p = NEON_PALETTE[c];
    defs.push(
      `    <linearGradient id="fill-${c}" x1="0%" y1="0%" x2="100%" y2="0%">`,
      `      <stop offset="0%" stop-color="${p.fill0}" stop-opacity="${th.fillOp0}"/>`,
      `      <stop offset="100%" stop-color="${p.fill1}" stop-opacity="${th.fillOp1}"/>`,
      `    </linearGradient>`,
      `    <linearGradient id="fill-${c}-bold" x1="0%" y1="0%" x2="100%" y2="0%">`,
      `      <stop offset="0%" stop-color="${p.fill0}" stop-opacity="${th.fillOp0Bold}"/>`,
      `      <stop offset="100%" stop-color="${p.fill1}" stop-opacity="${th.fillOp1Bold}"/>`,
      `    </linearGradient>`,
      `    <linearGradient id="stroke-${c}" x1="0%" y1="0%" x2="100%" y2="0%">`,
      `      <stop offset="0%" stop-color="${p.stroke0}"/>`,
      `      <stop offset="100%" stop-color="${p.stroke1}"/>`,
      `    </linearGradient>`,
    );
  }

  const bOff = 9;
  const bLen = 10;
  const brackets = [
    `M ${bOff} ${bOff + bLen} V ${bOff} H ${bOff + bLen}`,
    `M ${width - bOff - bLen} ${bOff} H ${width - bOff} V ${bOff + bLen}`,
    `M ${bOff} ${height - bOff - bLen} V ${height - bOff} H ${bOff + bLen}`,
    `M ${width - bOff - bLen} ${height - bOff} H ${width - bOff} V ${height - bOff - bLen}`,
  ].join(" ");

  const graticule = [
    `  <rect x="1" y="1" width="${width - 2}" height="${height - 2}" fill="url(#dso-subgrid)" clip-path="url(#panel-clip)"/>`,
  ];
  for (let i = 1; i < rows.length; i++) {
    const y = padTop + i * rowPitch;
    graticule.push(
      `  <line x1="20" y1="${y.toFixed(1)}" x2="${plotRight}" y2="${y.toFixed(1)}" stroke="${th.gridHoriz}" stroke-width="0.9"/>`,
    );
  }

  const unitSuffix = isRatio ? "x" : ` ${spec.unit}`;
  const axisElements = [];
  let firstTickLabel = "";
  for (let idx = 0; idx < axis.ticks.length; idx++) {
    const tick = axis.ticks[idx];
    const isFirst = idx === 0;
    const isLast = idx === axis.ticks.length - 1;
    const x = plotLeft + axis.toX(tick);
    const anchor = isLast ? "end" : "middle";
    const tickLabel = `${fmtTick(tick, isRatio)}${isLast ? unitSuffix : ""}`;
    if (isFirst) firstTickLabel = tickLabel;

    if (isFirst) {
      graticule.push(
        `  <line x1="${x.toFixed(1)}" y1="${gridTop}" x2="${x.toFixed(1)}" y2="${axisY}" stroke="${th.axisLine}" stroke-width="1.2"/>`,
      );
    } else {
      graticule.push(
        `  <line x1="${x.toFixed(1)}" y1="${gridTop}" x2="${x.toFixed(1)}" y2="${axisY}" stroke="${th.gridMajor}" stroke-width="0.95"/>`,
      );
      for (let r = 1; r < rows.length; r++) {
        const cy = padTop + r * rowPitch;
        graticule.push(
          `  <path d="M ${(x - 2.5).toFixed(1)} ${cy.toFixed(1)} H ${(x + 2.5).toFixed(1)} M ${x.toFixed(1)} ${(cy - 2.5).toFixed(1)} V ${(cy + 2.5).toFixed(1)}" stroke="${th.crosshair}" stroke-width="0.9"/>`,
        );
      }
    }

    axisElements.push(
      `  <line x1="${x.toFixed(1)}" y1="${(axisY - 4.5).toFixed(1)}" x2="${x.toFixed(1)}" y2="${(axisY + 4.5).toFixed(1)}" stroke="${th.tickMajor}" stroke-width="1.15"/>`,
      `  <text x="${x.toFixed(1)}" y="${axisY + 19}" text-anchor="${anchor}" font-family="${mono}" font-size="11" fill="${th.axisText}">${esc(tickLabel)}</text>`,
    );
  }

  axisElements.push(
    `  <line x1="${plotLeft}" y1="${axisY}" x2="${plotRight}" y2="${axisY}" stroke="${th.axisLine}" stroke-width="1"/>`,
  );
  for (const mt of minorTicks) {
    const mx = plotLeft + mt.x;
    const tickH = mt.mid ? 4.5 : 2.8;
    axisElements.push(
      `  <line x1="${mx.toFixed(1)}" y1="${(axisY - tickH).toFixed(1)}" x2="${mx.toFixed(1)}" y2="${(axisY + (mt.mid ? 2.5 : 1.5)).toFixed(1)}" stroke="${th.tickMinor}" stroke-width="${mt.mid ? "1" : "0.8"}"/>`,
    );
  }
  for (let i = 0; i < rows.length; i++) {
    const cy = padTop + i * rowPitch + rowPitch / 2;
    axisElements.push(
      `  <line x1="${plotLeft - 5}" y1="${cy.toFixed(1)}" x2="${plotLeft}" y2="${cy.toFixed(1)}" stroke="${th.tickMajor}" stroke-width="1"/>`,
    );
  }

  if (fullCaption) {
    const firstTickHalfW = firstTickLabel.length * 3.4;
    const captionX = plotLeft - Math.max(18, Math.ceil(firstTickHalfW + 11));
    axisElements.push(
      `  <text x="${captionX}" y="${axisY + 19}" text-anchor="end" font-family="${mono}" font-size="10" fill="${th.captionText}">${esc(fullCaption)}</text>`,
    );
  }

  const headerElements = [];
  if (spec.title) {
    headerElements.push(
      `  <text x="${plotLeft - 14}" y="24" text-anchor="end" font-family="${font}" font-size="12" font-weight="600" letter-spacing="0.02em" fill="${th.labelBold}">${esc(spec.title)}</text>`,
    );
  }

  const bars = [];
  const rowTexts = [];
  const rx = compact ? 4.5 : 5;
  coloredRows.forEach((row, i) => {
    const p = NEON_PALETTE[row.color];
    const rowTop = padTop + i * rowPitch;
    const barY = rowTop + (rowPitch - barHeight) / 2;
    const textY = barY + barHeight / 2 + 4.3;
    const barW = Math.max(axis.toX(row.value), 10);
    const valStr = row.display || `${row.value} ${spec.unit}`;
    const valW = valStr.length * (compact ? 7.2 : 7.6);
    const fitsRight = plotLeft + barW + 11 + valW <= plotRight - 4;
    const valX = fitsRight ? plotLeft + barW + 11 : plotLeft + barW - 10;
    const valAnchor = fitsRight ? "start" : "end";

    bars.push(
      `  <rect x="${plotLeft}" y="${barY.toFixed(1)}" width="${plotWidth}" height="${barHeight}" rx="${rx}" fill="${th.trackFill}" fill-opacity="0.65" stroke="${th.trackStroke}" stroke-width="0.75"/>`,
      `  <rect x="${(plotLeft + 0.8).toFixed(1)}" y="${(barY + 0.8).toFixed(1)}" width="${(barW - 1.6).toFixed(1)}" height="${(barHeight - 1.6).toFixed(1)}" rx="${(rx - 0.5).toFixed(1)}" fill="none" stroke="${p.glow}" stroke-width="${row.bold ? "3.4" : "2.5"}" stroke-opacity="${row.bold ? th.glowOpBold : th.glowOp}" filter="url(#${row.bold ? "neon-glow-strong" : "neon-glow"})"/>`,
      `  <rect x="${(plotLeft + 0.8).toFixed(1)}" y="${(barY + 0.8).toFixed(1)}" width="${(barW - 1.6).toFixed(1)}" height="${(barHeight - 1.6).toFixed(1)}" rx="${(rx - 0.5).toFixed(1)}" fill="url(#fill-${row.color}${row.bold ? "-bold" : ""})"/>`,
    );
    if (barW > 18) {
      bars.push(
        `  <line x1="${(plotLeft + 5).toFixed(1)}" y1="${(barY + 2.3).toFixed(1)}" x2="${(plotLeft + barW - 5).toFixed(1)}" y2="${(barY + 2.3).toFixed(1)}" stroke="${p.stroke1}" stroke-opacity="${th.sheenOp}" stroke-width="0.9" stroke-linecap="round"/>`,
      );
    }
    bars.push(
      `  <rect x="${(plotLeft + 0.8).toFixed(1)}" y="${(barY + 0.8).toFixed(1)}" width="${(barW - 1.6).toFixed(1)}" height="${(barHeight - 1.6).toFixed(1)}" rx="${(rx - 0.5).toFixed(1)}" fill="none" stroke="url(#stroke-${row.color})" stroke-width="${row.bold ? "1.75" : "1.5"}"/>`,
    );

    rowTexts.push(
      `  <text x="${plotLeft - 14}" y="${textY.toFixed(1)}" text-anchor="end" font-family="${font}" font-size="${compact ? "12.5" : "13"}" font-weight="${row.bold ? "650" : "400"}" fill="${row.bold ? th.labelBold : th.label}">${esc(row.label)}</text>`,
      `  <text x="${valX.toFixed(1)}" y="${textY.toFixed(1)}" text-anchor="${valAnchor}" font-family="${mono}" font-size="${compact ? "12" : "12.5"}" font-weight="${row.bold ? "650" : "500"}" fill="${row.bold ? p.text : fitsRight ? th.valueMuted : th.labelBold}">${esc(valStr)}</text>`,
    );
  });

  return [
    `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" role="img" aria-label="${esc(spec.ariaLabel)}">`,
    `  <defs>`,
    ...defs,
    `  </defs>`,
    `  <rect x="0.5" y="0.5" width="${width - 1}" height="${height - 1}" rx="12" fill="url(#dso-bg)" stroke="${th.border}" stroke-width="1"/>`,
    ...graticule,
    `  <rect x="1.5" y="1.5" width="${width - 3}" height="${height - 3}" rx="11" fill="none" stroke="${th.innerBorder}" stroke-opacity="0.35" stroke-width="0.75"/>`,
    `  <path d="${brackets}" fill="none" stroke="${th.bracket}" stroke-width="1.1" stroke-linecap="square"/>`,
    ...axisElements,
    ...headerElements,
    ...bars,
    ...rowTexts,
    `</svg>`,
    "",
  ].join("\n");
}

const EXTERNAL_URL = /^(?:[a-z][a-z0-9+.-]*:|\/\/)/i;

function stampSvgReferences(markdown, readmePath, renderedSvgs) {
  const baseDir = dirname(readmePath);
  const hashCache = new Map();

  const sha8For = (absPath) => {
    if (hashCache.has(absPath)) return hashCache.get(absPath);
    let data = renderedSvgs.get(absPath);
    if (data === undefined) {
      if (!existsSync(absPath)) return null;
      data = readFileSync(absPath);
    }
    const sha8 = createHash("sha256").update(data).digest("hex").slice(0, 8);
    hashCache.set(absPath, sha8);
    return sha8;
  };

  const stampUrl = (rawUrl) => {
    if (!rawUrl || EXTERNAL_URL.test(rawUrl)) return rawUrl;
    const hashIdx = rawUrl.indexOf("#");
    const beforeHash = hashIdx >= 0 ? rawUrl.slice(0, hashIdx) : rawUrl;
    const hashPart = hashIdx >= 0 ? rawUrl.slice(hashIdx) : "";
    const queryIdx = beforeHash.indexOf("?");
    const cleanPath = queryIdx >= 0 ? beforeHash.slice(0, queryIdx) : beforeHash;
    const queryPart = queryIdx >= 0 ? beforeHash.slice(queryIdx + 1) : "";
    if (!/\.svg$/i.test(cleanPath)) return rawUrl;
    let decodedPath;
    try {
      decodedPath = decodeURIComponent(cleanPath);
    } catch {
      return rawUrl;
    }
    const absPath = decodedPath.startsWith("/")
      ? join(ROOT, decodedPath.slice(1))
      : resolve(baseDir, decodedPath);
    const sha8 = sha8For(absPath);
    if (!sha8) return rawUrl;
    const params = queryPart ? queryPart.split("&").filter((p) => p && !p.startsWith("v=")) : [];
    params.push(`v=${sha8}`);
    return `${cleanPath}?${params.join("&")}${hashPart}`;
  };

  const stampHtmlAttr = (tag, attrRe, isSrcset) =>
    tag.replace(attrRe, (full, prefix, quote, value) => {
      if (isSrcset) {
        const updated = value
          .split(",")
          .map((entry) =>
            entry.replace(/^(\s*)(\S+)([\s\S]*)$/, (_, lead, url, rest) => `${lead}${stampUrl(url)}${rest}`),
          )
          .join(",");
        return `${prefix}${quote}${updated}${quote}`;
      }
      return `${prefix}${quote}${stampUrl(value)}${quote}`;
    });

  const stampProse = (text) =>
    text
      .replace(/<source\b[^>]*>/gi, (tag) => stampHtmlAttr(tag, /(\bsrcset\s*=\s*)(["'])([^"']+)\2/gi, true))
      .replace(/<img\b[^>]*>/gi, (tag) => stampHtmlAttr(tag, /(\bsrc\s*=\s*)(["'])([^"']+)\2/gi, false))
      .replace(
        /(!\[[^\]]*\]\(\s*)(<)?([^)\s>]+)(>?)((?:\s+(?:"[^"]*"|'[^']*'))?\s*\))/g,
        (full, pre, open, url, close, post) => {
          const next = stampUrl(url);
          return next === url ? full : `${pre}${open || ""}${next}${close || ""}${post}`;
        },
      );

  const codePattern = /(^[ \t]*(`{3,}|~{3,})[^\n]*\n[\s\S]*?^[ \t]*\2[ \t]*(?:\n|$)|(`+)[^\n`]*?\3)/gm;
  let result = "";
  let lastIndex = 0;
  for (const match of markdown.matchAll(codePattern)) {
    result += stampProse(markdown.slice(lastIndex, match.index)) + match[0];
    lastIndex = match.index + match[0].length;
  }
  result += stampProse(markdown.slice(lastIndex));
  return result;
}

const renderedSvgs = new Map();
const staleSvgs = [];
for (const chart of CHARTS) {
  const fileName = `${chart.id}.svg`;
  const outPath = join(OUT_DIR, fileName);
  const rendered = renderSvg(chart);
  renderedSvgs.set(resolve(outPath), rendered);
  if (checkOnly) {
    const current = existsSync(outPath) ? readFileSync(outPath, "utf8") : "";
    if (current !== rendered) staleSvgs.push(fileName);
  } else {
    const current = existsSync(outPath) ? readFileSync(outPath, "utf8") : null;
    if (current !== rendered) writeFileSync(outPath, rendered);
  }
}

const currentReadme = readFileSync(README_PATH, "utf8");
const stampedReadme = stampSvgReferences(currentReadme, README_PATH, renderedSvgs);
if (checkOnly) {
  const readmeDrifted = stampedReadme !== currentReadme;
  if (staleSvgs.length > 0 || readmeDrifted) {
    if (staleSvgs.length > 0) {
      console.error(`README chart SVG drift detected (${staleSvgs.join(", ")}); run node tools/gen-readme-charts.mjs`);
    }
    if (readmeDrifted) {
      console.error("README.md SVG cache-busting query params (?v=<sha8>) are out of sync; run node tools/gen-readme-charts.mjs");
    }
    process.exit(1);
  }
  console.log(`README charts: ${CHARTS.length} SVGs and README.md cache-busting refs up to date.`);
} else {
  if (stampedReadme !== currentReadme) writeFileSync(README_PATH, stampedReadme);
  console.log(`Generated ${CHARTS.length} SVGs in ${OUT_DIR} and synced README.md cache-busting refs`);
}
