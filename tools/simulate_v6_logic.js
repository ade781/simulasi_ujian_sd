#!/usr/bin/env node
'use strict';

/**
 * Batch v6 Fase 10 — Zero-dependency Node.js simulation & logic verification suite.
 * Parses live values from src/shared/Config.luau, src/server/Services/VillageWaypointGraph.luau,
 * data/economy/v6_economy_data.json, v6 services, and all 6 v6 MapBuilder files.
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
    for (const next of edges[cur] || []) {
      if (next === targetNode) return true;
      if (!visited.has(next)) {
        visited.add(next);
        queue.push(next);
      }
    }
  }
  return false;
}

function distM(a, b) {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const dz = b.z - a.z;
  return Math.sqrt(dx * dx + dy * dy + dz * dz);
}

// ---------------------------------------------------------------------------
// Load live configs, graph, economy dataset, and services
// ---------------------------------------------------------------------------

const configCode = stripLuauComments(readText('src/shared/Config.luau'));
const waypointCode = stripLuauComments(readText('src/server/Services/VillageWaypointGraph.luau'));
const farmCode = stripLuauComments(readText('src/server/Services/FarmService.luau'));
const koperasiCode = stripLuauComments(readText('src/server/Services/KoperasiService.luau'));
const kitchenCode = stripLuauComments(readText('src/server/Services/KitchenService.luau'));
const deliveryCode = stripLuauComments(readText('src/server/Services/DeliveryService.luau'));
const playgroundCode = stripLuauComments(readText('src/server/Services/PlaygroundService.luau'));

const CFG = {
  LIVE_ROBUX_ENABLED: extractConfigValue(configCode, 'LIVE_ROBUX_ENABLED'),
  STUDS_PER_METER: extractConfigValue(configCode, 'STUDS_PER_METER'),
  FISHING_CONFIG: extractConfigValue(configCode, 'FISHING_CONFIG'),
  FARM_CONFIG: extractConfigValue(configCode, 'FARM_CONFIG'),
  KOPERASI_CONFIG: extractConfigValue(configCode, 'KOPERASI_CONFIG'),
  KITCHEN_CONFIG: extractConfigValue(configCode, 'KITCHEN_CONFIG'),
  DELIVERY_CONFIG: extractConfigValue(configCode, 'DELIVERY_CONFIG'),
  PLAYGROUND_CONFIG: extractConfigValue(configCode, 'PLAYGROUND_CONFIG'),
};

const ECON_JSON = readJson('data/economy/v6_economy_data.json');
const GRAPH = parseVillageWaypointGraph(waypointCode);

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
// 1. Farm cycle (plant -> water -> harvest -> sell)
// ---------------------------------------------------------------------------

runSuite('1. Farm cycle (plant -> water -> harvest -> sell)', () => {
  const fCfg = CFG.FARM_CONFIG;
  assert.deepStrictEqual(ECON_JSON.farm, fCfg, 'FARM_CONFIG mismatch vs v6_economy_data.json');
  assert.strictEqual(fCfg.waterSpeedMult, 1.35, `Expected waterSpeedMult=1.35, got ${fCfg.waterSpeedMult}`);
  assert(/math\.max\s*\(\s*1\s*,\s*math\.floor\s*\(\s*remaining\s*\/\s*WATER_SPEED_MULT\s*\)\s*\)/.test(farmCode), 'FarmService water formula missing');

  const cropsById = new Map(fCfg.crops.map((c) => [c.id, c]));
  const WATER_MULT = Math.max(1.0, fCfg.waterSpeedMult);
  const MAX_ROI_PER_MIN = 120;

  function createFarmSim(startCoins) {
    return {
      coins: startCoins,
      plots: Array.from({ length: fCfg.plotCount }, () => ({ cropId: null, plantedAt: null, watered: false, readyAt: null })),
      cropBag: {},
      totalHarvested: 0,
      plant(idx, cropId, now) {
        const crop = cropsById.get(cropId);
        if (!crop) return { ok: false, reason: 'unknown_crop' };
        const plot = this.plots[idx - 1];
        if (plot.cropId !== null) return { ok: false, reason: 'plot_occupied' };
        if (this.coins < crop.seedCost) return { ok: false, reason: 'insufficient_coins' };
        this.coins -= crop.seedCost;
        plot.cropId = crop.id;
        plot.plantedAt = now;
        plot.watered = false;
        plot.readyAt = now + crop.growSec;
        return { ok: true, remainingSec: crop.growSec, readyAt: plot.readyAt };
      },
      water(idx, now) {
        const plot = this.plots[idx - 1];
        if (plot.cropId === null || plot.readyAt === null) return { ok: false, reason: 'plot_empty' };
        if (plot.watered) return { ok: false, reason: 'already_watered' };
        const remaining = plot.readyAt - now;
        if (remaining <= 0) return { ok: false, reason: 'already_ready' };
        const newRemaining = Math.max(1, Math.floor(remaining / WATER_MULT));
        plot.watered = true;
        plot.readyAt = now + newRemaining;
        return { ok: true, prevRemaining: remaining, remainingSec: newRemaining, readyAt: plot.readyAt };
      },
      remainingAt(idx, now) {
        const plot = this.plots[idx - 1];
        if (plot.cropId === null || plot.readyAt === null) return null;
        return Math.max(0, plot.readyAt - now);
      },
      harvest(idx, now) {
        const plot = this.plots[idx - 1];
        if (plot.cropId === null || plot.readyAt === null) return { ok: false, reason: 'plot_empty' };
        if (plot.readyAt - now > 0) return { ok: false, reason: 'not_ready' };
        const cropId = plot.cropId;
        plot.cropId = null;
        plot.plantedAt = null;
        plot.watered = false;
        plot.readyAt = null;
        this.cropBag[cropId] = (this.cropBag[cropId] || 0) + 1;
        this.totalHarvested++;
        return { ok: true, cropId };
      },
      sell(cropId) {
        const owned = this.cropBag[cropId] || 0;
        if (owned <= 0) return { ok: false, reason: 'empty_bag' };
        const crop = cropsById.get(cropId);
        delete this.cropBag[cropId];
        const earned = owned * crop.sellValue;
        this.coins += earned;
        return { ok: true, soldCount: owned, coinsEarned: earned };
      },
    };
  }

  let minRoiPerMin = Infinity;
  let maxRoiPerMin = -Infinity;
  const sim = createFarmSim(500);

  for (const crop of fCfg.crops) {
    const t0 = 1_700_000_000;
    const beforeCoins = sim.coins;

    const p = sim.plant(1, crop.id, t0);
    assert.strictEqual(p.ok, true, `plant failed for ${crop.id}`);
    assert.strictEqual(sim.plant(1, crop.id, t0).reason, 'plot_occupied', 'occupied plot allowed double-plant');

    const w = sim.water(1, t0);
    assert.strictEqual(w.ok, true, `water failed for ${crop.id}`);
    assert(w.remainingSec < w.prevRemaining, `waterSpeedMult did not shorten growSec for ${crop.id}`);
    assert.strictEqual(w.remainingSec, Math.max(1, Math.floor(crop.growSec / WATER_MULT)));
    assert.strictEqual(sim.water(1, t0).reason, 'already_watered', 'double-water should be blocked');

    // Before readyAt: not ready
    assert.strictEqual(sim.harvest(1, w.readyAt - 1).reason, 'not_ready', `early harvest allowed for ${crop.id}`);

    // Offline growth simulation: jump directly past readyAt
    const offlineNow = w.readyAt + 3600;
    assert.strictEqual(sim.remainingAt(1, offlineNow), 0, `offline remainingSec != 0 for ${crop.id}`);
    assert.strictEqual(sim.harvest(1, offlineNow).ok, true, `offline harvest failed for ${crop.id}`);
    assert.strictEqual(sim.harvest(1, offlineNow).reason, 'plot_empty', `double-harvest allowed for ${crop.id}`);

    const s = sim.sell(crop.id);
    assert.strictEqual(s.ok, true, `sell failed for ${crop.id}`);
    assert.strictEqual(s.coinsEarned, crop.sellValue);
    assert.strictEqual(sim.sell(crop.id).reason, 'empty_bag', `double-sell allowed for ${crop.id}`);

    const profit = sim.coins - beforeCoins;
    assert.strictEqual(profit, crop.sellValue - crop.seedCost);
    assert(profit > 0, `non-positive profit for ${crop.id}: ${profit}`);

    const roiPerMin = (profit / crop.growSec) * 60;
    const wateredRoiPerMin = (profit / w.remainingSec) * 60;
    assert(roiPerMin > 0 && roiPerMin <= MAX_ROI_PER_MIN, `unbounded ROI for ${crop.id}: ${roiPerMin.toFixed(1)}/min`);
    assert(wateredRoiPerMin > roiPerMin && wateredRoiPerMin <= MAX_ROI_PER_MIN, `watered ROI out of bounds for ${crop.id}: ${wateredRoiPerMin.toFixed(1)}/min`);
    minRoiPerMin = Math.min(minRoiPerMin, roiPerMin);
    maxRoiPerMin = Math.max(maxRoiPerMin, wateredRoiPerMin);
  }

  return `crops=${fCfg.crops.length}, plots=${fCfg.plotCount}, waterSpeedMult=${WATER_MULT}x, doubleHarvest=blocked, offlineGrowth=ok, roiPerMin=[${minRoiPerMin.toFixed(1)}..${maxRoiPerMin.toFixed(1)}]`;
});

// ---------------------------------------------------------------------------
// 2. Koperasi anti-dupe & bonus cap
// ---------------------------------------------------------------------------

runSuite('2. Koperasi anti-dupe & bonus cap', () => {
  const kCfg = CFG.KOPERASI_CONFIG;
  assert.strictEqual(CFG.LIVE_ROBUX_ENABLED, false, 'LIVE_ROBUX_ENABLED must be false');
  assert.deepStrictEqual(ECON_JSON.koperasi, kCfg, 'KOPERASI_CONFIG mismatch vs v6_economy_data.json');
  assert.strictEqual(kCfg.items.length, 14, `Expected 14 koperasi items, got ${kCfg.items.length}`);
  assert.strictEqual(kCfg.maxStudyXpBonus, 0.15, `Expected maxStudyXpBonus=0.15, got ${kCfg.maxStudyXpBonus}`);
  assert(/math\.clamp\s*\(\s*item\.xpBonus\s*,\s*0\s*,\s*MAX_STUDY_XP_BONUS\s*\)/.test(koperasiCode), 'KoperasiService xpBonus clamp missing');
  assert(/math\.clamp\s*\(\s*item\.coinBonus\s*,\s*0\s*,\s*MAX_STUDY_XP_BONUS\s*\)/.test(koperasiCode), 'KoperasiService coinBonus clamp missing');

  const ROBUX_KEY_RE = /robux|gamepass|devproduct|productid|passid|monetization/i;
  const itemsById = new Map();
  for (const item of kCfg.items) {
    assert(!itemsById.has(item.id), `Duplicate koperasi item id: ${item.id}`);
    assert(Number.isInteger(item.coinPrice) && item.coinPrice > 0, `Invalid coinPrice for ${item.id}`);
    for (const key of Object.keys(item)) {
      assert(!ROBUX_KEY_RE.test(key), `Forbidden monetization key "${key}" in ${item.id}`);
    }
    assert(item.xpBonus >= 0 && item.xpBonus <= kCfg.maxStudyXpBonus, `xpBonus exceeds cap for ${item.id}`);
    assert(item.coinBonus >= 0 && item.coinBonus <= kCfg.maxStudyXpBonus, `coinBonus exceeds cap for ${item.id}`);
    itemsById.set(item.id, item);
  }

  const MAX_BONUS = Math.max(0, kCfg.maxStudyXpBonus);
  function computeEquippedBonus(equippedId, ownedSet, catalog) {
    if (!equippedId || !ownedSet.has(equippedId)) return { xpBonus: 0, coinBonus: 0 };
    const item = catalog.get(equippedId);
    if (!item) return { xpBonus: 0, coinBonus: 0 };
    const xpBonus = Number.isFinite(item.xpBonus) ? Math.min(MAX_BONUS, Math.max(0, item.xpBonus)) : 0;
    const coinBonus = Number.isFinite(item.coinBonus) ? Math.min(MAX_BONUS, Math.max(0, item.coinBonus)) : 0;
    return { xpBonus, coinBonus };
  }

  const owned = new Set();
  let coins = 1000;
  function buy(itemId) {
    const item = itemsById.get(itemId);
    if (!item) return { ok: false, reason: 'unknown_item' };
    if (owned.has(itemId)) return { ok: false, reason: 'already_owned' };
    if (coins < item.coinPrice) return { ok: false, reason: 'insufficient_coins' };
    coins -= item.coinPrice;
    owned.add(itemId);
    return { ok: true, pricePaid: item.coinPrice };
  }

  // Anti-dupe buy & equip checks
  const targetId = kCfg.items[kCfg.items.length - 1].id;
  assert.strictEqual(computeEquippedBonus(targetId, owned, itemsById).xpBonus, 0, 'unowned equip must yield 0 bonus');
  assert.strictEqual(buy(targetId).ok, true);
  const coinsAfterFirst = coins;
  assert.strictEqual(buy(targetId).reason, 'already_owned', 'duplicate buy must be blocked');
  assert.strictEqual(coins, coinsAfterFirst, 'duplicate buy must not deduct coins');
  assert(computeEquippedBonus(targetId, owned, itemsById).xpBonus <= 0.15);

  // Inject inflated & malformed bonus values
  const injectedCatalog = new Map([
    ['hack_high', { id: 'hack_high', xpBonus: 0.75, coinBonus: 2.5 }],
    ['hack_neg', { id: 'hack_neg', xpBonus: -0.5, coinBonus: NaN }],
  ]);
  const injectedOwned = new Set(['hack_high', 'hack_neg']);
  assert.strictEqual(computeEquippedBonus('hack_high', injectedOwned, injectedCatalog).xpBonus, 0.15, 'injected xpBonus not clamped to 0.15');
  assert.strictEqual(computeEquippedBonus('hack_high', injectedOwned, injectedCatalog).coinBonus, 0.15, 'injected coinBonus not clamped to 0.15');
  assert.strictEqual(computeEquippedBonus('hack_neg', injectedOwned, injectedCatalog).xpBonus, 0, 'negative xpBonus not clamped to 0');
  assert.strictEqual(computeEquippedBonus('hack_neg', injectedOwned, injectedCatalog).coinBonus, 0, 'NaN coinBonus not defaulted to 0');

  return `items=${kCfg.items.length}, koinOnly=true, robuxKeys=0, dupeBlocked=true, maxStudyXpBonus=${MAX_BONUS} (0.75 injected -> 0.15)`;
});

// ---------------------------------------------------------------------------
// 3. Kitchen multi-ingredient & rain warm bonus
// ---------------------------------------------------------------------------

runSuite('3. Kitchen multi-ingredient & rain warm bonus', () => {
  const kitCfg = CFG.KITCHEN_CONFIG;
  assert.deepStrictEqual(ECON_JSON.kitchen, kitCfg, 'KITCHEN_CONFIG mismatch vs v6_economy_data.json');
  assert.strictEqual(kitCfg.rainWarmBonusMult, 1.2, `Expected rainWarmBonusMult=1.2, got ${kitCfg.rainWarmBonusMult}`);
  assert(/recipe\.isWarm\s+and\s+isRainingNow\(\)/.test(kitchenCode), 'KitchenService rain warm check missing');
  assert(/math\.floor\s*\(\s*recipe\.sellValue\s*\*\s*RAIN_WARM_BONUS_MULT\s*\+\s*0\.5\s*\)/.test(kitchenCode), 'KitchenService rain warm payout formula missing');

  const validCrops = new Set(CFG.FARM_CONFIG.crops.map((c) => c.id));
  const validFish = new Set(CFG.FISHING_CONFIG.species.map((s) => s.id));
  const recipesById = new Map();

  for (const r of kitCfg.recipes) {
    recipesById.set(r.id, r);
    for (const [cid, qty] of Object.entries(r.cropIngredients || {})) {
      assert(validCrops.has(cid), `Recipe ${r.id} references unknown crop "${cid}"`);
      assert(Number.isInteger(qty) && qty > 0, `Invalid crop qty in ${r.id}: ${cid}=${qty}`);
    }
    for (const [fid, qty] of Object.entries(r.fishIngredients || {})) {
      assert(validFish.has(fid), `Recipe ${r.id} references unknown fish "${fid}"`);
      assert(Number.isInteger(qty) && qty > 0, `Invalid fish qty in ${r.id}: ${fid}=${qty}`);
    }
  }

  function hasAll(req, bag) {
    for (const [id, need] of Object.entries(req || {})) {
      if ((bag[id] || 0) < need) return { missing: id, need, owned: bag[id] || 0 };
    }
    return null;
  }

  function deduct(req, bag) {
    for (const [id, need] of Object.entries(req || {})) {
      const left = (bag[id] || 0) - need;
      assert(left >= 0, `Negative ingredient count for ${id}: ${left}`);
      if (left > 0) bag[id] = left;
      else delete bag[id];
    }
  }

  function cook(recipeId, state) {
    const r = recipesById.get(recipeId);
    const missCrop = hasAll(r.cropIngredients, state.cropBag);
    if (missCrop) return { ok: false, reason: 'missing_crop', ...missCrop };
    const missFish = hasAll(r.fishIngredients, state.fishBag);
    if (missFish) return { ok: false, reason: 'missing_fish', ...missFish };
    if (state.coins < r.baseCoinCost) return { ok: false, reason: 'insufficient_coins' };
    state.coins -= r.baseCoinCost;
    deduct(r.cropIngredients, state.cropBag);
    deduct(r.fishIngredients, state.fishBag);
    state.dishBag[r.id] = (state.dishBag[r.id] || 0) + 1;
    return { ok: true };
  }

  function sellDish(recipeId, state, isRaining) {
    const r = recipesById.get(recipeId);
    const owned = state.dishBag[r.id] || 0;
    if (owned <= 0) return { ok: false, reason: 'empty_dish' };
    delete state.dishBag[r.id];
    const warmBonusApplied = r.isWarm && isRaining;
    const unitValue = warmBonusApplied ? Math.floor(r.sellValue * kitCfg.rainWarmBonusMult + 0.5) : r.sellValue;
    return { ok: true, warmBonusApplied, unitValue, coinsEarned: owned * unitValue };
  }

  // Multi-ingredient crop+fish test (ikan_goreng_lele)
  const st = { coins: 100, cropBag: { cabai: 1, tomat: 1 }, fishBag: {}, dishBag: {} };
  assert.strictEqual(cook('ikan_goreng_lele', st).reason, 'missing_fish', 'should fail when fish missing');
  assert.strictEqual(st.cropBag.cabai, 1, 'failed cook must not deduct crops');
  st.fishBag.lele = 1;
  assert.strictEqual(cook('ikan_goreng_lele', st).ok, true, 'exact multi-ingredient cook failed');
  assert.deepStrictEqual(st.cropBag, {}, 'crops not cleanly deducted to empty');
  assert.deepStrictEqual(st.fishBag, {}, 'fish not cleanly deducted to empty');
  assert.strictEqual(cook('ikan_goreng_lele', st).reason, 'missing_crop', 'empty re-cook must be blocked');

  // Verify rain warm bonus across ALL recipes
  let warmCount = 0;
  let nonWarmCount = 0;
  for (const r of kitCfg.recipes) {
    const clearSale = sellDish(r.id, { dishBag: { [r.id]: 1 } }, false);
    const rainSale = sellDish(r.id, { dishBag: { [r.id]: 1 } }, true);
    assert.strictEqual(clearSale.warmBonusApplied, false);
    assert.strictEqual(clearSale.unitValue, r.sellValue);
    if (r.isWarm) {
      warmCount++;
      assert.strictEqual(rainSale.warmBonusApplied, true, `warm recipe ${r.id} missing rain bonus`);
      assert.strictEqual(rainSale.unitValue, Math.floor(r.sellValue * 1.2 + 0.5));
      assert(rainSale.unitValue > r.sellValue, `warm recipe ${r.id} rain payout not boosted`);
    } else {
      nonWarmCount++;
      assert.strictEqual(rainSale.warmBonusApplied, false, `non-warm recipe ${r.id} got rain bonus`);
      assert.strictEqual(rainSale.unitValue, r.sellValue);
    }
  }
  assert(warmCount > 0 && nonWarmCount > 0, 'Expected both warm and non-warm recipes');

  return `recipes=${kitCfg.recipes.length} (warm=${warmCount}, nonWarm=${nonWarmCount}), multiIngredient=ok, negativeGuard=ok, rainWarmMult=${kitCfg.rainWarmBonusMult}x`;
});

// ---------------------------------------------------------------------------
// 4. Delivery anti-teleport & combo cap
// ---------------------------------------------------------------------------

runSuite('4. Delivery anti-teleport & combo cap', () => {
  const dCfg = CFG.DELIVERY_CONFIG;
  assert.deepStrictEqual(ECON_JSON.delivery, dCfg, 'DELIVERY_CONFIG mismatch vs v6_economy_data.json');
  assert.strictEqual(dCfg.minTravelSpeedMps, 12.0, `Expected minTravelSpeedMps=12.0, got ${dCfg.minTravelSpeedMps}`);
  assert.strictEqual(dCfg.comboBonusCap, 12, `Expected comboBonusCap=12, got ${dCfg.comboBonusCap}`);
  assert.strictEqual(dCfg.maxCombo, 5, `Expected maxCombo=5, got ${dCfg.maxCombo}`);
  assert(/distanceM\s*\/\s*MIN_TRAVEL_SPEED_MPS/.test(deliveryCode), 'DeliveryService minTravelSec formula missing');

  const COMBO_STEP = Number(/local\s+COMBO_STEP_COINS\s*=\s*(\d+)/.exec(deliveryCode)?.[1]);
  const COMBO_RESET_WINDOW = Number(/local\s+COMBO_RESET_WINDOW_SEC\s*=\s*(\d+)/.exec(deliveryCode)?.[1]);
  const MAX_DROPOFF_M = Number(/local\s+MAX_DROPOFF_DISTANCE_M\s*=\s*(\d+(?:\.\d+)?)/.exec(deliveryCode)?.[1]);
  assert(Number.isFinite(COMBO_STEP) && COMBO_STEP > 0, 'Missing COMBO_STEP_COINS in DeliveryService');
  assert(Number.isFinite(COMBO_RESET_WINDOW) && COMBO_RESET_WINDOW > 0, 'Missing COMBO_RESET_WINDOW_SEC');
  assert(Number.isFinite(MAX_DROPOFF_M) && MAX_DROPOFF_M > 0, 'Missing MAX_DROPOFF_DISTANCE_M');

  const templates = ECON_JSON.deliveryTemplates;
  assert(templates.length >= 20, `Expected >=20 delivery templates, got ${templates.length}`);
  for (const tpl of templates) {
    assert(GRAPH.nodesM[tpl.pickupNode], `${tpl.id}: missing pickupNode ${tpl.pickupNode}`);
    assert(GRAPH.nodesM[tpl.dropoffNode], `${tpl.id}: missing dropoffNode ${tpl.dropoffNode}`);
    assert.notStrictEqual(tpl.pickupNode, tpl.dropoffNode, `${tpl.id}: identical pickup & dropoff`);
    assert(bfsReachable(GRAPH.edges, tpl.pickupNode, tpl.dropoffNode), `${tpl.id}: unreachable route ${tpl.pickupNode}->${tpl.dropoffNode}`);
  }

  function computeMinTravelSec(distanceM) {
    return Math.max(0.5, distanceM / dCfg.minTravelSpeedMps);
  }
  function computeComboBonus(combo) {
    if (combo <= 1) return 0;
    return Math.min(dCfg.comboBonusCap, (combo - 1) * COMBO_STEP);
  }

  let activeJob = null;
  let combo = 0;
  let lastCompletedAt = 0;
  let cooldownUntil = 0;

  function accept(tpl, now) {
    if (activeJob) return { ok: false, reason: 'already_active' };
    if (now < cooldownUntil) return { ok: false, reason: 'cooldown' };
    const distanceM = Math.max(1.0, Math.floor(distM(GRAPH.nodesM[tpl.pickupNode], GRAPH.nodesM[tpl.dropoffNode]) * 10 + 0.5) / 10);
    activeJob = {
      tpl,
      distanceM,
      minTravelSec: computeMinTravelSec(distanceM),
      acceptedAt: now,
    };
    return { ok: true, job: activeJob };
  }

  function complete(now, playerPosM) {
    if (!activeJob) return { ok: false, reason: 'no_active_job' };
    const elapsed = now - activeJob.acceptedAt;
    if (elapsed < activeJob.minTravelSec) return { ok: false, reason: 'too_fast', minTravelSec: activeJob.minTravelSec };
    const dropPos = GRAPH.nodesM[activeJob.tpl.dropoffNode];
    if (distM(playerPosM, dropPos) > MAX_DROPOFF_M) return { ok: false, reason: 'too_far' };
    activeJob = null;
    cooldownUntil = now + dCfg.jobCooldownSec;
    combo = lastCompletedAt > 0 && now - lastCompletedAt <= COMBO_RESET_WINDOW
      ? Math.min(dCfg.maxCombo, Math.max(1, combo + 1))
      : 1;
    lastCompletedAt = now;
    return { ok: true, combo, comboBonus: computeComboBonus(combo) };
  }

  const longRoute = templates.reduce((best, t) => {
    const d = distM(GRAPH.nodesM[t.pickupNode], GRAPH.nodesM[t.dropoffNode]);
    return d > best.d ? { t, d } : best;
  }, { t: templates[0], d: -1 }).t;

  // Anti-teleport & proximity checks
  let t = 1000;
  const accepted = accept(longRoute, t);
  assert.strictEqual(accepted.ok, true);
  const dropPos = GRAPH.nodesM[longRoute.dropoffNode];
  const pickPos = GRAPH.nodesM[longRoute.pickupNode];
  assert.strictEqual(complete(t, dropPos).reason, 'too_fast', 'instant completion must be rejected');
  assert.strictEqual(complete(t + accepted.job.minTravelSec - 0.1, dropPos).reason, 'too_fast', 'sub-threshold travel must be rejected');
  assert.strictEqual(complete(t + accepted.job.minTravelSec + 1, pickPos).reason, 'too_far', 'remote completion must be rejected');

  // Valid completion + double-complete + cooldown check
  const firstDone = complete(t + accepted.job.minTravelSec + 0.01, dropPos);
  assert.strictEqual(firstDone.ok, true, `valid complete failed: ${JSON.stringify(firstDone)}`);
  assert.strictEqual(firstDone.combo, 1);
  assert.strictEqual(firstDone.comboBonus, 0);
  assert.strictEqual(complete(t + accepted.job.minTravelSec + 1, dropPos).reason, 'no_active_job', 'double-complete must be blocked');
  assert.strictEqual(accept(templates[0], t + accepted.job.minTravelSec + 5).reason, 'cooldown', 'cooldown must be enforced');

  // Sequential combo progression 1..8 -> capped at combo=5, bonus=12
  const seenCombos = [firstDone.combo];
  const seenBonuses = [firstDone.comboBonus];
  t = t + accepted.job.minTravelSec + 0.01 + dCfg.jobCooldownSec;
  for (let i = 2; i <= 8; i++) {
    const tpl = templates[i % templates.length];
    const acc = accept(tpl, t);
    assert.strictEqual(acc.ok, true, `accept failed on combo ${i}: ${JSON.stringify(acc)}`);
    const done = complete(t + acc.job.minTravelSec + 0.01, GRAPH.nodesM[tpl.dropoffNode]);
    assert.strictEqual(done.ok, true, `complete failed on combo ${i}: ${JSON.stringify(done)}`);
    seenCombos.push(done.combo);
    seenBonuses.push(done.comboBonus);
    assert(done.combo <= dCfg.maxCombo, `combo exceeded maxCombo: ${done.combo}`);
    assert(done.comboBonus <= dCfg.comboBonusCap, `comboBonus exceeded cap: ${done.comboBonus}`);
    t += acc.job.minTravelSec + 0.01 + dCfg.jobCooldownSec;
  }
  assert.deepStrictEqual(seenCombos, [1, 2, 3, 4, 5, 5, 5, 5], `Unexpected combos: ${seenCombos}`);
  assert.deepStrictEqual(seenBonuses, [0, 3, 6, 9, 12, 12, 12, 12], `Unexpected combo bonuses: ${seenBonuses}`);

  // Combo reset after window expiry
  t += COMBO_RESET_WINDOW + 1;
  const resetAcc = accept(templates[0], t);
  const resetDone = complete(t + resetAcc.job.minTravelSec + 0.01, GRAPH.nodesM[templates[0].dropoffNode]);
  assert.strictEqual(resetDone.combo, 1, 'combo must reset to 1 after window expiry');
  assert.strictEqual(resetDone.comboBonus, 0);

  return `templates=${templates.length} (all BFS-reachable), minTravelSpeed=${dCfg.minTravelSpeedMps}m/s (longest=${accepted.job.distanceM}m/${accepted.job.minTravelSec.toFixed(1)}s), combo=${seenCombos.join(',')}, bonusCap=${dCfg.comboBonusCap}`;
});

// ---------------------------------------------------------------------------
// 5. Playground timing & cooldown
// ---------------------------------------------------------------------------

runSuite('5. Playground timing & cooldown', () => {
  const pCfg = CFG.PLAYGROUND_CONFIG;
  assert.strictEqual(pCfg.cooldownSec, 10, `Expected cooldownSec=10, got ${pCfg.cooldownSec}`);
  assert(/MIN_RALLY_SCORE\s*=\s*1/.test(playgroundCode) && /MAX_RALLY_SCORE\s*=\s*5/.test(playgroundCode), 'PlaygroundService score bounds missing');

  const MIN_SCORE = 1;
  const MAX_SCORE = 5;
  const DEFAULT_TIMING = 0.5;

  function resolveVoliScore(timingQuality) {
    if (timingQuality === null || timingQuality === undefined) {
      return { ok: true, score: Math.min(MAX_SCORE, Math.max(MIN_SCORE, Math.floor(DEFAULT_TIMING * 4 + 0.5) + 1)) };
    }
    if (typeof timingQuality !== 'number' || !Number.isFinite(timingQuality) || timingQuality < 0 || timingQuality > 1) {
      return { ok: false, reason: 'invalid_timing' };
    }
    const scaled = Math.floor(timingQuality * (MAX_SCORE - MIN_SCORE) + 0.5);
    return { ok: true, score: Math.min(MAX_SCORE, Math.max(MIN_SCORE, MIN_SCORE + scaled)) };
  }

  // Exact anchor points 0..1 -> 1..5
  const anchors = [
    [0.0, 1],
    [0.25, 2],
    [0.5, 3],
    [0.75, 4],
    [1.0, 5],
  ];
  for (const [t, expected] of anchors) {
    const res = resolveVoliScore(t);
    assert.strictEqual(res.ok, true);
    assert.strictEqual(res.score, expected, `timing ${t} -> expected ${expected}, got ${res.score}`);
  }
  // Symmetry check on non-tie points: score(t) + score(1 - t) === 6
  for (const t of [0.0, 0.1, 0.2, 0.25, 0.3, 0.4, 0.5]) {
    const a = resolveVoliScore(t).score;
    const b = resolveVoliScore(1 - t).score;
    assert.strictEqual(a + b, MIN_SCORE + MAX_SCORE, `asymmetric timing at t=${t}: ${a} + ${b} != 6`);
  }
  // Invalid timing rejection
  for (const bad of [-0.01, 1.01, NaN, Infinity, -Infinity]) {
    assert.strictEqual(resolveVoliScore(bad).ok, false, `bad timing ${bad} must be rejected`);
  }

  // Cooldown 10s enforcement
  let lastPlayedAt = 0;
  function play(now, timing) {
    const rem = lastPlayedAt > 0 ? Math.max(0, Math.floor(lastPlayedAt + pCfg.cooldownSec - now)) : 0;
    if (rem > 0) return { ok: false, reason: 'cooldown', cooldownRemainingSec: rem };
    const scored = resolveVoliScore(timing);
    if (!scored.ok) return scored;
    lastPlayedAt = now;
    return { ok: true, score: scored.score };
  }

  assert.strictEqual(play(1000, 1.0).score, 5);
  assert.strictEqual(play(1000, 1.0).cooldownRemainingSec, 10);
  assert.strictEqual(play(1005, 0.5).cooldownRemainingSec, 5);
  assert.strictEqual(play(1009, 0.5).cooldownRemainingSec, 1);
  assert.strictEqual(play(1010, 0.5).ok, true);

  return `timingAnchors=[0->1,0.25->2,0.5->3,0.75->4,1->5], symmetry=ok, invalidRejected=5/5, cooldown=${pCfg.cooldownSec}s`;
});

// ---------------------------------------------------------------------------
// 6. Landmark part budget audit (all 6 v6 builders)
// ---------------------------------------------------------------------------

runSuite('6. Landmark part budget audit', () => {
  const BUDGETS = [
    { file: 'src/server/MapBuilder/VillageHallBuilder.luau', label: 'VillageHall', max: 32 },
    { file: 'src/server/MapBuilder/PlaygroundBuilder.luau', label: 'Playground', max: 30 },
    { file: 'src/server/MapBuilder/BigRiceFieldBuilder.luau', label: 'BigRiceField', max: 28 },
    { file: 'src/server/MapBuilder/SchoolGardenBuilder.luau', label: 'SchoolGarden', max: 16 },
    { file: 'src/server/MapBuilder/ExpansionRoadsV6.luau', label: 'ExpansionRoadsV6', max: 14 },
    { file: 'src/server/MapBuilder/KoperasiBoothBuilder.luau', label: 'KoperasiBooth', max: 12 },
  ];

  const DIRECT_CALL_RE = /\b(makeBoxLocal|makeBoxM|makeRoofSlope|makeCylinderLocal|MapUtils\.makePart|MapUtils\.makeRamp)\s*\(/g;

  function extractBuildBody(code) {
    const start = code.search(/\bfunction\s+[A-Za-z0-9_]+\.build\s*\(/);
    assert(start !== -1, 'build() function not found');
    return code.slice(start);
  }

  function countPartsInBuilder(code, label) {
    const body = extractBuildBody(code);
    const lines = body.split('\n');
    const stack = []; // { mult: number }
    let total = 0;

    // Parse simple local constants & table lengths used in loops
    const constInts = {};
    for (const m of code.matchAll(/\blocal\s+([A-Z_][A-Z0-9_]*)\s*=\s*(\d+)\b/g)) {
      constInts[m[1]] = Number(m[2]);
    }
    const tableLens = {};
    for (const m of body.matchAll(/\blocal\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*\{/g)) {
      const openIdx = m.index + m[0].length - 1;
      const closeIdx = findMatchingBrace(body, openIdx);
      if (closeIdx !== -1) {
        const inner = body.slice(openIdx + 1, closeIdx);
        // Count top-level entries inside the table literal
        let depth = 0;
        let entries = 0;
        let hasToken = false;
        for (let k = 0; k < inner.length; k++) {
          const ch = inner[k];
          if (ch === '{') depth++;
          else if (ch === '}') depth--;
          else if (ch === ',' && depth === 0 && hasToken) {
            entries++;
            hasToken = false;
          } else if (!/\s/.test(ch)) {
            hasToken = true;
          }
        }
        if (hasToken) entries++;
        tableLens[m[1]] = entries;
      }
    }

    function currentMult() {
      return stack.reduce((acc, s) => acc * s.mult, 1);
    }

    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line) continue;

      let m;
      if ((m = /^for\s+.*ipairs\s*\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)\s+do\b/.exec(line))) {
        const len = tableLens[m[1]];
        assert(len > 0, `${label}: cannot resolve ipairs(${m[1]}) loop length`);
        stack.push({ mult: len });
        continue;
      }
      if ((m = /^for\s+[A-Za-z_][A-Za-z0-9_]*\s*=\s*(\d+)\s*,\s*([A-Za-z0-9_]+)\s+do\b/.exec(line))) {
        const hi = /^\d+$/.test(m[2]) ? Number(m[2]) : constInts[m[2]];
        assert(Number.isFinite(hi), `${label}: cannot resolve for-loop bound ${m[2]}`);
        stack.push({ mult: hi - Number(m[1]) + 1 });
        continue;
      }
      if ((m = /^while\s+([A-Za-z_]\w*)\s*\+\s*([A-Za-z_]\w*)\s*<=\s*(-?\d+(?:\.\d+)?)\s+do\b/.exec(line))) {
        const startVar = m[1];
        const lenVar = m[2];
        const limit = Number(m[3]);
        const getNum = (name) => {
          const rm = new RegExp(`\\blocal\\s+${name}\\s*=\\s*(-?\\d+(?:\\.\\d+)?)`).exec(body);
          return rm ? Number(rm[1]) : NaN;
        };
        const startVal = getNum(startVar);
        const lenVal = getNum(lenVar);
        const stepMatch = new RegExp(`\\b${startVar}\\s*\\+=\\s*([A-Za-z_]\\w*|\\d+(?:\\.\\d+)?)`).exec(body);
        const stepVal = stepMatch ? (/^\d/.test(stepMatch[1]) ? Number(stepMatch[1]) : getNum(stepMatch[1])) : NaN;
        assert(Number.isFinite(startVal) && Number.isFinite(lenVal) && Number.isFinite(stepVal) && stepVal > 0, `${label}: cannot resolve while-loop bounds`);
        let iters = 0;
        for (let v = startVal; v + lenVal <= limit; v += stepVal) iters++;
        stack.push({ mult: iters });
        continue;
      }
      if (/^if\b.*\bthen\b$/.test(line)) {
        stack.push({ mult: 1 });
        continue;
      }
      if (/^end\b/.test(line)) {
        if (stack.length > 0) stack.pop();
        continue;
      }

      const matches = line.match(DIRECT_CALL_RE);
      if (matches) {
        total += matches.length * currentMult();
      }
      assert(!/Instance\.new\s*\(\s*["']Part["']/.test(line), `${label}: raw Instance.new("Part") bypassed audit`);
    }

    return total;
  }

  const details = [];
  for (const b of BUDGETS) {
    const code = stripLuauComments(readText(b.file));
    const count = countPartsInBuilder(code, b.label);
    assert(count > 0, `${b.label}: parsed 0 parts`);
    assert(count <= b.max, `${b.label} exceeded part budget: ${count} > ${b.max}`);
    details.push(`${b.label}=${count}/${b.max}`);
  }

  return details.join(', ');
});

// ---------------------------------------------------------------------------
// Print report & exit
// ---------------------------------------------------------------------------

console.log('=== Batch v6 Fase 10 Logic Simulation Suite ===');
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
