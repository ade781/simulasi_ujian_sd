#!/usr/bin/env node
'use strict';

// Zero-dependency Batch v6 coordinate, bounds, and Liang-Barsky/AABB clearance validator.

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const MAP_PATH = 'data/map/dusun_cimpon_expanded.json';
const CONFIG_PATH = 'src/shared/Config.luau';
const FISHING_BUILDER_PATH = 'src/server/MapBuilder/FishingSpotBuilder.luau';

const EPS = 1e-6;
const EXPECTED_STUDS_PER_METER = 4.25;
const EXPECTED_BOUNDS = { xMin: -55.0, xMax: 178.0, zMin: -75.0, zMax: 156.0 };
const TOKO_SATI_WIP_FENCE = {
  id: 'toko_mbak_sati_wip_fence',
  xMin: 64.0,
  xMax: 82.8,
  zMin: 67.4,
  zMax: 95.5,
  polygon: null,
};

const NEW_V6_IDS = [
  'balai_dusun_cimpon',
  'taman_bermain_dusun',
  'hamparan_sawah_besar',
  'jl_samas_timur_ext',
];

const PROTECTED_SPECS = [
  { id: 'toko_mbak_sati', fallback: { xMin: 64.0, xMax: 82.8, zMin: 75.8, zMax: 95.5 } },
  { id: 'toko_mbak_sati_latar_proyek', fallback: { xMin: 66.255, xMax: 82.0, zMin: 67.4, zMax: 75.8 } },
  { id: 'masjid_darussalam', fallback: { xMin: 46.5, xMax: 63.5, zMin: 37.5, zMax: 56.5 } },
  { id: 'sawah_kecil_nana', fallback: { xMin: 83.2, xMax: 94.0, zMin: 56.0, zMax: 75.5 } },
  { id: 'nana_pancing', fallback: null },
  { id: 'toko_putra_cell', fallback: null },
  { id: 'mie_ayam_merapi', aliases: ['mie_ayam_bakso_merapi_2'], fallback: null },
  { id: 'mie_ayam_merapi_belakang', optional: true, fallback: null },
  { id: 'jl_samas_kretek', fallback: { xMin: -52.0, xMax: 132.0, zMin: 95.5, zMax: 102.5 } },
];

function readText(rel) {
  return fs.readFileSync(path.join(ROOT_DIR, rel), 'utf8').replace(/^\uFEFF/, '');
}

function fileExists(rel) {
  return fs.existsSync(path.join(ROOT_DIR, rel));
}

function stripLuauComments(src) {
  return src.replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, '').replace(/--.*$/gm, '');
}

function approxEq(a, b, eps = 1e-3) {
  return Number.isFinite(a) && Number.isFinite(b) && Math.abs(a - b) <= eps;
}

function zoneToBox(zone) {
  const m = zone && zone.meters;
  if (
    !m ||
    !Number.isFinite(m.x_min) ||
    !Number.isFinite(m.x_max) ||
    !Number.isFinite(m.z_min) ||
    !Number.isFinite(m.z_max)
  ) {
    return null;
  }
  const polygon =
    Array.isArray(zone.polygon_m) &&
    zone.polygon_m.length >= 3 &&
    zone.polygon_m.every((p) => Array.isArray(p) && p.length === 2 && Number.isFinite(p[0]) && Number.isFinite(p[1]))
      ? zone.polygon_m.map(([x, z]) => ({ x: Number(x), z: Number(z) }))
      : null;
  return {
    id: zone.id,
    xMin: Number(m.x_min),
    xMax: Number(m.x_max),
    zMin: Number(m.z_min),
    zMax: Number(m.z_max),
    polygon,
  };
}

function boxCorners(box) {
  if (box.polygon) return box.polygon;
  return [
    { x: box.xMin, z: box.zMin },
    { x: box.xMax, z: box.zMin },
    { x: box.xMax, z: box.zMax },
    { x: box.xMin, z: box.zMax },
  ];
}

