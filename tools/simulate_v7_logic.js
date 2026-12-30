#!/usr/bin/env node
'use strict';

/**
 * Batch v7 Fase 10 — Zero-dependency Node.js simulation & logic verification suite.
 * Parses live values from src/shared/Config.luau, src/server/Services/VillageWaypointGraph.luau,
 * data/newspaper/templates_v7.json, data/quests/secret_missions_v5.json, and all v7 services.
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
  return { nodesM };
}

function parseDramaScenarios(dramaCode) {
  const match = /\blocal\s+SCENARIOS\b[^=]*=\s*\{/.exec(dramaCode);
  if (!match) throw new Error('SCENARIOS not found in VillageDramaService.luau');
  const openIdx = match.index + match[0].length - 1;
  const closeIdx = findMatchingBrace(dramaCode, openIdx);
  if (closeIdx === -1) throw new Error('Unclosed SCENARIOS table in VillageDramaService.luau');

  const body = dramaCode.slice(openIdx + 1, closeIdx);
  const scenarios = [];
  let i = 0;
  while (i < body.length) {
    const start = body.indexOf('{', i);
    if (start === -1) break;
    const end = findMatchingBrace(body, start);
    if (end === -1) throw new Error('Unclosed scenario block in SCENARIOS');
    const block = body.slice(start + 1, end);

    const id = /\bid\s*=\s*"([^"]+)"/.exec(block)?.[1];
    const nodeId = /\bnodeId\s*=\s*"([^"]+)"/.exec(block)?.[1];
    const leadNpcId = /\bleadNpcId\s*=\s*"([^"]+)"/.exec(block)?.[1];
    const propsStartMatch = /\bprops\s*=\s*\{/.exec(block);
    let propCount = 0;
    const propOffsetsStuds = [];
    if (propsStartMatch) {
      const pOpen = propsStartMatch.index + propsStartMatch[0].length - 1;
      const pClose = findMatchingBrace(block, pOpen);
      const propsBody = block.slice(pOpen + 1, pClose);
      const makePropRe = /makeProp\s*\([\s\S]*?Color3\.fromRGB\([^)]+\)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)/g;
      let pm;
      while ((pm = makePropRe.exec(propsBody)) !== null) {
        propCount++;
        propOffsetsStuds.push({ x: Number(pm[1]), y: Number(pm[2]), z: Number(pm[3]) });
      }
    }
    assert(id && nodeId && leadNpcId, `Incomplete scenario block parsed: ${block.slice(0, 80)}`);
    scenarios.push({ id, nodeId, leadNpcId, propCount, propOffsetsStuds });
    i = end + 1;
  }
  return scenarios;
}

// ---------------------------------------------------------------------------
// Load live configs, graph, datasets, and v7 services
// ---------------------------------------------------------------------------

const configCode = stripLuauComments(readText('src/shared/Config.luau'));
const waypointCode = stripLuauComments(readText('src/server/Services/VillageWaypointGraph.luau'));
const npcMemoryCode = stripLuauComments(readText('src/server/Services/NpcMemoryService.luau'));
const newspaperCode = stripLuauComments(readText('src/server/Services/NewspaperService.luau'));
const dramaCode = stripLuauComments(readText('src/server/Services/VillageDramaService.luau'));
const mailCode = stripLuauComments(readText('src/server/Services/VillageMailService.luau'));
const secretCode = stripLuauComments(readText('src/server/Services/SecretMissionService.luau'));

const CFG = {
  STUDS_PER_METER: extractConfigValue(configCode, 'STUDS_PER_METER'),
  NPC_MEMORY_CONFIG: extractConfigValue(configCode, 'NPC_MEMORY_CONFIG'),
  NEWSPAPER_CONFIG: extractConfigValue(configCode, 'NEWSPAPER_CONFIG'),
  RANDOM_EVENT_CONFIG: extractConfigValue(configCode, 'RANDOM_EVENT_CONFIG'),
  VILLAGE_MAIL_CONFIG: extractConfigValue(configCode, 'VILLAGE_MAIL_CONFIG'),
  SECRET_V7_CONFIG: extractConfigValue(configCode, 'SECRET_V7_CONFIG'),
};

const GRAPH = parseVillageWaypointGraph(waypointCode);
const NEWSPAPER_JSON = readJson('data/newspaper/templates_v7.json');
const SECRET_JSON = readJson('data/quests/secret_missions_v5.json');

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

function clamp(val, min, max) {
  return Math.min(max, Math.max(min, val));
}

// ---------------------------------------------------------------------------
// 1. NpcMemoryService logic
// ---------------------------------------------------------------------------

runSuite('1. NpcMemoryService logic (tiers, talk/gift, birthday cycle, discount clamp, milestone)', () => {
  const mCfg = CFG.NPC_MEMORY_CONFIG;
  assert.strictEqual(mCfg.maxAffinity, 100);
  assert.strictEqual(mCfg.favoriteGiftGain, 18);
  assert.strictEqual(mCfg.normalGiftGain, 6);
  assert.strictEqual(mCfg.talkGain, 3);
  assert.strictEqual(mCfg.birthdayCycleDays, 14);
  assert.strictEqual(mCfg.maxDiscountRate, 0.15);

  // Source guards
  assert(/BADGE_SAHABAT_ID\s*=\s*"sahabat_cimpon"/.test(npcMemoryCode), 'Missing sahabat_cimpon badge ID');
  assert(/TITLE_SAHABAT_ID\s*=\s*"sahabat_dusun"/.test(npcMemoryCode), 'Missing sahabat_dusun title ID');
  assert(/SOCIAL_MILESTONE_COUNT\s*=\s*3/.test(npcMemoryCode), 'Missing SOCIAL_MILESTONE_COUNT = 3');
  assert(/math\.clamp\s*\(\s*raw\s*,\s*0\s*,\s*MAX_DISCOUNT_RATE\s*\)/.test(npcMemoryCode), 'Missing discount clamp');

  const maxDiscount = clamp(mCfg.maxDiscountRate, 0, 1);
  const discountByTier = {};
  let akrabMin = 25;
  for (const t of mCfg.tiers) {
    discountByTier[t.id] = clamp(t.discountRate, 0, maxDiscount);
    if (t.id === 'akrab') akrabMin = t.minAffinity;
  }

  function resolveTier(affinity) {
    const clamped = clamp(Math.floor(affinity), 0, mCfg.maxAffinity);
    let bestTier = 'kenal';
    let bestMin = -1;
    for (const td of mCfg.tiers) {
      if (clamped >= td.minAffinity && td.minAffinity >= bestMin) {
        bestTier = td.id;
        bestMin = td.minAffinity;
      }
    }
    return bestTier;
  }

  function getDiscountForAffinity(affinity, overrideRates) {
    const tier = resolveTier(affinity);
    const raw = (overrideRates || discountByTier)[tier];
    if (typeof raw !== 'number' || !Number.isFinite(raw)) return 0;
    return clamp(raw, 0, maxDiscount);
  }

  function getDayInfo(dayNumber) {
    const safeDay = Math.max(1, Math.floor(dayNumber));
    const dayInCycle = ((safeDay - 1) % mCfg.birthdayCycleDays) + 1;
    const cycleIndex = Math.floor((safeDay - 1) / mCfg.birthdayCycleDays) + 1;
    return { dayNumber: safeDay, dayInCycle, cycleIndex };
  }

  // Tier boundary assertions
  const tierCases = [
    [-10, 'kenal'], [0, 'kenal'], [24, 'kenal'],
    [25, 'akrab'], [54, 'akrab'],
    [55, 'sahabat'], [84, 'sahabat'],
    [85, 'keluarga'], [100, 'keluarga'], [150, 'keluarga'],
  ];
  for (const [aff, expected] of tierCases) {
    assert.strictEqual(resolveTier(aff), expected, `affinity ${aff} -> expected ${expected}`);
  }

  // Discount strict [0, 0.15] clamp including malformed injected rates
  assert.strictEqual(getDiscountForAffinity(0), 0);
  assert.strictEqual(getDiscountForAffinity(25), 0.05);
  assert.strictEqual(getDiscountForAffinity(55), 0.10);
  assert.strictEqual(getDiscountForAffinity(85), 0.15);
  assert.strictEqual(getDiscountForAffinity(100), 0.15);
  assert.strictEqual(getDiscountForAffinity(100, { keluarga: 0.55 }), 0.15, 'inflated discount not clamped to 0.15');
  assert.strictEqual(getDiscountForAffinity(0, { kenal: -0.2 }), 0, 'negative discount not clamped to 0');
  assert.strictEqual(getDiscountForAffinity(25, { akrab: NaN }), 0, 'NaN discount not defaulted to 0');

  // Birthday cycle formula check across days 1..29
  assert.strictEqual(getDayInfo(1).dayInCycle, 1);
  assert.strictEqual(getDayInfo(1).cycleIndex, 1);
  assert.strictEqual(getDayInfo(14).dayInCycle, 14);
  assert.strictEqual(getDayInfo(14).cycleIndex, 1);
  assert.strictEqual(getDayInfo(15).dayInCycle, 1);
  assert.strictEqual(getDayInfo(15).cycleIndex, 2);
  assert.strictEqual(getDayInfo(28).dayInCycle, 14);
  assert.strictEqual(getDayInfo(28).cycleIndex, 2);
  assert.strictEqual(getDayInfo(29).dayInCycle, 1);
  assert.strictEqual(getDayInfo(29).cycleIndex, 3);

  // Stateful simulation
  const npcDefs = {
    ibu_kantin: { favoriteGiftId: 'soto_ayam', birthdayDay: 3 },
    penjaga_koperasi: { favoriteGiftId: 'kangkung', birthdayDay: 10 },
    pak_budi: { favoriteGiftId: 'cabai', birthdayDay: 14 },
  };
  const memories = {};
  const birthdayClaims = {};
  let badgeSahabat = false;
  let titleSahabat = false;

  function ensureEntry(npcId) {
    if (!memories[npcId]) {
      memories[npcId] = { affinity: 0, tier: 'kenal', talkCount: 0, lastTalkDay: 0, lastGiftDay: 0, giftsGiven: 0, birthdayClaimedCycle: 0 };
    }
    return memories[npcId];
  }
  function checkMilestone() {
    const count = Object.values(memories).filter((e) => e.affinity >= akrabMin).length;
    if (count >= 3) {
      badgeSahabat = true;
      titleSahabat = true;
    }
    return count;
  }
  function talk(npcId, dayNumber) {
    const e = ensureEntry(npcId);
    e.talkCount++;
    let gained = false;
    if (e.lastTalkDay < dayNumber) {
      e.lastTalkDay = dayNumber;
      const next = clamp(e.affinity + mCfg.talkGain, 0, mCfg.maxAffinity);
      gained = next > e.affinity;
      e.affinity = next;
      e.tier = resolveTier(next);
    }
    if (gained) checkMilestone();
    return { gained, entry: e };
  }
  function giveGift(npcId, itemId, dayNumber) {
    const e = ensureEntry(npcId);
    if (e.lastGiftDay >= dayNumber) return { ok: false, reason: 'gift_cooldown' };
    const isFav = npcDefs[npcId].favoriteGiftId === itemId;
    const gain = isFav ? mCfg.favoriteGiftGain : mCfg.normalGiftGain;
    e.affinity = clamp(e.affinity + gain, 0, mCfg.maxAffinity);
    e.tier = resolveTier(e.affinity);
    e.lastGiftDay = dayNumber;
    e.giftsGiven++;
    checkMilestone();
    return { ok: true, isFav, gain, affinity: e.affinity };
  }
  function claimBirthday(npcId, dayNumber) {
    const { dayInCycle, cycleIndex } = getDayInfo(dayNumber);
    const bDay = ((npcDefs[npcId].birthdayDay - 1) % mCfg.birthdayCycleDays) + 1;
    if (bDay !== dayInCycle) return { ok: false, reason: 'not_birthday' };
    if (birthdayClaims[npcId] === cycleIndex) return { ok: false, reason: 'already_claimed' };
    birthdayClaims[npcId] = cycleIndex;
    ensureEntry(npcId).birthdayClaimedCycle = cycleIndex;
    return { ok: true, cycleIndex, coins: mCfg.birthdayGiftCoins, xp: mCfg.birthdayGiftXp };
  }

  // Talk once/day gain
  const t1 = talk('ibu_kantin', 1);
  assert.strictEqual(t1.gained, true);
  assert.strictEqual(t1.entry.affinity, 3);
  const t2 = talk('ibu_kantin', 1);
  assert.strictEqual(t2.gained, false, 'second talk same day must not grant affinity');
  assert.strictEqual(t2.entry.talkCount, 2);
  assert.strictEqual(t2.entry.affinity, 3);
  const t3 = talk('ibu_kantin', 2);
  assert.strictEqual(t3.gained, true);
  assert.strictEqual(t3.entry.affinity, 6);

  // Favorite (+18) vs normal (+6) gift + cooldown
  const gNorm = giveGift('ibu_kantin', 'bayam', 1);
  assert.strictEqual(gNorm.gain, 6);
  assert.strictEqual(gNorm.affinity, 12);
  assert.strictEqual(giveGift('ibu_kantin', 'soto_ayam', 1).reason, 'gift_cooldown');
  const gFav = giveGift('ibu_kantin', 'soto_ayam', 2);
  assert.strictEqual(gFav.isFav, true);
  assert.strictEqual(gFav.gain, 18);
  assert.strictEqual(gFav.affinity, 30);
  assert.strictEqual(memories.ibu_kantin.tier, 'akrab');
  assert.strictEqual(badgeSahabat, false, 'milestone must not trigger at 1 akrab+');

  // Reach 2 akrab+ (still no milestone)
  giveGift('penjaga_koperasi', 'kangkung', 1); // 18
  giveGift('penjaga_koperasi', 'kangkung', 2); // 36
  assert.strictEqual(badgeSahabat, false, 'milestone must not trigger at 2 akrab+');

  // Reach 3 akrab+ -> unlocks sahabat_cimpon + sahabat_dusun
  giveGift('pak_budi', 'cabai', 1); // 18
  giveGift('pak_budi', 'cabai', 2); // 36
  assert.strictEqual(badgeSahabat, true, 'sahabat_cimpon must unlock at 3 akrab+');
  assert.strictEqual(titleSahabat, true, 'sahabat_dusun must unlock at 3 akrab+');

  // Clamp affinity at max 100
  for (let d = 3; d <= 10; d++) giveGift('ibu_kantin', 'soto_ayam', d);
  assert.strictEqual(memories.ibu_kantin.affinity, 100);
  assert.strictEqual(memories.ibu_kantin.tier, 'keluarga');

  // Birthday single-claim per 14-day cycle
  assert.strictEqual(claimBirthday('ibu_kantin', 2).reason, 'not_birthday');
  const b1 = claimBirthday('ibu_kantin', 3);
  assert.strictEqual(b1.ok, true);
  assert.strictEqual(b1.cycleIndex, 1);
  assert.strictEqual(claimBirthday('ibu_kantin', 3).reason, 'already_claimed');
  assert.strictEqual(claimBirthday('ibu_kantin', 16).reason, 'not_birthday');
  const b2 = claimBirthday('ibu_kantin', 17); // day 17 -> dayInCycle=3, cycleIndex=2
  assert.strictEqual(b2.ok, true);
  assert.strictEqual(b2.cycleIndex, 2);
  assert.strictEqual(claimBirthday('ibu_kantin', 17).reason, 'already_claimed');

  return `tiers=4, talkGain=+${mCfg.talkGain}/day, gift=+${mCfg.favoriteGiftGain}fav/+${mCfg.normalGiftGain}norm, bdayCycle=${mCfg.birthdayCycleDays}d, discountClamp=[0,${maxDiscount}], milestone=sahabat_cimpon@3akrab+`;
});

// ---------------------------------------------------------------------------
// 2. NewspaperService logic
// ---------------------------------------------------------------------------

runSuite('2. NewspaperService logic (deterministic 4-article editions days 1..30, clue guarantee, anti-double-claim)', () => {
  const nCfg = CFG.NEWSPAPER_CONFIG;
  assert.strictEqual(nCfg.articlesPerEdition, 4);
  assert(/BADGE_PEMBACA_ID\s*=\s*"pembaca_koran"/.test(newspaperCode), 'Missing pembaca_koran badge ID');
  assert(/TITLE_PEWARTA_ID\s*=\s*"pewarta_cimpon"/.test(newspaperCode), 'Missing pewarta_cimpon title ID');
  assert(/BADGE_READ_DAYS_TARGET\s*=\s*3/.test(newspaperCode), 'Missing pembaca_koran threshold = 3');
  assert(/TITLE_READ_DAYS_TARGET\s*=\s*7/.test(newspaperCode), 'Missing pewarta_cimpon threshold = 7');

  assert(Array.isArray(NEWSPAPER_JSON.articles) && NEWSPAPER_JSON.articles.length >= nCfg.articlesPerEdition);
  assert(Array.isArray(NEWSPAPER_JSON.marketNotes) && NEWSPAPER_JSON.marketNotes.length > 0);
  assert(NEWSPAPER_JSON.weatherSummaries && typeof NEWSPAPER_JSON.weatherSummaries === 'object');

  const articles = NEWSPAPER_JSON.articles;
  const seenTemplateIds = new Set();
  for (const a of articles) {
    assert(typeof a.id === 'string' && a.id.length > 0);
    assert(!seenTemplateIds.has(a.id), `Duplicate article template ID: ${a.id}`);
    seenTemplateIds.add(a.id);
    assert(typeof a.headline === 'string' && a.headline.length > 0);
    assert(typeof a.body === 'string' && a.body.length > 0);
  }

  // Exact LCG port from NewspaperService.luau
  function pickDeterministicIndex(count, seed) {
    if (count <= 1) return 1;
    const mixed = (Math.abs(seed) * 1103515245 + 12345) % 2147483648;
    return (mixed % count) + 1;
  }

  function buildEdition(dayNumber) {
    const safeDay = Math.max(1, Math.floor(dayNumber));
    const priorityClues = [];
    const otherClues = [];
    const generalArticles = [];
    for (const a of articles) {
      const isClue = typeof a.secretClueId === 'string' && a.secretClueId.length > 0;
      if (isClue && a.category === 'rahasia_petunjuk') priorityClues.push(a);
      else if (isClue) otherClues.push(a);
      else generalArticles.push(a);
    }
    const cluePool = priorityClues.length > 0 ? priorityClues : otherClues;
    const picked = [];
    const usedIds = new Set();
    let chosenClue = null;
    if (cluePool.length > 0) {
      chosenClue = cluePool[pickDeterministicIndex(cluePool.length, safeDay * 31 + 7) - 1];
      usedIds.add(chosenClue.id);
    }
    const remainingPool = [...generalArticles, ...priorityClues, ...otherClues].filter((a) => !usedIds.has(a.id));
    const generalTarget = chosenClue ? nCfg.articlesPerEdition - 1 : nCfg.articlesPerEdition;
    const offset = pickDeterministicIndex(remainingPool.length, safeDay * 17 + 3);
    for (let step = 0; step < remainingPool.length && picked.length < generalTarget; step++) {
      const idx = (offset - 1 + step) % remainingPool.length;
      const cand = remainingPool[idx];
      if (!usedIds.has(cand.id)) {
        usedIds.add(cand.id);
        picked.push(cand);
      }
    }
    if (chosenClue) picked.push(chosenClue);
    return {
      dayNumber: safeDay,
      articles: picked,
      marketNote: NEWSPAPER_JSON.marketNotes[(safeDay - 1) % NEWSPAPER_JSON.marketNotes.length],
    };
  }

  const distinctClues = new Set();
  const distinctHeadlines = new Set();
  for (let day = 1; day <= 30; day++) {
    const edA = buildEdition(day);
    const edB = buildEdition(day);
    assert.deepStrictEqual(
      edA.articles.map((a) => a.id),
      edB.articles.map((a) => a.id),
      `Day ${day} edition is non-deterministic`
    );
    assert.strictEqual(edA.articles.length, nCfg.articlesPerEdition, `Day ${day} expected 4 articles`);
    const edIds = new Set(edA.articles.map((a) => a.id));
    assert.strictEqual(edIds.size, edA.articles.length, `Day ${day} contains duplicate article`);
    const clueArticles = edA.articles.filter((a) => typeof a.secretClueId === 'string' && a.secretClueId.length > 0);
    assert(clueArticles.length >= 1, `Day ${day} missing secretClueId article`);
    clueArticles.forEach((a) => distinctClues.add(a.secretClueId));
    edA.articles.forEach((a) => distinctHeadlines.add(a.id));
  }
  assert(distinctClues.size > 1, 'Expected rotation across multiple secret clues in days 1..30');

  // Anti-double-claim read & clue rewards + milestones
  const readDays = new Set();
  const clueDays = new Set();
  let coins = 0;
  let xp = 0;
  let badgePembaca = false;
  let titlePewarta = false;

  function readEdition(dayNumber) {
    const key = String(dayNumber);
    if (readDays.has(key)) return { ok: true, alreadyRead: true, rewardCoins: 0, rewardXp: 0 };
    readDays.add(key);
    coins += nCfg.readRewardCoins;
    xp += nCfg.readRewardXp;
    if (readDays.size >= 3) badgePembaca = true;
    if (readDays.size >= 7) titlePewarta = true;
    return { ok: true, alreadyRead: false, rewardCoins: nCfg.readRewardCoins, rewardXp: nCfg.readRewardXp, readDaysCount: readDays.size };
  }
  function claimClue(dayNumber, articleId) {
    const ed = buildEdition(dayNumber);
    const article = ed.articles.find((a) => a.id === articleId);
    if (!article) return { ok: false, reason: 'article_not_today' };
    if (!article.secretClueId) return { ok: false, reason: 'no_clue' };
    const key = String(dayNumber);
    if (clueDays.has(key)) return { ok: false, reason: 'already_claimed' };
    clueDays.add(key);
    coins += nCfg.clueRewardCoins;
    xp += nCfg.clueRewardXp;
    return { ok: true, clueId: article.secretClueId, rewardCoins: nCfg.clueRewardCoins, rewardXp: nCfg.clueRewardXp };
  }

  const day1 = buildEdition(1);
  const nonClue1 = day1.articles.find((a) => !a.secretClueId);
  const clue1 = day1.articles.find((a) => a.secretClueId);

  assert.strictEqual(readEdition(1).alreadyRead, false);
  assert.strictEqual(readEdition(1).alreadyRead, true, 'double read must not pay twice');
  assert.strictEqual(coins, nCfg.readRewardCoins);

  assert.strictEqual(claimClue(1, 'unknown_article').reason, 'article_not_today');
  assert.strictEqual(claimClue(1, nonClue1.id).reason, 'no_clue');
  assert.strictEqual(claimClue(1, clue1.id).ok, true);
  assert.strictEqual(claimClue(1, clue1.id).reason, 'already_claimed', 'double clue claim must be rejected');
  assert.strictEqual(coins, nCfg.readRewardCoins + nCfg.clueRewardCoins);

  readEdition(2);
  assert.strictEqual(badgePembaca, false, 'pembaca_koran must not unlock at 2 days');
  readEdition(3);
  assert.strictEqual(badgePembaca, true, 'pembaca_koran must unlock at 3 days');
  assert.strictEqual(titlePewarta, false, 'pewarta_cimpon must not unlock at 3 days');
  readEdition(4);
  readEdition(5);
  readEdition(6);
  assert.strictEqual(titlePewarta, false, 'pewarta_cimpon must not unlock at 6 days');
  readEdition(7);
  assert.strictEqual(titlePewarta, true, 'pewarta_cimpon must unlock at 7 days');

  return `templates=${articles.length}, days1..30=4articles+>=1clue (distinctClues=${distinctClues.size}, distinctArticles=${distinctHeadlines.size}), doubleClaim=blocked, milestones=pembaca_koran@3d/pewarta_cimpon@7d`;
});

// ---------------------------------------------------------------------------
// 3. VillageDramaService logic
// ---------------------------------------------------------------------------

runSuite('3. VillageDramaService logic (6 scenarios outside WIP bounds, prop cap <=6, coop 0->10, single-claim, milestones)', () => {
  const rCfg = CFG.RANDOM_EVENT_CONFIG;
  assert.strictEqual(rCfg.maxProps, 6);
  assert.strictEqual(rCfg.goalActions, 10);
  assert(/BADGE_ID\s*=\s*"pahlawan_dusun"/.test(dramaCode), 'Missing pahlawan_dusun badge ID');
  assert(/TITLE_ID\s*=\s*"penjaga_dusun_pro"/.test(dramaCode), 'Missing penjaga_dusun_pro title ID');
  assert(/BADGE_EVENTS_TARGET\s*=\s*2/.test(dramaCode), 'Missing BADGE_EVENTS_TARGET = 2');
  assert(/BADGE_HELPED_TARGET\s*=\s*5/.test(dramaCode), 'Missing BADGE_HELPED_TARGET = 5');
  assert(/TITLE_EVENTS_TARGET\s*=\s*3/.test(dramaCode), 'Missing TITLE_EVENTS_TARGET = 3');
  assert(/MAX_PROPS\s*=\s*math\.min\s*\(\s*6\s*,/.test(dramaCode), 'Missing MAX_PROPS <= 6 cap');

  const WIP = { minX: 64.0, maxX: 82.8, minZ: 67.4, maxZ: 95.5 };
  function isInsideWip(x, z) {
    return x >= WIP.minX && x <= WIP.maxX && z >= WIP.minZ && z <= WIP.maxZ;
  }

  const scenarios = parseDramaScenarios(dramaCode);
  assert.strictEqual(scenarios.length, 6, `Expected 6 scenarios, got ${scenarios.length}`);
  assert.deepStrictEqual(
    scenarios.map((s) => s.id).sort(),
    [...rCfg.scenarios].sort(),
    'Scenario IDs mismatch vs Config.RANDOM_EVENT_CONFIG.scenarios'
  );

  const spm = CFG.STUDS_PER_METER;
  for (const s of scenarios) {
    const pos = GRAPH.nodesM[s.nodeId];
    assert(pos, `Scenario ${s.id}: nodeId "${s.nodeId}" not found in VillageWaypointGraph`);
    assert(!isInsideWip(pos.x, pos.z), `Scenario ${s.id} node ${s.nodeId} (${pos.x}, ${pos.z}) is INSIDE Toko Mbak Sati WIP bounds!`);
    assert(s.propCount >= 1 && s.propCount <= 6, `Scenario ${s.id} propCount=${s.propCount} exceeds cap <= 6`);
    for (const off of s.propOffsetsStuds) {
      const px = pos.x + off.x / spm;
      const pz = pos.z + off.z / spm;
      assert(!isInsideWip(px, pz), `Scenario ${s.id} prop offset (${px.toFixed(2)}, ${pz.toFixed(2)}) enters WIP bounds!`);
    }
  }

  // Cooperative drama simulation (progress 0 -> 10, single-claim completion bonus, milestones)
  const playerStats = {};
  const bonusAwards = {};
  let badgePahlawan = new Set();
  let titlePenjaga = new Set();
  let eventActive = false;
  let progress = 0;
  let contributions = {};
  let rewardClaimed = new Set();
  let lastActionAt = {};

  function getStats(uid) {
    if (!playerStats[uid]) playerStats[uid] = { helpedCount: 0, eventsCompleted: 0 };
    return playerStats[uid];
  }
  function awardParticipant(uid) {
    if (rewardClaimed.has(uid)) return false;
    rewardClaimed.add(uid);
    const st = getStats(uid);
    st.eventsCompleted++;
    bonusAwards[uid] = (bonusAwards[uid] || 0) + rCfg.rewardCoins;
    if (st.eventsCompleted >= 2 || st.helpedCount >= 5) badgePahlawan.add(uid);
    if (st.eventsCompleted >= 3) titlePenjaga.add(uid);
    return true;
  }
  function startScenario() {
    eventActive = true;
    progress = 0;
    contributions = {};
    rewardClaimed = new Set();
  }
  function joinDrama(uid, nowSec) {
    if (!eventActive) return { ok: false, reason: 'inactive' };
    if (lastActionAt[uid] !== undefined && nowSec - lastActionAt[uid] < 1.0) {
      return { ok: false, reason: 'cooldown' };
    }
    lastActionAt[uid] = nowSec;
    getStats(uid).helpedCount++;
    progress = Math.min(rCfg.goalActions, progress + 1);
    contributions[uid] = (contributions[uid] || 0) + 1;
    let completed = false;
    if (progress >= rCfg.goalActions) {
      completed = true;
      eventActive = false;
      for (const [pUid, c] of Object.entries(contributions)) {
        if (c >= 1) awardParticipant(Number(pUid));
      }
    }
    return { ok: true, progress, completed };
  }

  // Event 1: P1 helps 6x, P2 helps 4x (total 10), P3 does not participate
  startScenario();
  assert.strictEqual(joinDrama(1, 10.0).progress, 1);
  assert.strictEqual(joinDrama(1, 10.5).reason, 'cooldown');
  for (let i = 1; i <= 5; i++) joinDrama(1, 10.0 + i * 2); // P1 = 6
  for (let i = 0; i < 3; i++) joinDrama(2, 10.0 + i * 2); // P2 = 3 (total 9)
  const fin1 = joinDrama(2, 20.0); // P2 = 4 (total 10 -> complete)
  assert.strictEqual(fin1.completed, true);
  assert.strictEqual(fin1.progress, 10);
  assert.strictEqual(joinDrama(1, 30.0).reason, 'inactive');
  assert.strictEqual(bonusAwards[1], rCfg.rewardCoins);
  assert.strictEqual(bonusAwards[2], rCfg.rewardCoins);
  assert.strictEqual(bonusAwards[3], undefined, 'non-participant must not receive bonus');
  assert.strictEqual(awardParticipant(1), false, 'duplicate completion award must be blocked');
  assert.strictEqual(bonusAwards[1], rCfg.rewardCoins);
  assert(badgePahlawan.has(1), 'P1 helped>=5 must unlock pahlawan_dusun');
  assert(!badgePahlawan.has(2), 'P2 (1 event, 4 helps) must not yet unlock pahlawan_dusun');
  assert(!titlePenjaga.has(1), 'P1 (1 event) must not yet unlock penjaga_dusun_pro');

  // Event 2: P1 helps 5x, P2 helps 5x
  startScenario();
  for (let i = 0; i < 5; i++) {
    joinDrama(1, 100 + i * 2);
    joinDrama(2, 100 + i * 2);
  }
  assert(badgePahlawan.has(2), 'P2 eventsCompleted>=2 must unlock pahlawan_dusun');
  assert(!titlePenjaga.has(1), 'P1 (2 events) must not yet unlock penjaga_dusun_pro');

  // Event 3: P1 completes 3rd event -> penjaga_dusun_pro
  startScenario();
  for (let i = 0; i < 10; i++) joinDrama(1, 200 + i * 2);
  assert(titlePenjaga.has(1), 'P1 eventsCompleted>=3 must unlock penjaga_dusun_pro');

  return `scenarios=${scenarios.length} (all valid nodes, 0 in WIP, maxProps=6), coop=0->10, singleClaim=ok, milestones=pahlawan_dusun/penjaga_dusun_pro`;
});

// ---------------------------------------------------------------------------
// 4. VillageMailService logic
// ---------------------------------------------------------------------------

runSuite('4. VillageMailService logic (strict preset whitelist, 15s cooldown, self-send, inbox<=20, anti-double-claim, milestone)', () => {
  const mailCfg = CFG.VILLAGE_MAIL_CONFIG;
  assert.strictEqual(mailCfg.maxInbox, 20);
  assert.strictEqual(mailCfg.sendCooldownSec, 15);
  assert(Array.isArray(mailCfg.presets) && mailCfg.presets.length >= 6);
  assert(/BADGE_PENGIRIM_SURAT\s*=\s*"pengirim_surat"/.test(mailCode), 'Missing pengirim_surat badge ID');
  assert(/BADGE_SEND_TARGET\s*=\s*3/.test(mailCode), 'Missing BADGE_SEND_TARGET = 3');

  const presetMap = new Map(mailCfg.presets.map((p) => [p.id, p]));
  const inboxes = {};
  const lastSendAt = {};
  const sentCounts = {};
  const badges = new Set();
  let seq = 0;

  function ensureInbox(uid) {
    if (!inboxes[uid]) inboxes[uid] = [];
    return inboxes[uid];
  }
  function sendMail(senderUid, targetType, targetId, presetId, nowSec) {
    if (typeof presetId !== 'string' || !presetMap.has(presetId.trim())) {
      return { ok: false, reason: 'invalid_preset' };
    }
    const preset = presetMap.get(presetId.trim());
    if (targetType !== 'npc' && targetType !== 'player') return { ok: false, reason: 'invalid_target_type' };
    if (lastSendAt[senderUid] !== undefined && nowSec - lastSendAt[senderUid] < mailCfg.sendCooldownSec) {
      return { ok: false, reason: 'cooldown' };
    }
    let recipientUid = senderUid;
    if (targetType === 'player') {
      const parsed = Number(targetId);
      if (!Number.isInteger(parsed) || parsed <= 0) return { ok: false, reason: 'invalid_player_target' };
      if (parsed === senderUid) return { ok: false, reason: 'self_send' };
      recipientUid = parsed;
    }
    const inbox = ensureInbox(recipientUid);
    while (inbox.length >= mailCfg.maxInbox) inbox.shift();
    const mailId = `mail_${++seq}`;
    inbox.push({
      id: mailId,
      presetId: preset.id,
      body: preset.body,
      rewardCoins: mailCfg.rewardCoins,
      rewardXp: mailCfg.rewardXp,
      claimed: false,
    });
    lastSendAt[senderUid] = nowSec;
    sentCounts[senderUid] = (sentCounts[senderUid] || 0) + 1;
    if (sentCounts[senderUid] >= 3) badges.add(senderUid);
    return { ok: true, mailId, sentCount: sentCounts[senderUid] };
  }
  function claimMailReward(uid, mailId) {
    const inbox = ensureInbox(uid);
    const msg = inbox.find((m) => m.id === mailId);
    if (!msg) return { ok: false, reason: 'not_found' };
    if (msg.claimed) return { ok: false, reason: 'already_claimed' };
    msg.claimed = true;
    return {
      ok: true,
      rewardCoins: clamp(Math.floor(msg.rewardCoins), 0, mailCfg.rewardCoins),
      rewardXp: clamp(Math.floor(msg.rewardXp), 0, mailCfg.rewardXp),
    };
  }

  // Strict preset whitelist rejects free-text & unknown IDs
  for (const badPreset of ['', '   ', 'Halo semua bebas teks!', 'unknown_preset', '<script>alert(1)</script>']) {
    assert.strictEqual(sendMail(101, 'npc', 'ibu_kantin', badPreset, 0).reason, 'invalid_preset', `Must reject preset "${badPreset}"`);
  }

  // Self-send rejected (before updating cooldown)
  assert.strictEqual(sendMail(101, 'player', '101', 'sapa_pagi', 100).reason, 'self_send');

  // All configured presets valid + 15s cooldown enforced
  const first = sendMail(101, 'player', '202', mailCfg.presets[0].id, 100);
  assert.strictEqual(first.ok, true);
  assert.strictEqual(sendMail(101, 'player', '202', 'terima_kasih', 100).reason, 'cooldown');
  assert.strictEqual(sendMail(101, 'player', '202', 'terima_kasih', 114).reason, 'cooldown');
  assert(!badges.has(101), 'pengirim_surat must not unlock at 1 sent');

  const second = sendMail(101, 'player', '202', mailCfg.presets[1].id, 115);
  assert.strictEqual(second.ok, true);
  assert(!badges.has(101), 'pengirim_surat must not unlock at 2 sent');

  const third = sendMail(101, 'player', '202', mailCfg.presets[2].id, 130);
  assert.strictEqual(third.ok, true);
  assert(badges.has(101), 'pengirim_surat must unlock at 3 sent');

  // Anti-double-claim & reward clamp
  assert.strictEqual(claimMailReward(202, 'nonexistent').reason, 'not_found');
  inboxes[202][0].rewardCoins = 9999; // inject inflated reward
  const claim1 = claimMailReward(202, first.mailId);
  assert.strictEqual(claim1.ok, true);
  assert.strictEqual(claim1.rewardCoins, mailCfg.rewardCoins, 'injected rewardCoins not clamped');
  assert.strictEqual(claim1.rewardXp, mailCfg.rewardXp);
  assert.strictEqual(claimMailReward(202, first.mailId).reason, 'already_claimed', 'double claim must be rejected');

  // Inbox cap <= 20 (FIFO eviction)
  for (let i = 0; i < 25; i++) {
    const preset = mailCfg.presets[i % mailCfg.presets.length];
    const r = sendMail(101, 'player', '303', preset.id, 1000 + i * 20);
    assert.strictEqual(r.ok, true);
    assert(ensureInbox(303).length <= mailCfg.maxInbox, 'inbox exceeded maxInbox cap');
  }
  assert.strictEqual(ensureInbox(303).length, 20, 'inbox should hold exactly 20 most recent messages');
  assert.strictEqual(ensureInbox(303)[ensureInbox(303).length - 1].id, `mail_${seq}`, 'newest mail missing');

  return `presets=${mailCfg.presets.length} (freeText=blocked), cooldown=${mailCfg.sendCooldownSec}s, selfSend=blocked, inboxCap=${mailCfg.maxInbox}, doubleClaim=blocked, milestone=pengirim_surat@3`;
});

// ---------------------------------------------------------------------------
// 5. SecretMissionService v7 logic
// ---------------------------------------------------------------------------

runSuite('5. SecretMissionService v7 logic (26 missions, zero-spoiler filter, v7 triggers, master_rahasia_26)', () => {
  const sCfg = CFG.SECRET_V7_CONFIG;
  assert.strictEqual(sCfg.totalMissions, 26);
  assert.strictEqual(sCfg.badgeId, 'master_rahasia_26');
  assert.strictEqual(SECRET_JSON.totalMissions, 26);
  assert(Array.isArray(SECRET_JSON.missions) && SECRET_JSON.missions.length === 26, `Expected 26 missions, got ${SECRET_JSON.missions?.length}`);
  assert(/V7_TITLE_ID\s*=\s*"detektif_legenda_cimpon"/.test(secretCode), 'Missing detektif_legenda_cimpon title ID');

  const VALID_TRIGGERS = new Set(['dialog_choice', 'clue_inspect', 'weather_talk', 'time_talk', 'newspaper_clue', 'affinity_talk', 'cook_gift']);
  const missions = SECRET_JSON.missions;
  const missionIds = new Set();
  for (const m of missions) {
    assert(typeof m.id === 'string' && m.id.length > 0);
    assert(!missionIds.has(m.id), `Duplicate mission ID: ${m.id}`);
    missionIds.add(m.id);
    assert(VALID_TRIGGERS.has(m.triggerType), `Invalid triggerType in ${m.id}: ${m.triggerType}`);
    assert(typeof m.title === 'string' && m.title.length > 0);
    assert(typeof m.description === 'string' && m.description.length > 0);
    assert(typeof m.hint === 'string' && m.hint.length > 0);
  }

  // Cross-check newspaper_clue IDs exist in data/newspaper/templates_v7.json
  const newspaperClueIds = new Set(
    NEWSPAPER_JSON.articles.map((a) => a.secretClueId).filter((c) => typeof c === 'string' && c.length > 0)
  );
  const newsMissions = missions.filter((m) => m.triggerType === 'newspaper_clue');
  assert(newsMissions.length >= 1, 'Expected newspaper_clue missions');
  for (const nm of newsMissions) {
    assert(newspaperClueIds.has(nm.clueId), `Mission ${nm.id} clueId "${nm.clueId}" missing in templates_v7.json`);
  }

  const stored = {};
  let badge26 = false;
  let title26 = false;

  function getClientMissions() {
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

  function claimMission(def) {
    if (stored[def.id] && stored[def.id].status === 'claimed') return false;
    stored[def.id] = { status: 'claimed', progress: 1 };
    const claimedCount = Object.values(stored).filter((s) => s.status === 'claimed').length;
    if (claimedCount >= sCfg.totalMissions) {
      badge26 = true;
      title26 = true;
    }
    return true;
  }

  function recordClue(clueId) {
    let progressed = false;
    for (const def of missions) {
      if ((def.triggerType === 'clue_inspect' || def.triggerType === 'newspaper_clue') && (def.clueId || def.id) === clueId) {
        if (claimMission(def)) progressed = true;
      }
    }
    return progressed;
  }
  function recordAffinityTalk(npcId, affinity) {
    let progressed = false;
    for (const def of missions) {
      if (def.triggerType === 'affinity_talk' && def.npcId === npcId && affinity >= (def.requiredAffinity || 0)) {
        if (claimMission(def)) progressed = true;
      }
    }
    return progressed;
  }
  function recordCookGift(npcId) {
    let progressed = false;
    for (const def of missions) {
      if (def.triggerType === 'cook_gift' && def.npcId === npcId) {
        if (claimMission(def)) progressed = true;
      }
    }
    return progressed;
  }

  // Zero-spoiler verification on fresh profile + explicit 'undiscovered' entry
  const freshPayload = getClientMissions();
  assert.strictEqual(freshPayload.totalCount, 26);
  assert.strictEqual(freshPayload.undiscoveredCount, 26);
  assert.strictEqual(freshPayload.missions.length, 0);
  stored[missions[0].id] = { status: 'undiscovered', progress: 0 };
  const hiddenSerialized = JSON.stringify(getClientMissions());
  for (const m of missions) {
    assert(!hiddenSerialized.includes(m.title), `Spoiler leak: title of ${m.id} exposed`);
    assert(!hiddenSerialized.includes(m.description), `Spoiler leak: description of ${m.id} exposed`);
    assert(!hiddenSerialized.includes(m.hint), `Spoiler leak: hint of ${m.id} exposed`);
  }
  delete stored[missions[0].id];

  // Simulate v7 triggers
  const firstNews = newsMissions[0];
  assert.strictEqual(recordClue('clue_does_not_exist'), false);
  assert.strictEqual(recordClue(firstNews.clueId), true);
  assert.strictEqual(recordClue(firstNews.clueId), false, 'duplicate newspaper_clue claim must be ignored');

  const affMissions = missions.filter((m) => m.triggerType === 'affinity_talk');
  assert(affMissions.length >= 1, 'Expected affinity_talk missions');
  for (const am of affMissions) {
    assert.strictEqual(recordAffinityTalk(am.npcId, am.requiredAffinity - 1), false, `${am.id} triggered below requiredAffinity`);
    assert.strictEqual(recordAffinityTalk(am.npcId, am.requiredAffinity), true, `${am.id} failed at requiredAffinity`);
    assert.strictEqual(recordAffinityTalk(am.npcId, 100), false, `${am.id} double-claimed`);
  }

  const cookMissions = missions.filter((m) => m.triggerType === 'cook_gift');
  assert(cookMissions.length >= 1, 'Expected cook_gift missions');
  assert.strictEqual(recordCookGift('npc_tidak_ada'), false);
  for (const cm of cookMissions) {
    assert.strictEqual(recordCookGift(cm.npcId), true, `${cm.id} cook_gift failed`);
    assert.strictEqual(recordCookGift(cm.npcId), false, `${cm.id} cook_gift double-claimed`);
  }

  // Verify partial visibility matches claimed entries
  const midPayload = getClientMissions();
  assert.strictEqual(midPayload.missions.length, 1 + affMissions.length + cookMissions.length);
  assert.strictEqual(midPayload.undiscoveredCount, 26 - midPayload.missions.length);
  assert.strictEqual(badge26, false);

  // Claim up to 25/26 -> still locked
  const remaining = missions.filter((m) => !stored[m.id] || stored[m.id].status !== 'claimed');
  for (let i = 0; i < remaining.length - 1; i++) {
    assert.strictEqual(claimMission(remaining[i]), true);
  }
  assert.strictEqual(badge26, false, 'master_rahasia_26 must not unlock at 25/26');
  assert.strictEqual(title26, false);

  // Claim 26th mission -> unlocks master_rahasia_26 + detektif_legenda_cimpon
  assert.strictEqual(claimMission(remaining[remaining.length - 1]), true);
  assert.strictEqual(getClientMissions().undiscoveredCount, 0);
  assert.strictEqual(badge26, true, 'master_rahasia_26 must unlock at 26/26');
  assert.strictEqual(title26, true, 'detektif_legenda_cimpon must unlock at 26/26');

  return `missions=26, spoilerLeaks=0/26, triggers=(news=${newsMissions.length}, affinity=${affMissions.length}, cook=${cookMissions.length}), milestone=master_rahasia_26@26/26`;
});

// ---------------------------------------------------------------------------
// Print report & exit
// ---------------------------------------------------------------------------

console.log('=== Batch v7 Fase 10 Logic Simulation Suite ===');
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
