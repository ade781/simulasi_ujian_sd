#!/usr/bin/env node
'use strict';

/**
 * Batch v5 Fase 10 — Zero-dependency Node.js simulation & logic verification suite.
 * Parses real values from src/shared/Config.luau, src/server/Services/VillageWaypointGraph.luau,
 * and JSON datasets under data/ to verify non-trivial Batch v5 runtime contracts.
 */

const assert = require('assert');
const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');

function readText(relPath) {
  return fs.readFileSync(path.join(ROOT_DIR, relPath), 'utf8').replace(/^\uFEFF/, '');
}

function readJson(relPath) {
  return JSON.parse(readText(relPath));
}

// ---------------------------------------------------------------------------
// Minimal Luau comment stripper & literal table parser (zero dependencies)
// ---------------------------------------------------------------------------

function stripLuauComments(src) {
  let out = '';
  let i = 0;
  const n = src.length;

  function matchLongBracket(pos) {
    if (src[pos] !== '[') return -1;
    let j = pos + 1;
    while (j < n && src[j] === '=') j++;
    return src[j] === '[' ? j - pos - 1 : -1;
  }

  while (i < n) {
    const ch = src[i];
    if (ch === '"' || ch === "'") {
      const quote = ch;
      out += ch;
      i++;
      while (i < n) {
        const c = src[i];
        out += c;
        i++;
        if (c === '\\' && i < n) {
          out += src[i];
          i++;
        } else if (c === quote) {
          break;
        }
      }
      continue;
    }
    if (ch === '-' && src[i + 1] === '-') {
      const eqCount = matchLongBracket(i + 2);
      if (eqCount >= 0) {
        const closeTok = ']' + '='.repeat(eqCount) + ']';
        const closeIdx = src.indexOf(closeTok, i + 4 + eqCount);
        const end = closeIdx === -1 ? n : closeIdx + closeTok.length;
        for (let k = i; k < end; k++) out += src[k] === '\n' ? '\n' : ' ';
        i = end;
      } else {
        while (i < n && src[i] !== '\n') {
          out += ' ';
          i++;
        }
      }
      continue;
    }
    out += ch;
    i++;
  }
  return out;
}