function aabbOverlapDepth(a, b) {
  const ox = Math.min(a.xMax, b.xMax) - Math.max(a.xMin, b.xMin);
  const oz = Math.min(a.zMax, b.zMax) - Math.max(a.zMin, b.zMin);
  return { ox, oz, overlaps: ox > EPS && oz > EPS };
}

function aabbGap(a, b) {
  const dx = Math.max(0, Math.max(a.xMin - b.xMax, b.xMin - a.xMax));
  const dz = Math.max(0, Math.max(a.zMin - b.zMax, b.zMin - a.zMax));
  return Math.hypot(dx, dz);
}

// Liang-Barsky clip of segment p0->p1 against AABB shrunk by `inset` (allows exact edge touch).
function liangBarskyHitsInterior(p0, p1, box, inset = EPS) {
  const xMin = box.xMin + inset;
  const xMax = box.xMax - inset;
  const zMin = box.zMin + inset;
  const zMax = box.zMax - inset;
  if (xMin >= xMax || zMin >= zMax) return false;

  const dx = p1.x - p0.x;
  const dz = p1.z - p0.z;
  let t0 = 0.0;
  let t1 = 1.0;
  const edges = [
    [-dx, p0.x - xMin],
    [dx, xMax - p0.x],
    [-dz, p0.z - zMin],
    [dz, zMax - p0.z],
  ];

  for (const [p, q] of edges) {
    if (Math.abs(p) <= 1e-12) {
      if (q < 0) return false;
      continue;
    }
    const r = q / p;
    if (p < 0) {
      if (r > t1) return false;
      if (r > t0) t0 = r;
    } else {
      if (r < t0) return false;
      if (r < t1) t1 = r;
    }
  }
  return t0 <= t1;
}

function polygonEdgesCutBox(polyBox, targetBox) {
  const pts = boxCorners(polyBox);
  for (let i = 0; i < pts.length; i++) {
    const p0 = pts[i];
    const p1 = pts[(i + 1) % pts.length];
    if (liangBarskyHitsInterior(p0, p1, targetBox, EPS)) {
      return `edge (${p0.x},${p0.z})->(${p1.x},${p1.z})`;
    }
  }
  return null;
}

function fmtBox(b) {
  return `x=${b.xMin}..${b.xMax}, z=${b.zMin}..${b.zMax}`;
}

