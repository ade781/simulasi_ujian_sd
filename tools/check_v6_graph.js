#!/usr/bin/env node
'use strict';

// Zero-dependency Batch v6 VillageWaypointGraph validator:
// node count, edge symmetry/integrity, BFS reachability from gerbang,
// and Liang-Barsky segment-vs-AABB clearance against WIP fence & Masjid.

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const GRAPH_PATH = 'src/server/Services/VillageWaypointGraph.luau';
const MAP_PATH = 'data/map/dusun_cimpon_expanded.json';

const START_NODE = 'gerbang';
const MIN_NODE_COUNT = 56;
const EPS = 1e-6;

const BASELINE_42_NODES = [
  // School interior & courtyard (11)
  'gerbang', 'lapangan_tengah', 'lapangan_utara', 'lapangan_selatan',
  'teras_utara', 'teras_tengah', 'teras_selatan', 'selasar_barat',
  'kantin', 'mushola_depan', 'perpus_depan',
  // School Batch v5 POIs (3)
  'loker_depan', 'papan_turnamen', 'sudut_klub',
  // Village verified Map v6 baseline (28)
  'sd_gate_road', 'j1_gang_utara', 'j1_gang_timur', 'j1_mid_south',
  'j2_pertigaan', 'j2_rumah_messi', 'j2_merapi_front', 'j2_gang_masjid_s',
  'j2_sati_gate_s', 'j2_antara_front', 'j2_nana_front', 'j2_putra_front',
  'j2_east_end', 'gang_masjid_s', 'gang_masjid_mid', 'gang_masjid_n',
  'masjid_gate_out', 'putra_east_mid', 'fishing_spot_e', 'fishing_spot_s',
  'g2_g3_junction', 'g2_bengkel_las', 'g3_north_res', 'g3_mid_tengah',
  'g3_south_end', 'g4_east_end', 'east_open_mid', 'east_open_masjid',
];

const EXPECTED_V6_NODES = [
  'samas_selatan_barat', 'samas_selatan_tengah', 'samas_selatan_timur',
  'balai_dusun_depan', 'balai_dusun_papan', 'balai_dusun_pos',
  'taman_gerbang', 'taman_voli', 'taman_ayunan',
  'sawah_timur', 'sawah_jalan_masuk', 'sawah_gubuk',
  'kebun_sekolah', 'jalan_koperasi',
];

const TOKO_SATI_WIP_FENCE_EXPECTED = {
  id: 'toko_mbak_sati_wip_fence',
  xMin: 64.0,
  xMax: 82.8,
  zMin: 67.4,
  zMax: 95.5,
};

const MASJID_EXPECTED = {
  id: 'masjid_darussalam',
  xMin: 46.5,
  xMax: 63.5,
  zMin: 37.5,
  zMax: 56.5,
};

function readText(rel) {
  return fs.readFileSync(path.join(ROOT_DIR, rel), 'utf8').replace(/^\uFEFF/, '');
}

function stripLuauComments(src) {
  return src.replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, '').replace(/--.*$/gm, '');
}

function extractTableBody(code, tableName) {
  const re = new RegExp(
    `local\\s+${tableName}\\b(?:\\s*:[^=]+)?=\\s*(?:table\\.freeze\\s*\\(\\s*)?\\{`
  );
  const m = re.exec(code);
  if (!m) return null;

  const openIdx = m.index + m[0].length - 1;
  let depth = 0;
  let inQuote = null;
  for (let i = openIdx; i < code.length; i++) {
    const ch = code[i];
    if (inQuote) {
      if (ch === '\\') i++;
      else if (ch === inQuote) inQuote = null;
      continue;
    }
    if (ch === '"' || ch === "'") {
      inQuote = ch;
    } else if (ch === '{') {
      depth++;
    } else if (ch === '}') {
      depth--;
      if (depth === 0) return code.slice(openIdx + 1, i);
    }
  }
  return null;
}

function parseNodesM(body) {
  const nodes = new Map();
  const duplicates = [];
  const re = /(?:([A-Za-z_][A-Za-z0-9_]*)|\[\s*["']([^"']+)["']\s*\])\s*=\s*Vector3\.new\(\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,?\s*\)/g;
  let m;
  while ((m = re.exec(body)) !== null) {
    const id = m[1] || m[2];
    if (nodes.has(id)) duplicates.push(id);
    nodes.set(id, { x: Number(m[3]), y: Number(m[4]), z: Number(m[5]) });
  }
  return { nodes, duplicates };
}

