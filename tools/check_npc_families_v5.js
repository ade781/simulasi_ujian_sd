#!/usr/bin/env node
"use strict";

const fs = require("fs");
const path = require("path");

const ROOT_DIR = path.resolve(__dirname, "..");
const NPC_FAMILIES_PATH = path.join(ROOT_DIR, "data", "npcs", "npc_families_v5.json");
const GRAPH_PATH = path.join(ROOT_DIR, "src", "server", "Services", "VillageWaypointGraph.luau");
const EXPANSION_SHOPS_PATH = path.join(ROOT_DIR, "src", "server", "MapBuilder", "ExpansionShops.luau");

const EXPECTED_FAMILIES = 15;
const EXPECTED_NPCS = 54;
const MIN_GRAPH_NODES = 56;
const MIN_ESCORT_PAIRS = 21;
const DAY_START = 7.0;
const DAY_END = 13.5;
const EPS = 1e-6;
const FENCE_RESTRICTED_NPCS = new Set(["mandor_proyek", "tukang_parjo"]);

function extractLuaBlock(source, markerRegex, label) {
  const match = markerRegex.exec(source);
  if (!match) {
    throw new Error(`Could not locate ${label}`);
  }
  const openIdx = source.indexOf("{", match.index + match[0].length - 1);
  if (openIdx === -1) {
    throw new Error(`Could not find opening brace for ${label}`);
  }
  let depth = 0;
  for (let i = openIdx; i < source.length; i++) {
    const ch = source[i];
    if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) {
        return source.slice(openIdx + 1, i);
      }
    }
  }
  throw new Error(`Unclosed brace for ${label}`);
}