function findMatchingBrace(src, openIdx) {
  let depth = 0;
  for (let i = openIdx; i < src.length; i++) {
    const ch = src[i];
    if (ch === '"' || ch === "'") {
      const quote = ch;
      i++;
      while (i < src.length) {
        if (src[i] === '\\') {
          i += 2;
          continue;
        }
        if (src[i] === quote) break;
        i++;
      }
      continue;
    }
    if (ch === '{') depth++;
    else if (ch === '}') {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

function parseLuauTableLiteral(src, startBraceIdx) {
  let i = startBraceIdx;
  const n = src.length;

  function skipWs() {
    while (i < n && /\s/.test(src[i])) i++;
  }

  function skipTypeCast() {
    skipWs();
    if (src[i] === ':' && src[i + 1] === ':') {
      i += 2;
      // Consume until top-level comma, closing brace, or closing paren.
      let depth = 0;
      while (i < n) {
        const ch = src[i];
        if (ch === '{' || ch === '(' || ch === '<') depth++;
        else if (ch === '}' || ch === ')' || ch === '>') {
          if (depth === 0) break;
          depth--;
        } else if (ch === ',' && depth === 0) {
          break;
        }
        i++;
      }
    }
  }

  function readString() {
    const quote = src[i++];
    let val = '';
    while (i < n) {
      const c = src[i++];
      if (c === '\\' && i < n) {
        const esc = src[i++];
        if (esc === 'n') val += '\n';
        else if (esc === 't') val += '\t';
        else val += esc;
      } else if (c === quote) {
        return val;
      } else {
        val += c;
      }
    }
    throw new Error('Unterminated Luau string literal');
  }

  function readIdent() {
    const start = i;
    while (i < n && /[A-Za-z0-9_.]/.test(src[i])) i++;
    return src.slice(start, i);
  }

  function readNumber() {
    const start = i;
    if (src[i] === '-') i++;
    while (i < n && /[0-9.]/.test(src[i])) i++;
    const num = Number(src.slice(start, i));
    if (!Number.isFinite(num)) throw new Error(`Invalid Luau number near: ${src.slice(start, i + 10)}`);
    return num;
  }

  function readValue() {
    skipWs();
    const ch = src[i];
    if (ch === '{') {
      const tbl = readTable();
      skipTypeCast();
      return tbl;
    }
    if (ch === '"' || ch === "'") {
      const str = readString();
      skipTypeCast();
      return str;
    }
    if (ch === '-' || (ch >= '0' && ch <= '9')) {
      const num = readNumber();
      skipTypeCast();
      return num;
    }
    const ident = readIdent();
    if (ident === 'true') {
      skipTypeCast();
      return true;
    }
    if (ident === 'false') {
      skipTypeCast();
      return false;
    }
    if (ident === 'nil') {
      skipTypeCast();
      return null;
    }
    if (ident === 'table.freeze') {
      skipWs();
      if (src[i] !== '(') throw new Error('Expected "(" after table.freeze');
      i++;
      const inner = readValue();
      skipWs();
      if (src[i] !== ')') throw new Error('Expected ")" closing table.freeze');
      i++;
      skipTypeCast();
      return inner;
    }
    throw new Error(`Unsupported Luau token "${ident}" near: ${src.slice(i - ident.length, i + 25)}`);
  }

  function readTable() {
    if (src[i] !== '{') throw new Error('Expected "{"');
    i++;
    const entries = [];
    let hasKey = false;
    let hasArray = false;
    let arrayIdx = 1;

    while (i < n) {
      skipWs();
      if (src[i] === '}') {
        i++;
        break;
      }
      if (src[i] === ',') {
        i++;
        continue;
      }
      if (src[i] === '[') {
        i++;
        const key = readValue();
        skipWs();
        if (src[i] !== ']') throw new Error('Expected "]" in table key');
        i++;
        skipWs();
        if (src[i] !== '=') throw new Error('Expected "=" after table key');
        i++;
        const val = readValue();
        entries.push({ key: String(key), value: val });
        hasKey = true;
      } else {
        const saved = i;
        if (/[A-Za-z_]/.test(src[i])) {
          const maybeKey = readIdent();
          skipWs();
          if (src[i] === '=' && src[i + 1] !== '=') {
            i++;
            const val = readValue();
            entries.push({ key: maybeKey, value: val });
            hasKey = true;
          } else {
            i = saved;
            const val = readValue();
            entries.push({ key: arrayIdx++, value: val });
            hasArray = true;
          }
        } else {
          const val = readValue();
          entries.push({ key: arrayIdx++, value: val });
          hasArray = true;
        }
      }
      skipWs();
      if (src[i] === ',') i++;
    }

    if (hasArray && !hasKey) {
      return entries.map((e) => e.value);
    }
    const obj = {};
    for (const e of entries) obj[e.key] = e.value;
    return obj;
  }

  return readTable();
}

function extractConfigValue(configCode, key) {
  const re = new RegExp(`\\b${key}\\s*=\\s*`);
  const m = re.exec(configCode);
  if (!m) throw new Error(`Key "${key}" not found in Config.luau`);
  let pos = m.index + m[0].length;
  while (pos < configCode.length && /\s/.test(configCode[pos])) pos++;
  if (configCode.startsWith('table.freeze', pos)) {
    const openBrace = configCode.indexOf('{', pos);
    if (openBrace === -1) throw new Error(`Expected table literal for "${key}"`);
    return parseLuauTableLiteral(configCode, openBrace);
  }
  if (configCode[pos] === '{') {
    return parseLuauTableLiteral(configCode, pos);
  }
  const scalarRe = /^(true|false|-?\d+(?:\.\d+)?|"[^"]*"|'[^']*')/;
  const sm = scalarRe.exec(configCode.slice(pos));
  if (!sm) throw new Error(`Could not parse scalar value for "${key}"`);
  const tok = sm[1];
  if (tok === 'true') return true;
  if (tok === 'false') return false;
  if (tok.startsWith('"') || tok.startsWith("'")) return tok.slice(1, -1);
  return Number(tok);
}

function parseVillageWaypointGraph(code) {
  const nodesMatch = /\blocal\s+NODES_M\b[^=]*=\s*table\.freeze\s*\(\s*\{/.exec(code);
  if (!nodesMatch) throw new Error('NODES_M not found in VillageWaypointGraph.luau');
  const nodesStart = nodesMatch.index + nodesMatch[0].length - 1;
  const nodesEnd = findMatchingBrace(code, nodesStart);
  const nodesBody = code.slice(nodesStart + 1, nodesEnd);

  const nodesM = {};
  const vecRe = /([A-Za-z0-9_]+)\s*=\s*Vector3\.new\(\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)/g;
  let vm;
  while ((vm = vecRe.exec(nodesBody)) !== null) {
    nodesM[vm[1]] = { x: Number(vm[2]), y: Number(vm[3]), z: Number(vm[4]) };
  }

  const edgesMatch = /\blocal\s+EDGES\b[^=]*=\s*table\.freeze\s*\(\s*\{/.exec(code);
  if (!edgesMatch) throw new Error('EDGES not found in VillageWaypointGraph.luau');
  const edgesStart = edgesMatch.index + edgesMatch[0].length - 1;
  const edges = parseLuauTableLiteral(code, edgesStart);
  return { nodesM, edges };
}

function bfsReachable(edges, startNode, targetNode) {
  if (startNode === targetNode) return true;
  const queue = [startNode];
  const visited = new Set([startNode]);
  let head = 0;
  while (head < queue.length) {
    const cur = queue[head++];
    const neighbors = edges[cur] || [];
    for (const next of neighbors) {
      if (next === targetNode) return true;
      if (!visited.has(next)) {
        visited.add(next);
        queue.push(next);
      }
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// Load real configs, graphs, and datasets
// ---------------------------------------------------------------------------

const configCode = stripLuauComments(readText('src/shared/Config.luau'));
const waypointCode = stripLuauComments(readText('src/server/Services/VillageWaypointGraph.luau'));
const weatherCode = stripLuauComments(readText('src/server/Services/WeatherService.luau'));
const secretCode = stripLuauComments(readText('src/server/Services/SecretMissionService.luau'));
const fishingCode = stripLuauComments(readText('src/server/Services/FishingService.luau'));
const clubCode = stripLuauComments(readText('src/server/Services/ClubService.luau'));
const miniGameCode = stripLuauComments(readText('src/server/Services/MiniGameService.luau'));

const CFG = {
  LIVE_ROBUX_ENABLED: extractConfigValue(configCode, 'LIVE_ROBUX_ENABLED'),
  MAX_ACTIVE_NPC_RIGS: extractConfigValue(configCode, 'MAX_ACTIVE_NPC_RIGS'),
  NPC_LOD_SPAWN_RADIUS_M: extractConfigValue(configCode, 'NPC_LOD_SPAWN_RADIUS_M'),
  NPC_LOD_DESPAWN_RADIUS_M: extractConfigValue(configCode, 'NPC_LOD_DESPAWN_RADIUS_M'),
  MIN_GRADE: extractConfigValue(configCode, 'MIN_GRADE'),
  MAX_GRADE: extractConfigValue(configCode, 'MAX_GRADE'),
  WEATHER_CONFIG: extractConfigValue(configCode, 'WEATHER_CONFIG'),
  FISHING_CONFIG: extractConfigValue(configCode, 'FISHING_CONFIG'),
  CLUB_CONFIG: extractConfigValue(configCode, 'CLUB_CONFIG'),
  MINIGAME_CONFIG: extractConfigValue(configCode, 'MINIGAME_CONFIG'),
  SECRET_MISSION_CONFIG: extractConfigValue(configCode, 'SECRET_MISSION_CONFIG'),
  SECRET_V7_CONFIG: /\bSECRET_V7_CONFIG\s*=/.test(configCode)
    ? extractConfigValue(configCode, 'SECRET_V7_CONFIG')
    : null,
};

const GRAPH = parseVillageWaypointGraph(waypointCode);
const NPC_DATA = readJson('data/npcs/npc_families_v5.json');
const SECRET_DATA = readJson('data/quests/secret_missions_v5.json');
const MINIGAME_DATA = readJson('data/minigames/minigames_v5.json');

// ---------------------------------------------------------------------------
// Deterministic RNG for reproducible simulations
// ---------------------------------------------------------------------------

function makeRng(seed) {
  let state = seed >>> 0;
  return function nextFloat() {
    // Mulberry32
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---------------------------------------------------------------------------
// Test runner
// ---------------------------------------------------------------------------

const suiteResults = [];
let totalFailed = 0;

function runSuite(name, fn) {
  try {
    const summary = fn();
    suiteResults.push({ ok: true, name, summary });
  } catch (err) {
    totalFailed++;
    suiteResults.push({ ok: false, name, error: err && err.message ? err.message : String(err) });
  }
}

// ---------------------------------------------------------------------------
// 1. Weather cycle determinism
// ---------------------------------------------------------------------------

runSuite('1. Weather cycle determinism', () => {
  const wCfg = CFG.WEATHER_CONFIG;
  const expectedCycle = ['cerah', 'berawan', 'gerimis', 'hujan_ringan', 'pelangi'];
  assert.deepStrictEqual(wCfg.cycle, expectedCycle, `Unexpected cycle: ${JSON.stringify(wCfg.cycle)}`);
  assert(
    Number.isFinite(wCfg.phaseDurationSec) && wCfg.phaseDurationSec > 0,
    'phaseDurationSec must be finite positive'
  );

  // Verify every state has finite positive duration & correct isRaining flag.
  for (const id of wCfg.cycle) {
    const dur = wCfg.stateDurations[id];
    assert(Number.isFinite(dur) && dur > 0, `Invalid duration for ${id}: ${dur}`);
    const st = wCfg.states[id];
    assert(st, `Missing state config for ${id}`);
    const shouldRain = id === 'gerimis' || id === 'hujan_ringan';
    assert.strictEqual(st.isRaining, shouldRain, `Unexpected isRaining for ${id}: ${st.isRaining}`);
    assert(Number.isFinite(st.fishingRareBonus) && st.fishingRareBonus >= 0, `Bad fishingRareBonus for ${id}`);
  }

  // Strictly higher fishingRareBonus during rain than clear/cloudy, and peak rain > all dry states.
  const cerahBonus = wCfg.states.cerah.fishingRareBonus;
  const berawanBonus = wCfg.states.berawan.fishingRareBonus;
  const gerimisBonus = wCfg.states.gerimis.fishingRareBonus;
  const hujanBonus = wCfg.states.hujan_ringan.fishingRareBonus;
  const pelangiBonus = wCfg.states.pelangi.fishingRareBonus;
  assert(gerimisBonus > cerahBonus && gerimisBonus > berawanBonus, 'gerimis bonus must exceed cerah/berawan');
  assert(
    hujanBonus > cerahBonus && hujanBonus > berawanBonus && hujanBonus > pelangiBonus,
    'hujan_ringan bonus must exceed all non-rain states'
  );

  // Simulate WeatherService heartbeat loop across 2 full cycles (10 transitions).
  assert(/\(currentCycleIndex\s*%\s*#CYCLE\)\s*\+\s*1/.test(weatherCode), 'WeatherService wrap-around formula missing');
  let cycleIdx = 0; // 0-based
  let elapsed = 0;
  let totalSimSec = 0;
  const visited = [wCfg.cycle[cycleIdx]];
  for (let tick = 0; tick < 1000 && visited.length <= wCfg.cycle.length * 2; tick++) {
    const step = 1.0;
    elapsed += step;
    totalSimSec += step;
    const dur = wCfg.stateDurations[wCfg.cycle[cycleIdx]];
    if (elapsed >= dur) {
      cycleIdx = (cycleIdx + 1) % wCfg.cycle.length;
      elapsed = 0;
      visited.push(wCfg.cycle[cycleIdx]);
    }
  }
  const expectedSequence = [
    ...expectedCycle,
    ...expectedCycle,
    'cerah',
  ];
  assert.deepStrictEqual(visited, expectedSequence, `Cycle drift: ${visited.join(' -> ')}`);

  return `cycle=${expectedCycle.join('->')}->cerah, totalCycleSec=${expectedCycle.reduce((a, id) => a + wCfg.stateDurations[id], 0)}s, rareBonus(cerah=${cerahBonus}, berawan=${berawanBonus}, gerimis=${gerimisBonus}, hujan=${hujanBonus}, pelangi=${pelangiBonus}), simulated=${totalSimSec}s`;
});

// ---------------------------------------------------------------------------
// 2. NPC LOD pool hysteresis & cap + rain shelter override
// ---------------------------------------------------------------------------

runSuite('2. NPC LOD pool hysteresis & cap', () => {
  const MAX_RIGS = CFG.MAX_ACTIVE_NPC_RIGS;
  const SPAWN_R = CFG.NPC_LOD_SPAWN_RADIUS_M;
  const DESPAWN_R = CFG.NPC_LOD_DESPAWN_RADIUS_M;

  assert.strictEqual(MAX_RIGS, 18, `Expected MAX_ACTIVE_NPC_RIGS=18, got ${MAX_RIGS}`);
  assert.strictEqual(SPAWN_R, 52, `Expected NPC_LOD_SPAWN_RADIUS_M=52, got ${SPAWN_R}`);
  assert.strictEqual(DESPAWN_R, 64, `Expected NPC_LOD_DESPAWN_RADIUS_M=64, got ${DESPAWN_R}`);
  assert(DESPAWN_R > SPAWN_R, 'Despawn radius must exceed spawn radius for hysteresis');

  const npcs = NPC_DATA.npcs;
  assert.strictEqual(npcs.length, 54, `Expected 54 NPCs in npc_families_v5.json, got ${npcs.length}`);
  const nodeCount = Object.keys(GRAPH.nodesM).length;
  assert(nodeCount >= 40, `Expected >=40 nodes in VillageWaypointGraph, got ${nodeCount}`);

  // Verify every NPC home, rainOverrideNode, and schedule node exists & is reachable.
  const reachableFailures = [];
  for (const npc of npcs) {
    if (!GRAPH.nodesM[npc.homeNode]) reachableFailures.push(`${npc.id}: missing homeNode ${npc.homeNode}`);
    if (!GRAPH.nodesM[npc.rainOverrideNode]) reachableFailures.push(`${npc.id}: missing rainOverrideNode ${npc.rainOverrideNode}`);
    for (const slot of npc.schedule) {
      if (!GRAPH.nodesM[slot.nodeId]) reachableFailures.push(`${npc.id}: missing schedule node ${slot.nodeId}`);
    }
    if (GRAPH.nodesM[npc.homeNode] && GRAPH.nodesM[npc.rainOverrideNode]) {
      if (!bfsReachable(GRAPH.edges, npc.homeNode, npc.rainOverrideNode)) {
        reachableFailures.push(`${npc.id}: rainOverrideNode ${npc.rainOverrideNode} unreachable from ${npc.homeNode}`);
      }
    }
  }
  assert.strictEqual(reachableFailures.length, 0, reachableFailures.join('; '));

  function activeSlot(npc, hour) {
    for (const s of npc.schedule) {
      if (s.startHour <= s.endHour ? hour >= s.startHour && hour < s.endHour : hour >= s.startHour || hour < s.endHour) {
        return s;
      }
    }
    return npc.schedule[0];
  }

  function distM(a, b) {
    const dx = a.x - b.x;
    const dy = a.y - b.y;
    const dz = a.z - b.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  // Build LOD pool simulator mirroring NpcLifeService.updateLodPool.
  function createLodSim() {
    const activeIds = new Set();
    return {
      activeIds,
      step(playerPos, npcStates) {
        for (const id of [...activeIds]) {
          const st = npcStates.get(id);
          if (!st || distM(st.pos, playerPos) > DESPAWN_R) {
            activeIds.delete(id);
          }
        }
        if (activeIds.size < MAX_RIGS) {
          const candidates = [];
          for (const st of npcStates.values()) {
            if (!activeIds.has(st.id)) {
              const d = distM(st.pos, playerPos);
              if (d <= SPAWN_R) candidates.push({ id: st.id, d });
            }
          }
          candidates.sort((a, b) => a.d - b.d);
          let i = 0;
          while (activeIds.size < MAX_RIGS && i < candidates.length) {
            activeIds.add(candidates[i++].id);
          }
        }
        return activeIds.size;
      },
    };
  }

  // Explicit hysteresis band verification (50m -> 58m -> 65m -> 58m -> 52m).
  const hystSim = createLodSim();
  const origin = { x: 0, y: 0, z: 0 };
  const dummyState = (x) => new Map([['test_npc', { id: 'test_npc', pos: { x, y: 0, z: 0 } }]]);
  assert.strictEqual(hystSim.step(origin, dummyState(50)), 1, 'Should spawn at 50m (<=52m)');
  assert.strictEqual(hystSim.step(origin, dummyState(58)), 1, 'Should stay active at 58m (hysteresis band)');
  assert.strictEqual(hystSim.step(origin, dummyState(65)), 0, 'Should despawn at 65m (>64m)');
  assert.strictEqual(hystSim.step(origin, dummyState(58)), 0, 'Should stay despawned at 58m (>52m)');
  assert.strictEqual(hystSim.step(origin, dummyState(52)), 1, 'Should spawn at exact 52m boundary');

  // 20-step movement tour across Dusun Cimpon with all 54 NPCs.
  const routeNodes = [
    'gerbang', 'lapangan_tengah', 'lapangan_utara', 'mushola_depan', 'teras_utara',
    'teras_tengah', 'kantin', 'teras_selatan', 'perpus_depan', 'loker_depan',
    'sd_gate_road', 'j1_gang_utara', 'g2_g3_junction', 'g3_north_res', 'g3_south_end',
    'j1_mid_south', 'j2_pertigaan', 'j2_merapi_front', 'masjid_gate_out', 'j2_nana_front',
  ];
  assert.strictEqual(routeNodes.length, 20, 'Expected 20 movement steps');

  const sim = createLodSim();
  let peakActive = 0;
  let minActive = Infinity;
  let rainStepChecked = false;

  for (let stepIdx = 0; stepIdx < routeNodes.length; stepIdx++) {
    const playerPos = GRAPH.nodesM[routeNodes[stepIdx]];
    assert(playerPos, `Missing route node ${routeNodes[stepIdx]}`);
    const hour = 7.0 + (stepIdx / 19) * 6.0; // 07:00 -> 13:00
    const isRaining = stepIdx >= 10 && stepIdx <= 14;
    const npcStates = new Map();

    for (const npc of npcs) {
      const targetNode = isRaining ? npc.rainOverrideNode : activeSlot(npc, hour).nodeId;
      assert(GRAPH.nodesM[targetNode], `Invalid target node ${targetNode} for ${npc.id}`);
      npcStates.set(npc.id, {
        id: npc.id,
        pos: GRAPH.nodesM[targetNode],
        targetNode,
        isSheltering: isRaining,
      });
    }

    if (isRaining) {
      for (const st of npcStates.values()) {
        assert.strictEqual(st.isSheltering, true, `${st.id} not sheltering during rain`);
        assert(GRAPH.nodesM[st.targetNode], `${st.id} shelter node missing`);
      }
      rainStepChecked = true;
    }

    const active = sim.step(playerPos, npcStates);
    assert(active <= MAX_RIGS, `Active rigs exceeded cap at step ${stepIdx}: ${active} > ${MAX_RIGS}`);
    if (active > peakActive) peakActive = active;
    if (active < minActive) minActive = active;
  }
  assert(rainStepChecked, 'Rain override steps were not executed');
  assert(peakActive === MAX_RIGS, `Expected simulation to actually saturate cap ${MAX_RIGS}, got peak=${peakActive}`);

  return `npcs=${npcs.length}, graphNodes=${nodeCount}, cap=${MAX_RIGS}, spawn=${SPAWN_R}m, despawn=${DESPAWN_R}m, 20-step active=[${minActive}..${peakActive}], rainShelter=${npcs.length}/${npcs.length} valid & reachable`;
});

// ---------------------------------------------------------------------------
// 3. SecretMission anti-spoiler & idempotency
// ---------------------------------------------------------------------------

runSuite('3. SecretMission anti-spoiler & idempotency', () => {
  const missions = SECRET_DATA.missions;
  const expectedTotalMissions =
    CFG.SECRET_V7_CONFIG && Number.isFinite(CFG.SECRET_V7_CONFIG.totalMissions)
      ? CFG.SECRET_V7_CONFIG.totalMissions
      : CFG.SECRET_MISSION_CONFIG.totalMissions;
  assert.strictEqual(missions.length, expectedTotalMissions, 'Mission count mismatch vs Config');
  assert(/status\s*~=\s*"undiscovered"/.test(secretCode), 'Missing anti-spoiler filter in SecretMissionService.luau');
  assert(/profile\.secretMissions\[def\.id\]\s*=\s*\{\s*status\s*=\s*"claimed"/.test(secretCode), 'Missing claim-before-reward ordering');

  const missionById = new Map(missions.map((m) => [m.id, m]));
  const profiles = new Map();
  const inFlight = new Set();
  const rewardsLedger = [];

  function getOrCreateProfile(uid) {
    if (!profiles.has(uid)) profiles.set(uid, { secretMissions: {}, coins: 0, stars: 0, xp: 0, badges: new Set(), titles: new Set() });
    return profiles.get(uid);
  }

  function getClientMissions(uid) {
    const stored = getOrCreateProfile(uid).secretMissions;
    const visible = [];
    for (const def of missions) {
      const entry = stored[def.id];
      if (entry && entry.status && entry.status !== 'undiscovered') {
        visible.push({
          id: def.id,
          status: entry.status,
          progress: entry.progress || 0,
          target: 1,
          title: def.title,
          description: def.description,
          hint: def.hint,
        });
      }
    }
    return {
      missions: visible,
      undiscoveredCount: Math.max(0, missions.length - visible.length),
      totalCount: missions.length,
    };
  }

  function claimMissionAtomic(uid, missionId) {
    const def = missionById.get(missionId);
    if (!def) return { ok: false, reason: 'mission_not_found' };
    if (inFlight.has(uid)) return { ok: false, reason: 'busy' };
    inFlight.add(uid);

    const profile = getOrCreateProfile(uid);
    const existing = profile.secretMissions[def.id];
    if (existing && existing.status === 'claimed') {
      inFlight.delete(uid);
      return { ok: true, reason: 'already_claimed', alreadyClaimed: true, rewardCoins: 0, rewardStars: 0, rewardXp: 0 };
    }

    profile.secretMissions[def.id] = { status: 'claimed', progress: 1, discoveredAt: 1000, completedAt: 1000 };
    const claimedCount = Object.values(profile.secretMissions).filter((s) => s.status === 'claimed').length;

    profile.coins += def.rewardCoins;
    profile.stars += def.rewardStars;
    profile.xp += def.rewardXp;
    rewardsLedger.push({ uid, missionId: def.id, coins: def.rewardCoins, stars: def.rewardStars, xp: def.rewardXp });

    let milestoneUnlocked = claimedCount >= 3 || def.id === 'sec_harta_waktu_hujan' || claimedCount >= missions.length;
    if (def.badgeId) profile.badges.add(def.badgeId);
    if (milestoneUnlocked) {
      profile.badges.add(CFG.SECRET_MISSION_CONFIG.badgeId);
      profile.titles.add('detektif_dusun_cimpon');
    }

    inFlight.delete(uid);
    return {
      ok: true,
      alreadyClaimed: false,
      rewardCoins: def.rewardCoins,
      rewardStars: def.rewardStars,
      rewardXp: def.rewardXp,
      milestoneUnlocked,
    };
  }

  const uid = 1001;
  // All undiscovered -> zero leaks.
  const emptyPayload = getClientMissions(uid);
  assert.strictEqual(emptyPayload.missions.length, 0, 'Expected 0 visible missions when all undiscovered');
  assert.strictEqual(emptyPayload.undiscoveredCount, expectedTotalMissions, `Expected undiscoveredCount=${expectedTotalMissions}`);
  const emptyJson = JSON.stringify(emptyPayload);
  for (const m of missions) {
    assert(!emptyJson.includes(m.title), `Spoiler leak: title "${m.title}"`);
    assert(!emptyJson.includes(m.hint), `Spoiler leak: hint for ${m.id}`);
    assert(!emptyJson.includes(m.description), `Spoiler leak: description for ${m.id}`);
  }

  // Explicit "undiscovered" record must still be hidden.
  getOrCreateProfile(uid).secretMissions[missions[0].id] = { status: 'undiscovered', progress: 0 };
  const explicitHiddenJson = JSON.stringify(getClientMissions(uid));
  assert(!explicitHiddenJson.includes(missions[0].title), 'Explicit undiscovered mission leaked title');

  // Double-trigger idempotency.
  const first = claimMissionAtomic(uid, 'sec_bekal_bu_sari');
  const second = claimMissionAtomic(uid, 'sec_bekal_bu_sari');
  assert.strictEqual(first.ok, true);
  assert.strictEqual(first.alreadyClaimed, false);
  assert.strictEqual(second.ok, true);
  assert.strictEqual(second.alreadyClaimed, true);
  assert.strictEqual(second.rewardCoins, 0);
  assert.strictEqual(rewardsLedger.length, 1, `Expected strictly 1 payout, got ${rewardsLedger.length}`);

  // After claiming 1 mission, the remaining missions stay completely unspoiled.
  const partialPayload = getClientMissions(uid);
  assert.strictEqual(partialPayload.missions.length, 1);
  assert.strictEqual(partialPayload.undiscoveredCount, expectedTotalMissions - 1);
  const partialJson = JSON.stringify(partialPayload);
  for (const m of missions) {
    if (m.id === 'sec_bekal_bu_sari') continue;
    assert(!partialJson.includes(m.title), `Partial leak: title "${m.title}"`);
    assert(!partialJson.includes(m.hint), `Partial leak: hint for ${m.id}`);
    assert(!partialJson.includes(m.description), `Partial leak: description for ${m.id}`);
  }

  // Verify 3-claim milestone unlocks Detektif badge & title.
  claimMissionAtomic(uid, 'sec_umpan_pak_nana');
  const third = claimMissionAtomic(uid, 'sec_catatan_perpus');
  assert.strictEqual(third.milestoneUnlocked, true, '3rd claim must unlock milestone');
  assert(getOrCreateProfile(uid).badges.has(CFG.SECRET_MISSION_CONFIG.badgeId));

  // Verify concurrent in-flight lock rejects re-entry.
  inFlight.add(uid);
  const busyRes = claimMissionAtomic(uid, 'sec_pesan_mandor_wip');
  assert.strictEqual(busyRes.ok, false);
  assert.strictEqual(busyRes.reason, 'busy');
  inFlight.delete(uid);

  return `missions=${missions.length}, undiscoveredLeaks=0, doubleTriggerPayouts=1, milestoneBadge=${CFG.SECRET_MISSION_CONFIG.badgeId}`;
});

// ---------------------------------------------------------------------------
// 4. Fishing economy & bite timing
// ---------------------------------------------------------------------------

runSuite('4. Fishing economy & bite timing', () => {
  const fCfg = CFG.FISHING_CONFIG;
  assert.strictEqual(CFG.LIVE_ROBUX_ENABLED, false, 'LIVE_ROBUX_ENABLED must remain false');
  assert.strictEqual(fCfg.maxBagTotal, 100, `Expected maxBagTotal=100, got ${fCfg.maxBagTotal}`);

  // Rod progression (Koin only: 0, 180, 450).
  const rodPrices = fCfg.rods.map((r) => r.coinPrice);
  assert.deepStrictEqual(rodPrices, [0, 180, 450], `Unexpected rod prices: ${JSON.stringify(rodPrices)}`);
  assert.deepStrictEqual(fCfg.rods.map((r) => r.tier), [1, 2, 3], 'Rod tiers must be 1, 2, 3');
  assert(fCfg.rods[2].biteSpeedMult > fCfg.rods[1].biteSpeedMult && fCfg.rods[1].biteSpeedMult > fCfg.rods[0].biteSpeedMult, 'biteSpeedMult must strictly increase');

  const RARITY_WEIGHTS = { common: 40, uncommon: 22, rare: 9, legendary: 3 };
  const RAIN_BOOST_BASE_MULT = 1.25;
  assert(/RAIN_BOOST_BASE_MULT\s*=\s*1\.25/.test(fishingCode), 'FishingService RAIN_BOOST_BASE_MULT mismatch');

  const speciesById = new Map(fCfg.species.map((s) => [s.id, s]));
  const rodsById = new Map(fCfg.rods.map((r) => [r.id, r]));

  function computeRareShare(rod, weatherId) {
    const wBonus = CFG.WEATHER_CONFIG.states[weatherId].fishingRareBonus;
    const isRain = weatherId === 'gerimis' || weatherId === 'hujan_ringan';
    const totalBonus = rod.rareBonus + wBonus;
    let totalW = 0;
    let rareLegW = 0;
    for (const sp of fCfg.species) {
      if (sp.minRodTier > rod.tier) continue;
      let w = RARITY_WEIGHTS[sp.rarity] || 10;
      if (sp.rarity === 'uncommon') w *= 1 + totalBonus * 0.5;
      else if (sp.rarity === 'rare') w *= 1 + totalBonus;
      else if (sp.rarity === 'legendary') w *= 1 + totalBonus * 1.5;
      if (isRain && sp.rainBoost) w *= RAIN_BOOST_BASE_MULT + wBonus;
      totalW += w;
      if (sp.rarity === 'rare' || sp.rarity === 'legendary') rareLegW += w;
    }
    return rareLegW / totalW;
  }

  const rod3 = rodsById.get('joran_karbon');
  const cerahShare = computeRareShare(rod3, 'cerah');
  const gerimisShare = computeRareShare(rod3, 'gerimis');
  const hujanShare = computeRareShare(rod3, 'hujan_ringan');
  assert(gerimisShare > cerahShare, `Rain bonus did not shift rare weight (gerimis ${gerimisShare} <= cerah ${cerahShare})`);
  assert(hujanShare > gerimisShare, `Heavy rain should exceed drizzle (hujan ${hujanShare} <= gerimis ${gerimisShare})`);

  // Simulate cast / early-reel / valid-reel / late-reel / rod buy / bag cap / atomic sellAll.
  const rng = makeRng(20260505);
  const state = {
    coins: 0,
    rodTier: 1,
    ownedRods: ['joran_bambu'],
    totalCaught: 0,
    fishBag: {},
    cast: null,
    inFlightSell: false,
  };

  function getBagTotal() {
    return Object.values(state.fishBag).reduce((a, b) => a + b, 0);
  }

  function getRod() {
    let best = fCfg.rods[0];
    for (const id of state.ownedRods) {
      const r = rodsById.get(id);
      if (r && r.tier > best.tier) best = r;
    }
    return best;
  }

  function cast(now) {
    if (state.cast && now <= state.cast.biteExpiresAt) return { ok: false, reason: 'already_cast' };
    const rod = getRod();
    const baseWait = fCfg.biteWaitMinSec + rng() * (fCfg.biteWaitMaxSec - fCfg.biteWaitMinSec);
    const wait = baseWait / Math.max(1, rod.biteSpeedMult);
    state.cast = { biteReadyAt: now + wait, biteExpiresAt: now + wait + fCfg.biteWindowSec };
    return { ok: true, biteWaitSec: wait };
  }

  function reel(now) {
    if (!state.cast) return { ok: false, reason: 'no_active_cast' };
    if (now < state.cast.biteReadyAt) {
      state.cast = null;
      return { ok: false, reason: 'too_early' };
    }
    if (now > state.cast.biteExpiresAt) {
      state.cast = null;
      return { ok: false, reason: 'too_late' };
    }
    // Consume cast before updating bag.
    state.cast = null;
    if (getBagTotal() >= fCfg.maxBagTotal) return { ok: false, reason: 'bag_full' };
    const eligible = fCfg.species.filter((s) => s.minRodTier <= getRod().tier);
    const sp = eligible[Math.floor(rng() * eligible.length)];
    state.fishBag[sp.id] = (state.fishBag[sp.id] || 0) + 1;
    state.totalCaught += 1;
    return { ok: true, species: sp };
  }

  function buyRod(rodId) {
    const rod = rodsById.get(rodId);
    if (!rod) return { ok: false, reason: 'unknown_rod' };
    if (state.ownedRods.includes(rod.id)) return { ok: true, alreadyOwned: true };
    if (state.coins < rod.coinPrice) return { ok: false, reason: 'insufficient_coins' };
    state.coins -= rod.coinPrice;
    state.ownedRods.push(rod.id);
    if (rod.tier > state.rodTier) state.rodTier = rod.tier;
    return { ok: true, rodTier: state.rodTier };
  }

  function sellAll(simulatePayoutFailure = false) {
    if (state.inFlightSell) return { ok: false, reason: 'in_flight' };
    state.inFlightSell = true;
    const snapshot = { ...state.fishBag };
    let count = 0;
    let coinsEarned = 0;
    for (const [id, qty] of Object.entries(state.fishBag)) {
      const sp = speciesById.get(id);
      if (sp && qty > 0) {
        count += qty;
        coinsEarned += sp.coinValue * qty;
      }
    }
    if (count === 0) {
      state.inFlightSell = false;
      return { ok: false, reason: 'empty_bag', soldCount: 0, coinsEarned: 0 };
    }
    // Clear bag BEFORE awarding coins (atomic sell contract).
    state.fishBag = {};
    if (simulatePayoutFailure) {
      for (const [id, qty] of Object.entries(snapshot)) {
        state.fishBag[id] = Math.min(fCfg.maxBagTotal, (state.fishBag[id] || 0) + qty);
      }
      state.inFlightSell = false;
      return { ok: false, reason: 'reward_failed', soldCount: 0, coinsEarned: 0 };
    }
    state.coins += coinsEarned;
    state.inFlightSell = false;
    return { ok: true, soldCount: count, coinsEarned };
  }

  // Timing checks.
  assert.strictEqual(reel(0).reason, 'no_active_cast');
  const c1 = cast(0);
  assert.strictEqual(c1.ok, true);
  assert.strictEqual(cast(0.1).reason, 'already_cast');
  assert.strictEqual(reel(c1.biteWaitSec - 0.01).reason, 'too_early');
  assert.strictEqual(reel(c1.biteWaitSec).reason, 'no_active_cast', 'Early reel must consume cast');

  const c2 = cast(10);
  assert.strictEqual(reel(10 + c2.biteWaitSec + fCfg.biteWindowSec + 0.01).reason, 'too_late');

  const c3 = cast(20);
  const okCatch = reel(20 + c3.biteWaitSec + 0.5);
  assert.strictEqual(okCatch.ok, true);
  assert.strictEqual(reel(20 + c3.biteWaitSec + 0.6).reason, 'no_active_cast', 'Valid reel must prevent double-reel');

  // Fill to cap=100, then verify 101st fails.
  for (let i = 1; i < fCfg.maxBagTotal; i++) {
    const c = cast(100 + i * 20);
    assert.strictEqual(reel(100 + i * 20 + c.biteWaitSec + 0.1).ok, true);
  }
  assert.strictEqual(getBagTotal(), 100);
  const overflowCast = cast(5000);
  assert.strictEqual(reel(5000 + overflowCast.biteWaitSec + 0.1).reason, 'bag_full');
  assert.strictEqual(state.totalCaught, 100, 'bag_full must not increment totalCaught');

  // Payout failure restores bag atomically without coin gain.
  const failSell = sellAll(true);
  assert.strictEqual(failSell.reason, 'reward_failed');
  assert.strictEqual(getBagTotal(), 100, 'Failed payout must restore fish bag');
  assert.strictEqual(state.coins, 0);

  // In-flight lock blocks concurrent double-sell.
  state.inFlightSell = true;
  assert.strictEqual(sellAll(false).reason, 'in_flight');
  state.inFlightSell = false;

  // Normal atomic sell & immediate double-sell attempt.
  const sell1 = sellAll(false);
  assert.strictEqual(sell1.ok, true);
  assert.strictEqual(sell1.soldCount, 100);
  assert(sell1.coinsEarned > 0);
  assert.strictEqual(getBagTotal(), 0);
  const sell2 = sellAll(false);
  assert.strictEqual(sell2.reason, 'empty_bag');
  assert.strictEqual(state.coins, sell1.coinsEarned, 'Double-sell must not award extra coins');

  // Rod tier progression.
  state.coins = 179;
  assert.strictEqual(buyRod('joran_fiberglass').reason, 'insufficient_coins');
  state.coins = 630;
  assert.strictEqual(buyRod('joran_fiberglass').rodTier, 2);
  assert.strictEqual(buyRod('joran_karbon').rodTier, 3);
  assert.strictEqual(state.coins, 0);

  return `rodPrices=[${rodPrices.join(',')}], rareShare(cerah=${(cerahShare * 100).toFixed(1)}%, gerimis=${(gerimisShare * 100).toFixed(1)}%, hujan=${(hujanShare * 100).toFixed(1)}%), bagCap=100, sellAllPayout=${sell1.coinsEarned}, doubleSell=blocked`;
});

// ---------------------------------------------------------------------------
// 5. Club ranking & switch cooldown
// ---------------------------------------------------------------------------

runSuite('5. Club ranking & switch cooldown', () => {
  const cCfg = CFG.CLUB_CONFIG;
  assert.strictEqual(cCfg.clubs.length, 4, `Expected 4 clubs, got ${cCfg.clubs.length}`);
  assert.strictEqual(cCfg.switchCooldownSec, 300, `Expected switchCooldownSec=300, got ${cCfg.switchCooldownSec}`);
  assert.strictEqual(cCfg.ranks.pengurusPoints, 100);
  assert.strictEqual(cCfg.ranks.kaptenPoints, 350);

  const uniqueClubIds = new Set(cCfg.clubs.map((c) => c.id));
  const uniquePinIds = new Set(cCfg.clubs.map((c) => c.pinId));
  assert.strictEqual(uniqueClubIds.size, 4, 'Club IDs must be unique');
  assert.strictEqual(uniquePinIds.size, 4, 'Club pinIds must be unique');

  // Mirror ClubService.getCurrentWeekId (UTC year + %W clamped 1..53 -> YYYY_WXX).
  assert(/string\.format\("%s_W%02d"/.test(clubCode), 'ClubService weekId format missing');
  assert(/MIN_POINTS_ADD\s*=\s*1/.test(clubCode) && /MAX_POINTS_ADD\s*=\s*100/.test(clubCode), 'ClubService clamp constants mismatch');

  function getWeekId(date) {
    const year = date.getUTCFullYear();
    const jan1 = new Date(Date.UTC(year, 0, 1));
    const dayOfYear = Math.floor((date - jan1) / 86400000);
    // %W counts Monday-based weeks starting at 0 before the first Monday.
    const jan1Dow = jan1.getUTCDay(); // 0=Sun..6=Sat
    const daysToFirstMon = (8 - jan1Dow) % 7;
    let week = dayOfYear < daysToFirstMon ? 0 : Math.floor((dayOfYear - daysToFirstMon) / 7) + 1;
    if (week < 1) week = 1;
    else if (week > 53) week = 53;
    return `${year}_W${String(week).padStart(2, '0')}`;
  }

  const weekKeyRe = /^\d{4}_W(0[1-9]|[1-4]\d|5[0-3])$/;
  const sampleDates = [
    new Date('2026-01-01T00:00:00Z'),
    new Date('2026-06-15T12:00:00Z'),
    new Date('2026-12-30T13:28:50Z'),
    new Date('2026-12-31T23:59:59Z'),
  ];
  const weekKeys = sampleDates.map((d) => {
    const k = getWeekId(d);
    assert(weekKeyRe.test(k), `Invalid week key "${k}" for ${d.toISOString()}`);
    return k;
  });

  function computeRank(totalPoints) {
    if (totalPoints >= cCfg.ranks.kaptenPoints) return 'kapten';
    if (totalPoints >= cCfg.ranks.pengurusPoints) return 'pengurus';
    return 'anggota';
  }

  const member = { clubId: null, lastSwitchAt: 0, totalPoints: 0, weeklyPoints: 0, rank: 'anggota', pins: [] };

  function joinClub(clubId, now) {
    if (!uniqueClubIds.has(clubId)) return { ok: false, reason: 'invalid_club' };
    if (member.clubId === clubId) return { ok: false, reason: 'already_joined' };
    if (member.clubId !== null) {
      const elapsed = now - member.lastSwitchAt;
      if (member.lastSwitchAt > 0 && elapsed < cCfg.switchCooldownSec) {
        return { ok: false, reason: 'cooldown', cooldownRemaining: cCfg.switchCooldownSec - elapsed };
      }
    }
    member.clubId = clubId;
    member.lastSwitchAt = now;
    const def = cCfg.clubs.find((c) => c.id === clubId);
    if (!member.pins.includes(def.pinId)) member.pins.push(def.pinId);
    return { ok: true, clubId };
  }

  function addPoints(rawPoints) {
    if (!Number.isFinite(rawPoints) || rawPoints <= 0) return { ok: false, delta: 0 };
    const delta = Math.max(1, Math.min(100, Math.floor(rawPoints)));
    member.totalPoints += delta;
    member.weeklyPoints += delta;
    member.rank = computeRank(member.totalPoints);
    if (member.rank === 'kapten') {
      const kapPin = `pin_kapten_${member.clubId}`;
      if (!member.pins.includes(kapPin)) member.pins.push(kapPin);
    }
    return { ok: true, delta, rank: member.rank, totalPoints: member.totalPoints };
  }

  // Cooldown enforcement.
  assert.strictEqual(joinClub('pramuka', 1000).ok, true);
  assert.strictEqual(joinClub('pramuka', 1010).reason, 'already_joined');
  const blocked = joinClub('sains_mipa', 1299);
  assert.strictEqual(blocked.reason, 'cooldown');
  assert.strictEqual(blocked.cooldownRemaining, 1);
  assert.strictEqual(joinClub('sains_mipa', 1300).ok, true);

  // Points clamping & rank thresholds.
  assert.strictEqual(addPoints(0).ok, false);
  assert.strictEqual(addPoints(-50).ok, false);
  assert.strictEqual(addPoints(1.9).delta, 1);
  assert.strictEqual(member.rank, 'anggota');
  assert.strictEqual(addPoints(98).totalPoints, 99);
  assert.strictEqual(member.rank, 'anggota');
  assert.strictEqual(addPoints(1).rank, 'pengurus');
  assert.strictEqual(addPoints(999).delta, 100, 'Points >100 must clamp to 100');
  assert.strictEqual(member.totalPoints, 200);
  assert.strictEqual(addPoints(100).totalPoints, 300);
  assert.strictEqual(addPoints(49).rank, 'pengurus');
  assert.strictEqual(addPoints(1).rank, 'kapten');
  assert(member.pins.includes('pin_kapten_sains_mipa'));

  return `clubs=4, weekKeys=[${weekKeys.join(', ')}], cooldown=300s, ranks(99=anggota,100=pengurus,350=kapten), clamp(999->100,0->rejected)`;
});

// ---------------------------------------------------------------------------
// 6. MiniGame scoring & anti-farming
// ---------------------------------------------------------------------------

runSuite('6. MiniGame scoring & anti-farming', () => {
  const mCfg = CFG.MINIGAME_CONFIG;
  assert.strictEqual(mCfg.questionsPerSession, 5);
  assert.strictEqual(mCfg.dailyRewardCapPerGame, 6);
  assert.strictEqual(mCfg.sessionCooldownSec, 8);
  assert.strictEqual(mCfg.comboBonusCap, 10);
  assert.strictEqual(mCfg.games.length, 4);
  assert(/MIN_EXPLANATION_LEN\s*=\s*25/.test(miniGameCode), 'MiniGameService MIN_EXPLANATION_LEN mismatch');

  const gameIds = mCfg.games.map((g) => g.id);
  let totalQuestions = 0;
  let leakedCorrectIndex = 0;
  let leakedExplanation = 0;

  function toClientQuestion(q) {
    return {
      id: q.id,
      gameId: q.gameId,
      prompt: q.prompt,
      options: [...q.options],
      grade: q.grade,
      hint: q.hint,
    };
  }

  // Validate ALL 64 questions and verify client payload strips correctIndex & explanation.
  for (const gameId of gameIds) {
    const list = MINIGAME_DATA.games[gameId];
    assert(Array.isArray(list) && list.length === 16, `Expected 16 questions for ${gameId}, got ${list ? list.length : 0}`);
    for (const q of list) {
      totalQuestions++;
      assert.strictEqual(q.gameId, gameId, `Mismatched gameId on ${q.id}`);
      assert(Array.isArray(q.options) && q.options.length === 4, `${q.id} must have 4 options`);
      assert(Number.isInteger(q.correctIndex) && q.correctIndex >= 0 && q.correctIndex <= 3, `Invalid correctIndex on ${q.id}`);
      assert(q.grade >= CFG.MIN_GRADE && q.grade <= CFG.MAX_GRADE, `Invalid grade on ${q.id}`);
      assert(typeof q.explanation === 'string' && q.explanation.length >= 25, `Short explanation on ${q.id}`);

      const clientPayload = toClientQuestion(q);
      if ('correctIndex' in clientPayload) leakedCorrectIndex++;
      if ('explanation' in clientPayload) leakedExplanation++;
      assert(!Object.prototype.hasOwnProperty.call(clientPayload, 'correctIndex'), `correctIndex leaked on ${q.id}`);
    }
  }
  assert.strictEqual(totalQuestions, 64, `Expected 64 total questions, got ${totalQuestions}`);
  assert.strictEqual(leakedCorrectIndex, 0);
  assert.strictEqual(leakedExplanation, 0);

  // Simulate cooldown, combo bonus cap (10), and daily reward cap (6).
  let lastStartClock = null;
  const stats = {};

  function startSession(gameId, nowClock, dayKey) {
    if (lastStartClock !== null && nowClock - lastStartClock < mCfg.sessionCooldownSec) {
      return { ok: false, reason: 'cooldown', cooldownRemaining: Math.ceil(mCfg.sessionCooldownSec - (nowClock - lastStartClock)) };
    }
    lastStartClock = nowClock;
    const pool = MINIGAME_DATA.games[gameId].slice(0, mCfg.questionsPerSession);
    const st = stats[gameId] || { plays: 0, bestScore: 0, lastPlayedDay: '', rewardsToday: 0 };
    const rewardsToday = st.lastPlayedDay === dayKey ? st.rewardsToday : 0;
    return {
      ok: true,
      session: {
        gameId,
        questions: pool,
        score: 0,
        combo: 0,
        maxCombo: 0,
        correctCount: 0,
        dayKey,
      },
      firstQuestionClient: toClientQuestion(pool[0]),
      rewardEligible: rewardsToday < mCfg.dailyRewardCapPerGame,
    };
  }

  function finishSession(session, answers) {
    for (let i = 0; i < session.questions.length; i++) {
      const q = session.questions[i];
      if (answers[i] === q.correctIndex) {
        session.correctCount++;
        session.combo++;
        if (session.combo > session.maxCombo) session.maxCombo = session.combo;
        const comboBonus = Math.min(Math.max(0, session.combo - 1), mCfg.comboBonusCap);
        session.score += 10 + comboBonus;
      } else {
        session.combo = 0;
      }
    }
    const prev = stats[session.gameId] || { plays: 0, bestScore: 0, lastPlayedDay: '', rewardsToday: 0 };
    const prevRewards = prev.lastPlayedDay === session.dayKey ? prev.rewardsToday : 0;
    const rewardEligible = prevRewards < mCfg.dailyRewardCapPerGame;
    const rewardsToday = rewardEligible ? prevRewards + 1 : prevRewards;
    stats[session.gameId] = {
      plays: prev.plays + 1,
      bestScore: Math.max(prev.bestScore, session.score),
      lastPlayedDay: session.dayKey,
      rewardsToday,
    };
    const comboBonus = Math.min(Math.max(0, session.maxCombo - 1), mCfg.comboBonusCap);
    return {
      score: session.score,
      maxCombo: session.maxCombo,
      rewardEligible,
      rewardsToday,
      coinsAwarded: rewardEligible && session.correctCount > 0 ? session.correctCount * mCfg.coinPerCorrect + comboBonus : 0,
      xpAwarded: rewardEligible && session.correctCount > 0 ? session.correctCount * mCfg.xpPerCorrect + comboBonus : 0,
      clubPointsAwarded: rewardEligible ? mCfg.clubPointsPerFinish : 0,
    };
  }

  // Cooldown check.
  const s1 = startSession('math_sprint', 100, '2026-12-30');
  assert.strictEqual(s1.ok, true);
  assert(!('correctIndex' in s1.firstQuestionClient));
  const tooSoon = startSession('math_sprint', 107.9, '2026-12-30');
  assert.strictEqual(tooSoon.reason, 'cooldown');
  const r1 = finishSession(s1.session, s1.session.questions.map((q) => q.correctIndex));
  assert.strictEqual(r1.score, 60, `5-streak expected score=60 (10+11+12+13+14), got ${r1.score}`);
  assert.strictEqual(r1.coinsAwarded, 24, 'Expected 5*4 + 4 combo = 24 coins');
  assert.strictEqual(r1.xpAwarded, 34, 'Expected 5*6 + 4 combo = 34 XP');
  assert.strictEqual(r1.clubPointsAwarded, 8);

  // Sessions 2..6 still eligible, session 7 capped.
  for (let i = 2; i <= 6; i++) {
    const s = startSession('math_sprint', 100 + i * 10, '2026-12-30');
    assert.strictEqual(s.ok, true);
    const res = finishSession(s.session, s.session.questions.map((q) => q.correctIndex));
    assert.strictEqual(res.rewardEligible, true, `Session ${i} should be eligible`);
    assert.strictEqual(res.rewardsToday, i);
  }
  const s7 = startSession('math_sprint', 200, '2026-12-30');
  const r7 = finishSession(s7.session, s7.session.questions.map((q) => q.correctIndex));
  assert.strictEqual(r7.rewardEligible, false, 'Session 7 on same UTC day must be capped');
  assert.strictEqual(r7.coinsAwarded, 0);
  assert.strictEqual(r7.xpAwarded, 0);
  assert.strictEqual(r7.clubPointsAwarded, 0);

  // Next UTC day resets daily cap.
  const sNext = startSession('math_sprint', 220, '2026-12-31');
  const rNext = finishSession(sNext.session, sNext.session.questions.map((q) => q.correctIndex));
  assert.strictEqual(rNext.rewardEligible, true);
  assert.strictEqual(rNext.rewardsToday, 1);

  // Combo bonus cap math check at high combo (15).
  const highComboBonus = Math.min(Math.max(0, 15 - 1), mCfg.comboBonusCap);
  assert.strictEqual(highComboBonus, 10, 'Combo bonus must cap at 10');

  return `questions=${totalQuestions}, leakedCorrectIndex=0, sessionCooldown=8s, dailyCap=6/day (7th=0 reward, nextDay=reset), comboCap=10`;
});

// ---------------------------------------------------------------------------
// Print report & exit
// ---------------------------------------------------------------------------

console.log('=== Batch v5 Fase 10 Logic Simulation Suite ===');
for (const r of suiteResults) {
  if (r.ok) {
    console.log(`[PASS] ${r.name}`);
    console.log(`       ${r.summary}`);
  } else {
    console.log(`[FAIL] ${r.name}`);
    console.log(`       ${r.error}`);
  }
}
console.log('-----------------------------------------------');
console.log(
  `Result: ${totalFailed === 0 ? 'PASS' : 'FAIL'} (${suiteResults.length - totalFailed}/${suiteResults.length} passed, ${totalFailed} failed)`
);

process.exit(totalFailed === 0 ? 0 : 1);