function parseEdges(body) {
  const edges = new Map();
  const duplicateKeys = [];
  const keyRe = /(?:([A-Za-z_][A-Za-z0-9_]*)|\[\s*["']([^"']+)["']\s*\])\s*=\s*(?:table\.freeze\s*\(\s*)?\{/g;
  let m;
  while ((m = keyRe.exec(body)) !== null) {
    const id = m[1] || m[2];
    const openIdx = m.index + m[0].length - 1;
    let depth = 0;
    let closeIdx = -1;
    for (let i = openIdx; i < body.length; i++) {
      if (body[i] === '{') depth++;
      else if (body[i] === '}') {
        depth--;
        if (depth === 0) {
          closeIdx = i;
          break;
        }
      }
    }
    if (closeIdx === -1) break;
    const inner = body.slice(openIdx + 1, closeIdx);
    const nbrs = [];
    const strRe = /["']([^"']+)["']/g;
    let sm;
    while ((sm = strRe.exec(inner)) !== null) {
      nbrs.push(sm[1]);
    }
    if (edges.has(id)) duplicateKeys.push(id);
    edges.set(id, nbrs);
    keyRe.lastIndex = closeIdx + 1;
  }
  return { edges, duplicateKeys };
}

// Liang-Barsky clip of segment p0->p1 against AABB shrunk by `inset` (allows exact edge touch).
function liangBarskyHitsInterior(p0, p1, box, inset = EPS) {
  const xMin = box.xMin + inset;
  const xMax = box.xMax - inset;
  const zMin = box.zMin + inset;
  const zMax = box.zMax - inset;
  if (xMin >= xMax || zMin >= zMax) return null;

  const dx = p1.x - p0.x;
  const dz = p1.z - p0.z;
  let t0 = 0.0;
  let t1 = 1.0;
  const clipEdges = [
    [-dx, p0.x - xMin],
    [dx, xMax - p0.x],
    [-dz, p0.z - zMin],
    [dz, zMax - p0.z],
  ];

  for (const [p, q] of clipEdges) {
    if (Math.abs(p) <= 1e-12) {
      if (q < 0) return null;
      continue;
    }
    const r = q / p;
    if (p < 0) {
      if (r > t1) return null;
      if (r > t0) t0 = r;
    } else {
      if (r < t0) return null;
      if (r < t1) t1 = r;
    }
  }
  if (t0 > t1) return null;
  return {
    t0,
    t1,
    entryX: p0.x + t0 * dx,
    entryZ: p0.z + t0 * dz,
    exitX: p0.x + t1 * dx,
    exitZ: p0.z + t1 * dz,
  };
}

function fmtBox(b) {
  return `x=${b.xMin}..${b.xMax}, z=${b.zMin}..${b.zMax}`;
}

function approxEq(a, b, eps = 1e-3) {
  return Number.isFinite(a) && Number.isFinite(b) && Math.abs(a - b) <= eps;
}

function boxFromZone(z) {
  const m = z && z.meters;
  if (!m) return null;
  const box = {
    xMin: Number(m.x_min),
    xMax: Number(m.x_max),
    zMin: Number(m.z_min),
    zMax: Number(m.z_max),
  };
  return Object.values(box).every(Number.isFinite) ? box : null;
}

function main() {
  const errors = [];
  const warnings = [];
  const passes = [];
  const check = (ok, msg) => (ok ? passes : errors).push(msg);

  console.log('=== Batch v6 VillageWaypointGraph Validator ===');

  const graphFull = path.join(ROOT_DIR, GRAPH_PATH);
  const mapFull = path.join(ROOT_DIR, MAP_PATH);
  if (!fs.existsSync(graphFull) || !fs.existsSync(mapFull)) {
    console.error(`[FAIL] Missing required file: ${GRAPH_PATH} or ${MAP_PATH}`);
    process.exit(1);
  }

  const code = stripLuauComments(readText(GRAPH_PATH));
  const mapJson = JSON.parse(readText(MAP_PATH));
  const zonesById = new Map((mapJson.zones || []).filter((z) => z && z.id).map((z) => [z.id, z]));

  const nodesBody = extractTableBody(code, 'NODES_M');
  const edgesBody = extractTableBody(code, 'EDGES');
  if (!nodesBody) {
    console.error(`[FAIL] Could not extract NODES_M table from ${GRAPH_PATH}`);
    process.exit(1);
  }
  if (!edgesBody) {
    console.error(`[FAIL] Could not extract EDGES table from ${GRAPH_PATH}`);
    process.exit(1);
  }

  const { nodes, duplicates: dupNodeKeys } = parseNodesM(nodesBody);
  const { edges, duplicateKeys: dupEdgeKeys } = parseEdges(edgesBody);

  // 1. Node count, baseline preservation, and 14 new v6 node names
  const newNodeIds = [...nodes.keys()].filter((id) => !BASELINE_42_NODES.includes(id));
  const missingBaseline = BASELINE_42_NODES.filter((id) => !nodes.has(id));
  const missingV6 = EXPECTED_V6_NODES.filter((id) => !nodes.has(id));
  check(dupNodeKeys.length === 0, `NODES_M duplicate keys: ${dupNodeKeys.length}${dupNodeKeys.length ? ` (${dupNodeKeys.join(', ')})` : ''}`);
  check(
    nodes.size >= MIN_NODE_COUNT,
    `Node count >= ${MIN_NODE_COUNT}: got ${nodes.size} (${newNodeIds.length} new vs ${BASELINE_42_NODES.length} baseline)`
  );
  check(
    missingBaseline.length === 0,
    `Baseline 42 nodes preserved: ${BASELINE_42_NODES.length - missingBaseline.length}/${BASELINE_42_NODES.length}${missingBaseline.length ? ` (missing: ${missingBaseline.join(', ')})` : ''}`
  );
  check(
    missingV6.length === 0,
    `New v6 nodes present: ${EXPECTED_V6_NODES.length - missingV6.length}/${EXPECTED_V6_NODES.length}${missingV6.length ? ` (missing: ${missingV6.join(', ')})` : ''}`
  );

  // 2. Edge integrity: duplicate keys, invalid endpoints, self-loops, duplicates, symmetry
  check(dupEdgeKeys.length === 0, `EDGES duplicate keys: ${dupEdgeKeys.length}${dupEdgeKeys.length ? ` (${dupEdgeKeys.join(', ')})` : ''}`);

  const invalidEndpoints = [];
  const selfLoops = [];
  const dupEdges = [];
  const asymmetric = [];
  const missingEdgeKeys = [];
  const edgeSet = new Map();
  let directedEdgeCount = 0;

  for (const id of nodes.keys()) {
    if (!edges.has(id)) missingEdgeKeys.push(id);
  }

  for (const [u, nbrs] of edges.entries()) {
    if (!nodes.has(u)) {
      invalidEndpoints.push(`source "${u}" not in NODES_M`);
    }
    const seen = new Set();
    edgeSet.set(u, seen);
    for (const v of nbrs) {
      directedEdgeCount++;
      if (!nodes.has(v)) invalidEndpoints.push(`${u} -> ${v} (unknown target)`);
      if (u === v) selfLoops.push(`${u} -> ${v}`);
      if (seen.has(v)) dupEdges.push(`${u} -> ${v}`);
      seen.add(v);
    }
  }

  for (const [u, seen] of edgeSet.entries()) {
    for (const v of seen) {
      const rev = edgeSet.get(v);
      if (!rev || !rev.has(u)) {
        asymmetric.push(`${u} -> ${v} (missing ${v} -> ${u})`);
      }
    }
  }

  check(missingEdgeKeys.length === 0, `Every node has an EDGES entry: ${nodes.size - missingEdgeKeys.length}/${nodes.size}${missingEdgeKeys.length ? ` (missing: ${missingEdgeKeys.join(', ')})` : ''}`);
  check(invalidEndpoints.length === 0, `Invalid edge endpoints: ${invalidEndpoints.length}${invalidEndpoints.length ? ` (${invalidEndpoints.join('; ')})` : ''}`);
  check(selfLoops.length === 0, `Self-loops: ${selfLoops.length}${selfLoops.length ? ` (${selfLoops.join(', ')})` : ''}`);
  check(dupEdges.length === 0, `Duplicate edges: ${dupEdges.length}${dupEdges.length ? ` (${dupEdges.join(', ')})` : ''}`);
  check(asymmetric.length === 0, `Edge symmetry violations: ${asymmetric.length}${asymmetric.length ? ` (${asymmetric.join('; ')})` : ''}`);

  // 3. BFS reachability from gerbang
  const unreachable = [];
  if (!nodes.has(START_NODE)) {
    check(false, `BFS start node "${START_NODE}" missing from NODES_M`);
  } else {
    const visited = new Set([START_NODE]);
    const queue = [START_NODE];
    for (let i = 0; i < queue.length; i++) {
      const cur = queue[i];
      for (const nxt of edgeSet.get(cur) || []) {
        if (nodes.has(nxt) && !visited.has(nxt)) {
          visited.add(nxt);
          queue.push(nxt);
        }
      }
    }
    for (const id of nodes.keys()) {
      if (!visited.has(id)) unreachable.push(id);
    }
    check(
      unreachable.length === 0,
      `BFS reachability from "${START_NODE}": ${visited.size}/${nodes.size} (${((visited.size / nodes.size) * 100).toFixed(1)}%)${unreachable.length ? ` (unreachable: ${unreachable.join(', ')})` : ''}`
    );
  }

  const satiBox = boxFromZone(zonesById.get('toko_mbak_sati'));
  const satiBackBox = boxFromZone(zonesById.get('toko_mbak_sati_latar_proyek'));
  const obstacles = [MASJID_EXPECTED];
  if (satiBox && satiBackBox) {
    obstacles.push({ id: 'toko_mbak_sati_front', ...satiBox });
    obstacles.push({ id: 'toko_mbak_sati_latar_proyek', ...satiBackBox });
  } else {
    obstacles.push(TOKO_SATI_WIP_FENCE_EXPECTED);
  }
  if (satiBox && satiBackBox) {
    const union = {
      xMin: Math.min(satiBox.xMin, satiBackBox.xMin),
      xMax: Math.max(satiBox.xMax, satiBackBox.xMax),
      zMin: Math.min(satiBox.zMin, satiBackBox.zMin),
      zMax: Math.max(satiBox.zMax, satiBackBox.zMax),
    };
    const matches =
      approxEq(union.xMin, TOKO_SATI_WIP_FENCE_EXPECTED.xMin) &&
      approxEq(union.xMax, TOKO_SATI_WIP_FENCE_EXPECTED.xMax) &&
      approxEq(union.zMin, TOKO_SATI_WIP_FENCE_EXPECTED.zMin) &&
      approxEq(union.zMax, TOKO_SATI_WIP_FENCE_EXPECTED.zMax);
    if (matches) {
      passes.push(`JSON union for toko_mbak_sati WIP fence matches canonical (${fmtBox(union)})`);
    } else {
      warnings.push(`JSON union for toko_mbak_sati WIP fence (${fmtBox(union)}) differs from canonical (${fmtBox(TOKO_SATI_WIP_FENCE_EXPECTED)})`);
    }
  } else {
    warnings.push('Could not derive toko_mbak_sati WIP fence union from JSON; using canonical AABB');
  }

  const masjidBox = boxFromZone(zonesById.get('masjid_darussalam'));
  if (masjidBox) {
    const matches =
      approxEq(masjidBox.xMin, MASJID_EXPECTED.xMin) &&
      approxEq(masjidBox.xMax, MASJID_EXPECTED.xMax) &&
      approxEq(masjidBox.zMin, MASJID_EXPECTED.zMin) &&
      approxEq(masjidBox.zMax, MASJID_EXPECTED.zMax);
    if (matches) {
      passes.push(`JSON masjid_darussalam matches canonical (${fmtBox(masjidBox)})`);
    } else {
      warnings.push(`JSON masjid_darussalam (${fmtBox(masjidBox)}) differs from canonical (${fmtBox(MASJID_EXPECTED)})`);
    }
  } else {
    warnings.push('Could not derive masjid_darussalam from JSON; using canonical AABB');
  }

  const checkedPairs = new Set();
  let undirectedEdges = 0;
  const cutsByObstacle = new Map(obstacles.map((o) => [o.id, []]));

  for (const [u, seen] of edgeSet.entries()) {
    const p0 = nodes.get(u);
    if (!p0) continue;
    for (const v of seen) {
      const p1 = nodes.get(v);
      if (!p1) continue;
      const pairKey = u < v ? `${u}|${v}` : `${v}|${u}`;
      if (checkedPairs.has(pairKey)) continue;
      checkedPairs.add(pairKey);
      undirectedEdges++;

      for (const obs of obstacles) {
        const hit = liangBarskyHitsInterior(p0, p1, obs, EPS);
        if (hit) {
          cutsByObstacle
            .get(obs.id)
            .push(
              `${u} (${p0.x},${p0.z}) <-> ${v} (${p1.x},${p1.z}) enters (${hit.entryX.toFixed(3)},${hit.entryZ.toFixed(3)}) exits (${hit.exitX.toFixed(3)},${hit.exitZ.toFixed(3)})`
            );
        }
      }
    }
  }

  for (const obs of obstacles) {
    const cuts = cutsByObstacle.get(obs.id);
    check(
      cuts.length === 0,
      `Liang-Barsky vs ${obs.id} (${fmtBox(obs)}): ${cuts.length} edge cut(s)${cuts.length ? ` -> ${cuts.join('; ')}` : ''}`
    );
  }

  console.log(`Parsed: ${nodes.size} nodes, ${directedEdgeCount} directed edges (${undirectedEdges} undirected pairs) from ${GRAPH_PATH}`);
  for (const p of passes) console.log(`[PASS] ${p}`);
  for (const w of warnings) console.log(`[WARN] ${w}`);
  for (const e of errors) console.log(`[FAIL] ${e}`);
  console.log(`\nSummary: ${passes.length} pass, ${warnings.length} warn, ${errors.length} fail`);
  process.exit(errors.length > 0 ? 1 : 0);
}

main();