function parseVillageGraph(luaSource) {
  const nodesBody = extractLuaBlock(luaSource, /local\s+NODES_M\b[\s\S]*?table\.freeze\s*\(\s*\{/, "NODES_M");
  const edgesBody = extractLuaBlock(luaSource, /local\s+EDGES\b[\s\S]*?table\.freeze\s*\(\s*\{/, "EDGES");

  const nodes = new Map();
  const nodeRe = /^\s*([a-zA-Z0-9_]+)\s*=\s*Vector3\.new\(\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)/gm;
  let m;
  while ((m = nodeRe.exec(nodesBody)) !== null) {
    nodes.set(m[1], {
      x: parseFloat(m[2]),
      y: parseFloat(m[3]),
      z: parseFloat(m[4]),
    });
  }

  const edges = new Map();
  const edgeRe = /^\s*([a-zA-Z0-9_]+)\s*=\s*table\.freeze\(\s*\{([\s\S]*?)\}\s*\)/gm;
  while ((m = edgeRe.exec(edgesBody)) !== null) {
    const fromId = m[1];
    const neighbors = [];
    const strRe = /"([a-zA-Z0-9_]+)"/g;
    let sm;
    while ((sm = strRe.exec(m[2])) !== null) {
      neighbors.push(sm[1]);
    }
    edges.set(fromId, neighbors);
  }

  return { nodes, edges };
}

function parseSatiFenceBounds(luaSource) {
  const getConst = (name) => {
    const re = new RegExp(`local\\s+${name}\\s*=\\s*(-?\\d+(?:\\.\\d+)?)`);
    const match = re.exec(luaSource);
    if (!match) throw new Error(`Missing fence constant '${name}' in ExpansionShops.luau`);
    return parseFloat(match[1]);
  };
  const lotX1 = getConst("LOT_X1");
  const lotX2 = getConst("LOT_X2");
  const lotZ1 = getConst("LOT_Z1");
  const lotZ2 = getConst("LOT_Z2");
  const gangZSouth = getConst("GANG_Z_SOUTH");
  const gangZNorth = getConst("GANG_Z_NORTH");
  const gangEastSouth = getConst("GANG_EAST_SOUTH");
  const gangEastNorth = getConst("GANG_EAST_NORTH");
  const gangFenceOffset = getConst("GANG_FENCE_OFFSET");

  return {
    lotX1,
    lotX2,
    lotZ1,
    lotZ2,
    westFenceX(z) {
      const t = (gangZSouth - z) / (gangZSouth - gangZNorth);
      const gangEastX = gangEastSouth + (gangEastNorth - gangEastSouth) * t;
      return Math.max(lotX1, gangEastX + gangFenceOffset);
    },
    contains(pos) {
      if (pos.z < lotZ1 - EPS || pos.z > lotZ2 + EPS) return false;
      const minX = this.westFenceX(pos.z);
      return pos.x >= minX - EPS && pos.x <= lotX2 + EPS;
    },
  };
}

function isNonEmptyStr(val) {
  return typeof val === "string" && val.trim().length > 0;
}

function main() {
  const errors = [];
  const warnings = [];

  let data;
  let graph;
  let satiFence;

  try {
    data = JSON.parse(fs.readFileSync(NPC_FAMILIES_PATH, "utf8"));
  } catch (err) {
    console.error(`ERROR: Failed to read/parse ${NPC_FAMILIES_PATH}: ${err.message}`);
    process.exit(1);
  }

  try {
    const graphSource = fs.readFileSync(GRAPH_PATH, "utf8");
    graph = parseVillageGraph(graphSource);
  } catch (err) {
    console.error(`ERROR: Failed to parse ${GRAPH_PATH}: ${err.message}`);
    process.exit(1);
  }

  try {
    const shopsSource = fs.readFileSync(EXPANSION_SHOPS_PATH, "utf8");
    satiFence = parseSatiFenceBounds(shopsSource);
  } catch (err) {
    console.error(`ERROR: Failed to parse ${EXPANSION_SHOPS_PATH}: ${err.message}`);
    process.exit(1);
  }

  // 1. Validate VillageWaypointGraph nodes, edge validity, symmetry, and BFS from gerbang.
  let asymmetricEdges = 0;
  let invalidEdgeTargets = 0;
  let selfLoops = 0;
  let duplicateEdges = 0;

  for (const nodeId of graph.nodes.keys()) {
    if (!graph.edges.has(nodeId)) {
      errors.push(`Graph node '${nodeId}' has no entry in EDGES`);
    }
  }
  for (const [fromId, neighbors] of graph.edges.entries()) {
    if (!graph.nodes.has(fromId)) {
      errors.push(`Graph EDGES contains unknown source node '${fromId}'`);
      continue;
    }
    const seen = new Set();
    for (const toId of neighbors) {
      if (!graph.nodes.has(toId)) {
        invalidEdgeTargets++;
        errors.push(`Graph edge '${fromId}' -> '${toId}' references unknown node`);
        continue;
      }
      if (toId === fromId) {
        selfLoops++;
        errors.push(`Graph edge '${fromId}' -> '${toId}' is a self-loop`);
      }
      if (seen.has(toId)) {
        duplicateEdges++;
        errors.push(`Graph edge '${fromId}' -> '${toId}' is duplicated`);
      }
      seen.add(toId);
      const rev = graph.edges.get(toId);
      if (!rev || !rev.includes(fromId)) {
        asymmetricEdges++;
        errors.push(`Graph edge '${fromId}' -> '${toId}' is asymmetric (missing '${toId}' -> '${fromId}')`);
      }
    }
  }

  const visited = new Set();
  if (!graph.nodes.has("gerbang")) {
    errors.push("Graph is missing BFS root node 'gerbang'");
  } else {
    const queue = ["gerbang"];
    visited.add("gerbang");
    let head = 0;
    while (head < queue.length) {
      const cur = queue[head++];
      for (const nextId of graph.edges.get(cur) || []) {
        if (graph.nodes.has(nextId) && !visited.has(nextId)) {
          visited.add(nextId);
          queue.push(nextId);
        }
      }
    }
    for (const nodeId of graph.nodes.keys()) {
      if (!visited.has(nodeId)) {
        errors.push(`Graph node '${nodeId}' is unreachable from 'gerbang'`);
      }
    }
  }

  if (graph.nodes.size < MIN_GRAPH_NODES) {
    errors.push(`Expected >= ${MIN_GRAPH_NODES} graph nodes, got ${graph.nodes.size}`);
  }

  // 2. Validate npc_families_v5.json schema & totals.
  if (data.schema_version !== 5 && data.schema_version !== 7) {
    errors.push(`schema_version must be 5 or 7, got ${JSON.stringify(data.schema_version)}`);
  }
  const families = Array.isArray(data.families) ? data.families : [];
  const npcs = Array.isArray(data.npcs) ? data.npcs : [];

  if (families.length !== EXPECTED_FAMILIES) {
    errors.push(`Expected exactly ${EXPECTED_FAMILIES} families, got ${families.length}`);
  }
  if (data.total_families !== undefined && data.total_families !== families.length) {
    errors.push(`total_families (${data.total_families}) != families.length (${families.length})`);
  }
  if (npcs.length !== EXPECTED_NPCS) {
    errors.push(`Expected exactly ${EXPECTED_NPCS} NPCs, got ${npcs.length}`);
  }
  if (data.total_npcs !== undefined && data.total_npcs !== npcs.length) {
    errors.push(`total_npcs (${data.total_npcs}) != npcs.length (${npcs.length})`);
  }

  const familyMap = new Map();
  const familyMemberSets = new Map();
  for (const fam of families) {
    if (!fam || !isNonEmptyStr(fam.id)) {
      errors.push(`Family missing valid id: ${JSON.stringify(fam)}`);
      continue;
    }
    if (familyMap.has(fam.id)) {
      errors.push(`Duplicate family id '${fam.id}'`);
      continue;
    }
    familyMap.set(fam.id, fam);
    if (!isNonEmptyStr(fam.homeNode) || !graph.nodes.has(fam.homeNode)) {
      errors.push(`Family '${fam.id}' homeNode '${fam.homeNode}' not in VillageWaypointGraph`);
    }
    const members = Array.isArray(fam.memberIds) ? fam.memberIds : [];
    if (members.length === 0) {
      errors.push(`Family '${fam.id}' has empty memberIds`);
    }
    const mset = new Set();
    for (const mid of members) {
      if (mset.has(mid)) {
        errors.push(`Family '${fam.id}' has duplicate memberId '${mid}'`);
      }
      mset.add(mid);
    }
    familyMemberSets.set(fam.id, mset);
  }

  // 3. Index NPCs and check unique IDs.
  const npcMap = new Map();
  for (const npc of npcs) {
    if (!npc || !isNonEmptyStr(npc.id)) {
      errors.push(`NPC missing valid id: ${JSON.stringify(npc)}`);
      continue;
    }
    if (npcMap.has(npc.id)) {
      errors.push(`Duplicate NPC id '${npc.id}'`);
      continue;
    }
    npcMap.set(npc.id, npc);
  }

  // 4. Bidirectional familyId <-> memberIds check.
  for (const [famId, mset] of familyMemberSets.entries()) {
    for (const memberId of mset) {
      const npc = npcMap.get(memberId);
      if (!npc) {
        errors.push(`Family '${famId}' memberId '${memberId}' does not exist in npcs`);
      } else if (npc.familyId !== famId) {
        errors.push(`Family '${famId}' lists '${memberId}', but NPC has familyId='${npc.familyId}'`);
      }
    }
  }
  for (const [npcId, npc] of npcMap.entries()) {
    if (!isNonEmptyStr(npc.familyId) || !familyMap.has(npc.familyId)) {
      errors.push(`NPC '${npcId}' references unknown familyId '${npc.familyId}'`);
    } else if (!familyMemberSets.get(npc.familyId).has(npcId)) {
      errors.push(`NPC '${npcId}' has familyId='${npc.familyId}', but is missing from family.memberIds`);
    }
  }

  // 5. Per-NPC nodes, schedules, escort pairs, and Toko Mbak Sati fence check.
  const escortPairs = new Set();
  let escortSlotRefs = 0;
  let restrictedNodeChecks = 0;
  let fenceViolations = 0;
  let scheduleIssues = 0;
  let missingGraphNodes = 0;
  let favoriteGiftCount = 0;
  let birthdayCount = 0;

  const checkNode = (npcId, label, nodeId) => {
    if (!isNonEmptyStr(nodeId) || !graph.nodes.has(nodeId)) {
      missingGraphNodes++;
      errors.push(`NPC '${npcId}' ${label} '${nodeId}' not found in VillageWaypointGraph`);
      return;
    }
    if (FENCE_RESTRICTED_NPCS.has(npcId)) {
      restrictedNodeChecks++;
      const pos = graph.nodes.get(nodeId);
      if (satiFence.contains(pos)) {
        fenceViolations++;
        errors.push(
          `NPC '${npcId}' ${label} '${nodeId}' (${pos.x}, ${pos.z}) is inside Toko Mbak Sati construction fence`
        );
      }
    }
  };

  for (const [npcId, npc] of npcMap.entries()) {
    checkNode(npcId, "homeNode", npc.homeNode);
    checkNode(npcId, "rainOverrideNode", npc.rainOverrideNode);

    if (npc.favoriteGiftId !== undefined && npc.favoriteGiftId !== null) {
      if (!isNonEmptyStr(npc.favoriteGiftId)) {
        errors.push(`NPC '${npcId}' favoriteGiftId must be a non-empty string, got ${JSON.stringify(npc.favoriteGiftId)}`);
      } else {
        favoriteGiftCount++;
      }
    }
    if (npc.birthdayDay !== undefined && npc.birthdayDay !== null) {
      if (!Number.isInteger(npc.birthdayDay) || npc.birthdayDay < 1 || npc.birthdayDay > 14) {
        errors.push(`NPC '${npcId}' birthdayDay must be an integer in 1..14, got ${JSON.stringify(npc.birthdayDay)}`);
      } else {
        birthdayCount++;
      }
    }

    if (npc.escortTargetId !== null && npc.escortTargetId !== undefined) {
      if (!isNonEmptyStr(npc.escortTargetId) || !npcMap.has(npc.escortTargetId)) {
        errors.push(`NPC '${npcId}' escortTargetId '${npc.escortTargetId}' does not resolve to a valid NPC`);
      } else if (npc.escortTargetId === npcId) {
        errors.push(`NPC '${npcId}' cannot escort itself`);
      } else {
        escortPairs.add(`${npcId}->${npc.escortTargetId}`);
        escortSlotRefs++;
      }
    }

    const sched = Array.isArray(npc.schedule) ? npc.schedule : [];
    if (sched.length === 0) {
      scheduleIssues++;
      errors.push(`NPC '${npcId}' has empty schedule`);
      continue;
    }

    const sorted = [...sched].sort((a, b) => a.startHour - b.startHour);
    if (Math.abs(sorted[0].startHour - DAY_START) > EPS) {
      scheduleIssues++;
      errors.push(`NPC '${npcId}' schedule starts at ${sorted[0].startHour}, expected ${DAY_START}`);
    }
    if (Math.abs(sorted[sorted.length - 1].endHour - DAY_END) > EPS) {
      scheduleIssues++;
      errors.push(`NPC '${npcId}' schedule ends at ${sorted[sorted.length - 1].endHour}, expected ${DAY_END}`);
    }

    for (let i = 0; i < sorted.length; i++) {
      const slot = sorted[i];
      if (typeof slot.startHour !== "number" || typeof slot.endHour !== "number" || slot.startHour >= slot.endHour) {
        scheduleIssues++;
        errors.push(`NPC '${npcId}' schedule[${i}] has invalid range [${slot.startHour}, ${slot.endHour}]`);
      }
      if (i > 0) {
        const diff = slot.startHour - sorted[i - 1].endHour;
        if (Math.abs(diff) > EPS) {
          scheduleIssues++;
          const kind = diff > 0 ? "gap" : "overlap";
          errors.push(
            `NPC '${npcId}' schedule has ${kind} between ${sorted[i - 1].endHour} and ${slot.startHour}`
          );
        }
      }
      checkNode(npcId, `schedule[${i}].nodeId`, slot.nodeId);

      if (slot.escortTargetId !== null && slot.escortTargetId !== undefined) {
        if (!isNonEmptyStr(slot.escortTargetId) || !npcMap.has(slot.escortTargetId)) {
          errors.push(
            `NPC '${npcId}' schedule[${i}].escortTargetId '${slot.escortTargetId}' does not resolve to a valid NPC`
          );
        } else if (slot.escortTargetId === npcId) {
          errors.push(`NPC '${npcId}' schedule[${i}] cannot escort itself`);
        } else {
          escortPairs.add(`${npcId}->${slot.escortTargetId}`);
          escortSlotRefs++;
        }
      }
    }
  }

  if (escortPairs.size < MIN_ESCORT_PAIRS) {
    errors.push(`Expected >= ${MIN_ESCORT_PAIRS} unique escort pairs, got ${escortPairs.size}`);
  }

  // Also report if any graph node itself falls inside the Toko Mbak Sati construction fence.
  const nodesInsideFence = [];
  for (const [nodeId, pos] of graph.nodes.entries()) {
    if (satiFence.contains(pos)) {
      nodesInsideFence.push(nodeId);
    }
  }
  if (nodesInsideFence.length > 0) {
    warnings.push(`Graph nodes inside Toko Mbak Sati fence: ${nodesInsideFence.join(", ")}`);
  }

  const reachPct = graph.nodes.size > 0 ? ((visited.size / graph.nodes.size) * 100).toFixed(1) : "0.0";
  console.log(
    `Summary: families=${families.length}/${EXPECTED_FAMILIES} npcs=${npcMap.size}/${EXPECTED_NPCS} ` +
      `escortPairs=${escortPairs.size} (refs=${escortSlotRefs}) scheduleIssues=${scheduleIssues} ` +
      `favoriteGifts=${favoriteGiftCount} birthdays=${birthdayCount} ` +
      `missingNodes=${missingGraphNodes} fenceChecks=${restrictedNodeChecks} fenceViolations=${fenceViolations} | ` +
      `graphNodes=${graph.nodes.size}/${MIN_GRAPH_NODES}+ reachableFromGerbang=${visited.size}/${graph.nodes.size} (${reachPct}%) ` +
      `asymmetricEdges=${asymmetricEdges} invalidEdgeTargets=${invalidEdgeTargets} ` +
      `selfLoops=${selfLoops} dupEdges=${duplicateEdges} | ` +
      `errors=${errors.length} warnings=${warnings.length}`
  );
  console.log(
    `Sati fence bounds (ExpansionShops.luau): x=[${satiFence.lotX1}..${satiFence.lotX2}] z=[${satiFence.lotZ1}..${satiFence.lotZ2}]`
  );
  console.log(`Escort pairs (${escortPairs.size}): ${[...escortPairs].sort().join(", ")}`);

  for (const w of warnings) console.log(`WARN: ${w}`);
  for (const e of errors) console.log(`ERROR: ${e}`);

  if (errors.length > 0) {
    console.log("FAIL: npc_families_v5 & VillageWaypointGraph validation failed");
    process.exit(1);
  }
  console.log("PASS: npc_families_v5 & VillageWaypointGraph validation succeeded");
}

main();