function parseConfig(code) {
  const numField = (name) => {
    const m = new RegExp(`\\b${name}\\s*=\\s*(-?[\\d.]+)`).exec(code);
    return m ? Number(m[1]) : null;
  };
  const boolField = (name) => {
    const m = new RegExp(`\\b${name}\\s*=\\s*(true|false)`).exec(code);
    return m ? m[1] === 'true' : null;
  };

  let expansionBounds = null;
  const bm = /EXPANSION_BOUNDS_M\s*=\s*(?:table\.freeze\(\s*)?\{([\s\S]*?)\}/.exec(code);
  if (bm) {
    const inner = bm[1];
    const get = (k) => {
      const km = new RegExp(`\\b${k}\\s*=\\s*(-?[\\d.]+)`).exec(inner);
      return km ? Number(km[1]) : null;
    };
    const b = {
      xMin: get('xMin'),
      xMax: get('xMax'),
      zMin: get('zMin'),
      zMax: get('zMax'),
    };
    if (Object.values(b).every((v) => Number.isFinite(v))) {
      expansionBounds = b;
    }
  }

  let spotCenterM = null;
  const sm = /spotCenterM\s*=\s*(?:table\.freeze\(\s*)?\{\s*x\s*=\s*(-?[\d.]+)\s*,\s*y\s*=\s*(-?[\d.]+)\s*,\s*z\s*=\s*(-?[\d.]+)\s*\}/.exec(code);
  if (sm) {
    spotCenterM = { x: Number(sm[1]), y: Number(sm[2]), z: Number(sm[3]) };
  }

  return {
    studsPerMeter: numField('STUDS_PER_METER'),
    tokoSatiUnderConstruction: boolField('TOKO_SATI_UNDER_CONSTRUCTION'),
    expansionBounds,
    spotCenterM,
  };
}

function parseFishingFootprint(configSpot) {
  let w = 6.0;
  let d = 4.0;
  if (fileExists(FISHING_BUILDER_PATH)) {
    const code = stripLuauComments(readText(FISHING_BUILDER_PATH));
    const mw = /local\s+FOOTPRINT_W_M\s*=\s*(-?[\d.]+)/.exec(code);
    const md = /local\s+FOOTPRINT_D_M\s*=\s*(-?[\d.]+)/.exec(code);
    if (mw) w = Number(mw[1]);
    if (md) d = Number(md[1]);
  }
  const cx = configSpot ? configSpot.x : 98.0;
  const cz = configSpot ? configSpot.z : 106.5;
  return {
    id: 'FishingSpot',
    xMin: cx - w / 2,
    xMax: cx + w / 2,
    zMin: cz - d / 2,
    zMax: cz + d / 2,
    polygon: null,
  };
}

const errors = [];
const warnings = [];
const passes = [];

function check(ok, msg) {
  if (ok) {
    passes.push(msg);
  } else {
    errors.push(msg);
  }
}

console.log('=== Batch v6 Coordinate & Clearance Validator ===');

if (!fileExists(MAP_PATH) || !fileExists(CONFIG_PATH)) {
  console.error(`[FAIL] Required files missing: ${MAP_PATH} or ${CONFIG_PATH}`);
  process.exit(1);
}

const mapJson = JSON.parse(readText(MAP_PATH));
const config = parseConfig(stripLuauComments(readText(CONFIG_PATH)));
const zonesById = new Map();
for (const z of mapJson.zones || []) {
  if (z && z.id) zonesById.set(z.id, z);
}

// 1. Config invariants
check(
  config.tokoSatiUnderConstruction === true,
  `Config.TOKO_SATI_UNDER_CONSTRUCTION == true (got ${config.tokoSatiUnderConstruction})`
);
check(
  approxEq(config.studsPerMeter, EXPECTED_STUDS_PER_METER),
  `Config.STUDS_PER_METER == ${EXPECTED_STUDS_PER_METER} (got ${config.studsPerMeter})`
);
if (mapJson.scale && Number.isFinite(mapJson.scale.studs_per_meter)) {
  check(
    approxEq(mapJson.scale.studs_per_meter, EXPECTED_STUDS_PER_METER),
    `map.scale.studs_per_meter == ${EXPECTED_STUDS_PER_METER} (got ${mapJson.scale.studs_per_meter})`
  );
}

if (!config.expansionBounds) {
  check(false, 'Config.EXPANSION_BOUNDS_M not found or invalid in Config.luau');
} else {
  const b = config.expansionBounds;
  const matchesTarget =
    approxEq(b.xMin, EXPECTED_BOUNDS.xMin) &&
    approxEq(b.xMax, EXPECTED_BOUNDS.xMax) &&
    approxEq(b.zMin, EXPECTED_BOUNDS.zMin) &&
    approxEq(b.zMax, EXPECTED_BOUNDS.zMax);
  if (matchesTarget) {
    passes.push(`Config.EXPANSION_BOUNDS_M matches expected (${fmtBox(b)})`);
  } else {
    warnings.push(
      `Config.EXPANSION_BOUNDS_M is (${fmtBox(b)}), expected Batch v6 (${fmtBox(EXPECTED_BOUNDS)})`
    );
  }
}

// 2. Parse new v6 landmarks
const newBoxes = [];
for (const id of NEW_V6_IDS) {
  const z = zonesById.get(id);
  const box = z ? zoneToBox(z) : null;
  if (!box) {
    check(false, `Missing/invalid Batch v6 landmark "${id}" in ${MAP_PATH}`);
    continue;
  }
  if (box.xMin >= box.xMax || box.zMin >= box.zMax) {
    check(false, `Degenerate footprint for "${id}": ${fmtBox(box)}`);
    continue;
  }
  passes.push(`Loaded v6 landmark "${id}" (${fmtBox(box)})`);
  newBoxes.push(box);

  if (config.expansionBounds) {
    const eb = config.expansionBounds;
    const inside =
      box.xMin >= eb.xMin - EPS &&
      box.xMax <= eb.xMax + EPS &&
      box.zMin >= eb.zMin - EPS &&
      box.zMax <= eb.zMax + EPS;
    const margin = {
      west: (box.xMin - eb.xMin).toFixed(2),
      east: (eb.xMax - box.xMax).toFixed(2),
      north: (box.zMin - eb.zMin).toFixed(2),
      south: (eb.zMax - box.zMax).toFixed(2),
    };
    check(
      inside,
      `Bounds: "${id}" inside EXPANSION_BOUNDS_M (${fmtBox(eb)}) [margins W=${margin.west}m E=${margin.east}m N=${margin.north}m S=${margin.south}m]`
    );
  }
}

// 3. Gather protected boxes
const protectedBoxes = [TOKO_SATI_WIP_FENCE];
for (const spec of PROTECTED_SPECS) {
  const keys = [spec.id, ...(spec.aliases || [])];
  const foundKey = keys.find((k) => zonesById.has(k));
  if (foundKey) {
    const box = zoneToBox(zonesById.get(foundKey));
    if (box) {
      protectedBoxes.push(box);
    } else {
      check(false, `Invalid meters in protected zone "${foundKey}"`);
    }
  } else if (spec.fallback) {
    warnings.push(`Protected zone "${spec.id}" not found in JSON; using fallback ${fmtBox(spec.fallback)}`);
    protectedBoxes.push({ id: spec.id, ...spec.fallback, polygon: null });
  } else if (!spec.optional) {
    check(false, `Required protected zone "${spec.id}" missing from ${MAP_PATH}`);
  }
}

const fishingBox = parseFishingFootprint(config.spotCenterM);
protectedBoxes.push(fishingBox);
passes.push(`Resolved FishingSpot (${fmtBox(fishingBox)})`);

// 4. Overlap & Liang-Barsky checks: new v6 vs protected
let pairChecks = 0;
for (const nb of newBoxes) {
  for (const pb of protectedBoxes) {
    pairChecks++;
    const ov = aabbOverlapDepth(nb, pb);
    const gap = aabbGap(nb, pb);
    const edgeCut = polygonEdgesCutBox(nb, pb) || (pb.polygon ? polygonEdgesCutBox(pb, nb) : null);
    const ok = !ov.overlaps && !edgeCut;
    const detail = ov.overlaps
      ? `overlap ox=${ov.ox.toFixed(3)}m oz=${ov.oz.toFixed(3)}m`
      : edgeCut
        ? `Liang-Barsky cut: ${edgeCut}`
        : `gap=${gap.toFixed(2)}m`;
    check(ok, `Clearance "${nb.id}" vs "${pb.id}": ${detail}`);
  }
}

// 5. Overlap & Liang-Barsky checks: new v6 vs each other
for (let i = 0; i < newBoxes.length; i++) {
  for (let j = i + 1; j < newBoxes.length; j++) {
    const a = newBoxes[i];
    const b = newBoxes[j];
    pairChecks++;
    const ov = aabbOverlapDepth(a, b);
    const gap = aabbGap(a, b);
    const edgeCut = polygonEdgesCutBox(a, b) || polygonEdgesCutBox(b, a);
    const ok = !ov.overlaps && !edgeCut;
    const detail = ov.overlaps
      ? `overlap ox=${ov.ox.toFixed(3)}m oz=${ov.oz.toFixed(3)}m`
      : edgeCut
        ? `Liang-Barsky cut: ${edgeCut}`
        : `gap=${gap.toFixed(2)}m`;
    check(ok, `Sibling "${a.id}" vs "${b.id}": ${detail}`);
  }
}

for (const p of passes) console.log(`[PASS] ${p}`);
for (const w of warnings) console.log(`[WARN] ${w}`);
for (const e of errors) console.log(`[FAIL] ${e}`);

console.log(
  `\nSummary: ${passes.length} pass, ${warnings.length} warn, ${errors.length} fail (${newBoxes.length}/${NEW_V6_IDS.length} v6 zones loaded, ${pairChecks} pairs checked)`
);
process.exit(errors.length > 0 ? 1 : 0);
