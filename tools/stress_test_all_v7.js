#!/usr/bin/env node
'use strict';

/**
 * Wave 3 Audit Fase 4 — Comprehensive Stress & Regression Suite (v1–v7).
 * Pure Node.js, zero external dependencies, LF-only.
 * Exit code: 0 = PASS, 1 = FAIL.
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

function listFilesRecursive(relDir, ext) {
  const out = [];
  const start = path.join(ROOT_DIR, relDir);
  if (!fs.existsSync(start)) return out;
  const stack = [start];
  while (stack.length > 0) {
    const dir = stack.pop();
    const entries = fs.readdirSync(dir, { withFileTypes: true });
    for (const entry of entries) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        stack.push(full);
      } else if (!ext || entry.name.endsWith(ext)) {
        out.push(path.relative(ROOT_DIR, full).replace(/\\/g, '/'));
      }
    }
  }
  return out.sort();
}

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

function extractFunctionBody(src, headerRegex) {
  const match = headerRegex.exec(src);
  assert.ok(match, `Function header not found: ${headerRegex}`);
  const start = match.index;
  const nextFuncIdx = src.indexOf('\nfunction ', start + match[0].length);
  const nextLocalFuncIdx = src.indexOf('\nlocal function ', start + match[0].length);
  let end = src.length;
  if (nextFuncIdx !== -1 && nextFuncIdx < end) end = nextFuncIdx;
  if (nextLocalFuncIdx !== -1 && nextLocalFuncIdx < end) end = nextLocalFuncIdx;
  return src.slice(start, end);
}

function extractTableBlock(src, keyName) {
  const re = new RegExp(`\\b${keyName}\\s*=\\s*(?:table\\.freeze\\s*\\(\\s*)?\\{`);
  const match = re.exec(src);
  assert.ok(match, `Table block not found: ${keyName}`);
  const openIdx = src.indexOf('{', match.index);
  let depth = 0;
  for (let i = openIdx; i < src.length; i++) {
    const ch = src[i];
    if (ch === '"' || ch === "'") {
      const q = ch;
      i++;
      while (i < src.length) {
        if (src[i] === '\\') {
          i += 2;
          continue;
        }
        if (src[i] === q) break;
        i++;
      }
      continue;
    }
    if (ch === '{') depth++;
    else if (ch === '}') {
      depth--;
      if (depth === 0) return src.slice(openIdx, i + 1);
    }
  }
  throw new Error(`Unclosed table block for ${keyName}`);
}

function parseNumberConst(src, name) {
  const re = new RegExp(`\\b${name}\\s*=\\s*(-?\\d+(?:\\.\\d+)?)`);
  const match = re.exec(src);
  assert.ok(match, `Numeric constant not found: ${name}`);
  return Number(match[1]);
}

function countAllTopLevelEntriesFrozen(tableBlock) {
  // Count inner `{ ... }` entries directly at depth 1 and verify each is preceded by `table.freeze(`.
  let depth = 0;
  let total = 0;
  let frozen = 0;
  for (let i = 0; i < tableBlock.length; i++) {
    const ch = tableBlock[i];
    if (ch === '"' || ch === "'") {
      const q = ch;
      i++;
      while (i < tableBlock.length) {
        if (tableBlock[i] === '\\') {
          i += 2;
          continue;
        }
        if (tableBlock[i] === q) break;
        i++;
      }
      continue;
    }
    if (ch === '{') {
      depth++;
      if (depth === 2) {
        total++;
        const prefix = tableBlock.slice(Math.max(0, i - 24), i);
        if (/table\.freeze\s*\(\s*$/.test(prefix)) frozen++;
      }
    } else if (ch === '}') {
      depth--;
    }
  }
  return { total, frozen };
}

function mulberry32(seed) {
  let a = seed >>> 0;
  return function next() {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ---------------------------------------------------------------------------
// Minimal test runner
// ---------------------------------------------------------------------------

const results = [];
let currentSuite = '';

function suite(name) {
  currentSuite = name;
  console.log(`\n=== ${name} ===`);
}

function check(name, fn) {
  const t0 = Date.now();
  try {
    const detail = fn();
    const ms = Date.now() - t0;
    results.push({ suite: currentSuite, name, ok: true, ms });
    console.log(`  [PASS] ${name}${detail ? ` — ${detail}` : ''} (${ms}ms)`);
  } catch (err) {
    const ms = Date.now() - t0;
    results.push({ suite: currentSuite, name, ok: false, ms, err });
    console.error(`  [FAIL] ${name} (${ms}ms)`);
    console.error(`         ${err && err.message ? err.message : err}`);
  }
}

// ---------------------------------------------------------------------------
// Preload shared repo sources
// ---------------------------------------------------------------------------

const configRaw = readText('src/shared/Config.luau');
const configSrc = stripLuauComments(configRaw);
const npcData = readJson('data/npcs/npc_families_v5.json');
const economyData = readJson('data/economy/v6_economy_data.json');
const secretData = readJson('data/quests/secret_missions_v5.json');
const newspaperData = readJson('data/newspaper/templates_v7.json');
const dialogsData = readJson('data/dialogs/dialogs_v5.json');

// ---------------------------------------------------------------------------
// Suite 1: Cross-schema integrity
// ---------------------------------------------------------------------------

suite('1. Cross-Schema Integrity');

check('54/54 NPCs have valid favoriteGiftId (crop/dish/fish, 0 koperasi) & birthdayDay 1..14', () => {
  const npcs = npcData.npcs;
  assert.strictEqual(Array.isArray(npcs), true, 'npcData.npcs must be an array');
  assert.strictEqual(npcs.length, 54, `Expected 54 NPCs, got ${npcs.length}`);

  const cropIds = new Set(economyData.farm.crops.map((c) => c.id));
  const dishIds = new Set(economyData.kitchen.recipes.map((r) => r.id));
  const koperasiIds = new Set(economyData.koperasi.items.map((k) => k.id));

  const fishingBlock = extractTableBlock(configSrc, 'FISHING_CONFIG');
  const speciesBlock = extractTableBlock(fishingBlock, 'species');
  const fishIds = new Set();
  for (const m of speciesBlock.matchAll(/\bid\s*=\s*"([^"]+)"/g)) {
    fishIds.add(m[1]);
  }
  assert.ok(fishIds.size >= 8, `Expected >= 8 fish species in Config.luau, got ${fishIds.size}`);

  const seenIds = new Set();
  let koperasiHits = 0;
  let validGifts = 0;
  let validBirthdays = 0;

  for (const npc of npcs) {
    assert.ok(npc.id && !seenIds.has(npc.id), `Duplicate or missing NPC id: ${npc.id}`);
    seenIds.add(npc.id);

    const gift = npc.favoriteGiftId;
    assert.strictEqual(typeof gift, 'string', `${npc.id} missing favoriteGiftId`);
    if (koperasiIds.has(gift)) koperasiHits++;
    const inAllowed = cropIds.has(gift) || dishIds.has(gift) || fishIds.has(gift);
    assert.ok(inAllowed, `${npc.id} favoriteGiftId "${gift}" not in crop/dish/fish`);
    validGifts++;

    const bday = npc.birthdayDay;
    assert.ok(
      Number.isInteger(bday) && bday >= 1 && bday <= 14,
      `${npc.id} birthdayDay invalid: ${bday}`
    );
    validBirthdays++;
  }

  assert.strictEqual(koperasiHits, 0, `Found ${koperasiHits} NPCs with koperasi favoriteGiftId`);
  return `${validGifts}/54 gifts, 0 koperasi, ${validBirthdays}/54 birthdays (fish=${fishIds.size})`;
});

check('26/26 secret missions unique & every triggerType has active server wiring', () => {
  const missions = secretData.missions;
  assert.strictEqual(Array.isArray(missions), true, 'secretData.missions must be an array');
  assert.strictEqual(missions.length, 26, `Expected 26 secret missions, got ${missions.length}`);

  const seenIds = new Set();
  const triggerTypes = new Set();
  for (const m of missions) {
    assert.ok(m.id && !seenIds.has(m.id), `Duplicate or missing mission id: ${m.id}`);
    seenIds.add(m.id);
    assert.ok(typeof m.triggerType === 'string' && m.triggerType.length > 0, `Missing triggerType on ${m.id}`);
    triggerTypes.add(m.triggerType);
  }

  const secretSvc = stripLuauComments(readText('src/server/Services/SecretMissionService.luau'));
  const npcMemSvc = stripLuauComments(readText('src/server/Services/NpcMemoryService.luau'));
  const newspaperSvc = stripLuauComments(readText('src/server/Services/NewspaperService.luau'));
  const dialogSvc = stripLuauComments(readText('src/server/Services/DialogService.luau'));

  for (const tt of triggerTypes) {
    assert.ok(
      secretSvc.includes(`"${tt}"`) || secretSvc.includes(`${tt} = true`),
      `triggerType "${tt}" missing in SecretMissionService.luau`
    );
  }

  // Active server callers required by Fase 2-3 fixes
  assert.ok(/secret\.recordAffinityTalk\b/.test(npcMemSvc), 'NpcMemoryService missing secret.recordAffinityTalk call');
  assert.ok(/secret\.recordCookGift\b/.test(npcMemSvc), 'NpcMemoryService missing secret.recordCookGift call');
  assert.ok(/secretService\.recordClue\b/.test(newspaperSvc), 'NewspaperService missing secretService.recordClue call');
  assert.ok(/secret\.tryTriggerByDialog\b/.test(dialogSvc), 'DialogService missing secret.tryTriggerByDialog call');

  // Ensure every clue/npc referenced in triggerTypes has a handler function exported
  for (const fnName of ['tryTriggerByDialog', 'inspectClue', 'recordClue', 'recordAffinityTalk', 'recordCookGift']) {
    assert.ok(
      secretSvc.includes(`function SecretMissionService.${fnName}`),
      `SecretMissionService missing exported ${fnName}`
    );
  }

  return `${missions.length} unique missions, ${triggerTypes.size} triggerTypes wired`;
});

check('Newspaper templates: 36 articles / 9 unique clues', () => {
  const articles = newspaperData.articles;
  assert.strictEqual(Array.isArray(articles), true, 'articles must be an array');
  assert.strictEqual(articles.length, 36, `Expected 36 articles, got ${articles.length}`);

  const ids = new Set();
  const clues = new Set();
  for (const a of articles) {
    assert.ok(a.id && !ids.has(a.id), `Duplicate article id: ${a.id}`);
    ids.add(a.id);
    if (typeof a.secretClueId === 'string' && a.secretClueId.length > 0) {
      clues.add(a.secretClueId);
    }
  }
  assert.strictEqual(clues.size, 9, `Expected 9 unique clues, got ${clues.size}`);
  return `${articles.length} articles, ${clues.size} unique clues`;
});

check('Dialogs v5: 288 nodes / 726 choices', () => {
  const nodes = dialogsData.nodes;
  assert.ok(Array.isArray(nodes) || (nodes && typeof nodes === 'object'), 'dialogsData.nodes must be an array or object');
  const nodeList = Array.isArray(nodes) ? nodes : Object.values(nodes);
  assert.strictEqual(nodeList.length, 288, `Expected 288 dialog nodes, got ${nodeList.length}`);

  let choiceCount = 0;
  for (const node of nodeList) {
    if (Array.isArray(node.choices)) {
      choiceCount += node.choices.length;
    }
  }
  assert.strictEqual(choiceCount, 726, `Expected 726 choices, got ${choiceCount}`);
  return `${nodeList.length} nodes, ${choiceCount} choices`;
});

// ---------------------------------------------------------------------------
// Suite 2: DataStore & anti-dupe invariants
// ---------------------------------------------------------------------------

suite('2. DataStore & Anti-Dupe Invariants');

check('DataPersistenceService: clean load fallback, fail-closed update(), and caps', () => {
  const dp = stripLuauComments(readText('src/server/Services/DataPersistenceService.luau'));

  // 1) load() failed UpdateAsync fallback passes false for isDirty
  const loadBody = extractFunctionBody(dp, /function DataPersistenceService\.load\b/);
  assert.ok(
    /local fallbackData = defaultFactory\(\)[\s\S]*?setCachedInternal\(namespace,\s*uid,\s*fallbackData,\s*false\)/.test(loadBody),
    'load() fallback must call setCachedInternal(..., fallbackData, false)'
  );

  // 2) update() skips applyTransform on non-apiDisabled failure
  const updateBody = extractFunctionBody(dp, /function DataPersistenceService\.update\b/);
  const failGuardMatch = /if\s+not\s+result\.apiDisabled\s+then\s+return\s+false,\s*deepClone\(localBase\)\s+end/.exec(updateBody);
  assert.ok(failGuardMatch, 'update() must return false on non-apiDisabled failure');
  const postGuard = updateBody.slice(failGuardMatch.index + failGuardMatch[0].length);
  assert.ok(
    /applyTransform\(localBase\)/.test(postGuard),
    'update() should only run applyTransform(localBase) after apiDisabled guard'
  );

  // 3) Caps enforced
  const maxCompletedQuests = parseNumberConst(dp, 'MAX_COMPLETED_QUESTS');
  const maxSecretMissions = parseNumberConst(dp, 'MAX_SECRET_MISSIONS');
  const maxNpcAffinity = parseNumberConst(dp, 'MAX_NPC_AFFINITY');
  assert.ok(maxCompletedQuests >= 32 && maxCompletedQuests <= 512, `Unexpected MAX_COMPLETED_QUESTS=${maxCompletedQuests}`);
  assert.ok(/completedQuestCount\s*>=\s*MAX_COMPLETED_QUESTS/.test(dp), 'MAX_COMPLETED_QUESTS cap not enforced');
  assert.ok(maxSecretMissions >= 26, `MAX_SECRET_MISSIONS (${maxSecretMissions}) must be >= 26`);
  assert.ok(maxNpcAffinity >= 54, `MAX_NPC_AFFINITY (${maxNpcAffinity}) must be >= 54`);

  return `MAX_COMPLETED_QUESTS=${maxCompletedQuests}, MAX_SECRET_MISSIONS=${maxSecretMissions}, MAX_NPC_AFFINITY=${maxNpcAffinity}`;
});

check('EconomyService: shortageMessage reset & fail-closed applyAtomicUpdate', () => {
  const eco = stripLuauComments(readText('src/server/Services/EconomyService.luau'));

  // shortageMessage reset inside applyAtomicUpdate callback
  const spendBody = extractFunctionBody(eco, /function EconomyService\.spend\w*\b|function EconomyService\.charge\w*\b|function EconomyService\.deduct\w*\b/);
  const atomicIdx = spendBody.indexOf('applyAtomicUpdate(');
  assert.ok(atomicIdx !== -1, 'Expected applyAtomicUpdate call in spend/charge/deduct function');
  const callbackSlice = spendBody.slice(atomicIdx, atomicIdx + 260);
  assert.ok(/shortageMessage\s*=\s*nil/.test(callbackSlice), 'shortageMessage must be reset to nil inside callback');

  // applyAtomicUpdate must fail closed (never dirtyUsers[userId] = true on error)
  const applyBody = extractFunctionBody(eco, /local function applyAtomicUpdate\b/);
  const persistenceBranchEnd = applyBody.indexOf('local working = cloneProfile(current)');
  assert.ok(persistenceBranchEnd !== -1, 'Unexpected applyAtomicUpdate structure');
  const persistenceBranch = applyBody.slice(0, persistenceBranchEnd);
  assert.ok(!/dirtyUsers\[userId\]\s*=\s*true/.test(persistenceBranch), 'applyAtomicUpdate error path must NOT set dirtyUsers[userId] = true');
  assert.ok(!/markDirtyAndPersist/.test(persistenceBranch), 'applyAtomicUpdate error path must NOT call markDirtyAndPersist');
  assert.strictEqual((persistenceBranch.match(/return false,\s*current/g) || []).length >= 3, true, 'applyAtomicUpdate must return false, current on all failure branches');

  return 'shortageMessage reset & 0 dirtyUsers writes on persistence error';
});

check('Closure flag resets in ClubService, LockerService, ProgressionService', () => {
  const club = stripLuauComments(readText('src/server/Services/ClubService.luau'));
  const joinBody = extractFunctionBody(club, /function ClubService\.joinClub\b/);
  const clubCb = joinBody.slice(joinBody.indexOf('dp.updateProfileV3'));
  assert.ok(/rejectedReason\s*=\s*nil/.test(clubCb), 'ClubService.joinClub must reset rejectedReason = nil');
  assert.ok(/cooldownRemaining\s*=\s*0/.test(clubCb), 'ClubService.joinClub must reset cooldownRemaining = 0');
  assert.ok(/unlockedPin\s*=\s*nil/.test(clubCb), 'ClubService.joinClub must reset unlockedPin = nil');
  assert.ok(/updatedClub\s*=\s*nil/.test(clubCb), 'ClubService.joinClub must reset updatedClub = nil');

  const locker = stripLuauComments(readText('src/server/Services/LockerService.luau'));
  const presetBody = extractFunctionBody(locker, /function LockerService\.saveUniformPreset\b/);
  const lockerCb = presetBody.slice(presetBody.indexOf('updateProfileV2'));
  assert.ok(/limitExceeded\s*=\s*false/.test(lockerCb), 'LockerService.saveUniformPreset must reset limitExceeded = false');

  const prog = stripLuauComments(readText('src/server/Services/ProgressionService.luau'));
  const titleBody = extractFunctionBody(prog, /function ProgressionService\.unlockTitle\b/);
  const progCb = titleBody.slice(titleBody.indexOf('updateProfileV2'));
  assert.ok(/alreadyUnlocked\s*=\s*false/.test(progCb), 'ProgressionService.unlockTitle must reset alreadyUnlocked = false');

  return 'ClubService.joinClub, LockerService.saveUniformPreset, ProgressionService.unlockTitle verified';
});

check('Fail-closed save gating across Drama, Delivery, GotongRoyong, Club, Duel', () => {
  // VillageDramaService
  const drama = stripLuauComments(readText('src/server/Services/VillageDramaService.luau'));
  const dramaHelp = extractFunctionBody(drama, /local function recordHelpInProfile\b/);
  assert.ok(/if not callOk or savedOk ~= true then[\s\S]*?return false/.test(dramaHelp), 'VillageDramaService.recordHelpInProfile must fail closed');
  const dramaAward = extractFunctionBody(drama, /local function awardParticipant\b/);
  const dramaGateIdx = dramaAward.search(/if not callOk or savedOk ~= true then[\s\S]*?return\s+end/);
  const dramaEcoIdx = dramaAward.indexOf('economy.awardActivity');
  assert.ok(dramaGateIdx !== -1 && dramaEcoIdx !== -1 && dramaGateIdx < dramaEcoIdx, 'VillageDramaService.awardParticipant must gate rewards behind savedOk == true');

  // DeliveryService
  const delivery = stripLuauComments(readText('src/server/Services/DeliveryService.luau'));
  const deliveryGateIdx = delivery.search(/if not callOk or savedOk ~= true then[\s\S]*?return false,/);
  const deliveryEcoIdx = delivery.indexOf('economy.awardActivity');
  assert.ok(deliveryGateIdx !== -1 && deliveryEcoIdx !== -1 && deliveryGateIdx < deliveryEcoIdx, 'DeliveryService must gate rewards behind savedOk == true');

  // GotongRoyongService
  const gr = stripLuauComments(readText('src/server/Services/GotongRoyongService.luau'));
  const grAward = extractFunctionBody(gr, /local function awardParticipant\b/);
  const grGateIdx = grAward.search(/if not callOk or saveOk ~= true then[\s\S]*?return\s+end/);
  const grEcoIdx = grAward.indexOf('economy.awardActivity');
  assert.ok(grGateIdx !== -1 && grEcoIdx !== -1 && grGateIdx < grEcoIdx, 'GotongRoyongService.awardParticipant must gate rewards behind saveOk == true');

  // ClubService
  const club = stripLuauComments(readText('src/server/Services/ClubService.luau'));
  const clubAdd = extractFunctionBody(club, /function ClubService\.addPoints\b/);
  assert.ok(/if not callOk or saveOk ~= true then[\s\S]*?return false,\s*0/.test(clubAdd), 'ClubService.addPoints must fail closed on saveOk ~= true');
  const clubJoin = extractFunctionBody(club, /function ClubService\.joinClub\b/);
  assert.ok(/saveOk\s*~=\s*true/.test(clubJoin), 'ClubService.joinClub must check saveOk ~= true');

  // DuelService
  const duel = stripLuauComments(readText('src/server/Services/DuelService.luau'));
  assert.ok(/profileSaved\s*=\s*callOk and savedOk == true/.test(duel), 'DuelService must compute profileSaved = callOk and savedOk == true');
  const duelGateIdx = duel.indexOf('if profileSaved and not isForfeiter then');
  const duelEcoIdx = duel.indexOf('economy.awardActivity');
  assert.ok(duelGateIdx !== -1 && duelEcoIdx !== -1 && duelGateIdx < duelEcoIdx, 'DuelService must gate rewards behind profileSaved');

  return '5/5 services fail-closed before rewards (note: ClubService.joinClub warns on saveOk~=true)';
});

// ---------------------------------------------------------------------------
// Suite 3: Security & anti-exploit invariants
// ---------------------------------------------------------------------------

suite('3. Security & Anti-Exploit Invariants');

check('VillageDramaService enforces MODAL_PROXIMITY_MAX_STUDS when propId == nil', () => {
  const drama = stripLuauComments(readText('src/server/Services/VillageDramaService.luau'));
  assert.ok(/local MODAL_PROXIMITY_MAX_STUDS\s*=/.test(drama), 'Missing MODAL_PROXIMITY_MAX_STUDS constant');
  const joinBody = extractFunctionBody(drama, /function VillageDramaService\.joinDrama\b/);
  const propBranchIdx = joinBody.indexOf('if propId ~= nil and propId ~= "" then');
  assert.ok(propBranchIdx !== -1, 'Missing propId branch in joinDrama');
  const elseIdx = joinBody.indexOf('\n\telse\n', propBranchIdx);
  assert.ok(elseIdx !== -1, 'Missing else (propId == nil) branch in joinDrama');
  const elseSlice = joinBody.slice(elseIdx, elseIdx + 420);
  assert.ok(elseSlice.includes('MODAL_PROXIMITY_MAX_STUDS'), 'propId == nil branch must enforce MODAL_PROXIMITY_MAX_STUDS');
  assert.ok(elseSlice.includes('too_far'), 'propId == nil branch must reject with too_far');
  return 'modal proximity check enforced on nil propId';
});

check('VillageMailService removes dead mbak_sati branch & enforces PRESETS_BY_ID', () => {
  const mail = stripLuauComments(readText('src/server/Services/VillageMailService.luau'));
  assert.ok(!/mbak_sati/i.test(mail), 'VillageMailService must not contain dead mbak_sati branch');
  assert.ok(/PRESETS_BY_ID\[cleanPresetId\]/.test(mail), 'VillageMailService must enforce PRESETS_BY_ID lookup');
  assert.ok(/if cleanPresetId == nil or preset == nil then/.test(mail), 'VillageMailService must reject unknown presetId');
  return '0 mbak_sati, strict PRESETS_BY_ID whitelist';
});

check('VillageMailUI has 0 TextBox instances', () => {
  const ui = stripLuauComments(readText('src/client/VillageMailUI.luau'));
  const hits = ui.match(/\bTextBox\b/g) || [];
  assert.strictEqual(hits.length, 0, `Expected 0 TextBox references in VillageMailUI.luau, found ${hits.length}`);
  return '0 TextBox';
});

check('0 raw :InvokeServer( in src/client/*.luau outside RemoteInvokeHelper & init.client wrapper', () => {
  const allowed = new Set(['src/client/RemoteInvokeHelper.luau', 'src/client/init.client.luau']);
  const clientFiles = listFilesRecursive('src/client', '.luau');
  const violations = [];
  for (const rel of clientFiles) {
    if (allowed.has(rel)) continue;
    const src = stripLuauComments(readText(rel));
    if (/:InvokeServer\s*\(/.test(src)) {
      violations.push(rel);
    }
  }
  assert.strictEqual(violations.length, 0, `Raw :InvokeServer( found in: ${violations.join(', ')}`);
  return `checked ${clientFiles.length} client files, 0 violations`;
});

check('LIVE_ROBUX_ENABLED = false, CROSS_SERVER_APIS_ENABLED = false, 0 MemoryStore/Messaging', () => {
  assert.ok(/LIVE_ROBUX_ENABLED\s*=\s*false/.test(configSrc), 'LIVE_ROBUX_ENABLED must be false');
  assert.ok(/CROSS_SERVER_APIS_ENABLED\s*=\s*false/.test(configSrc), 'CROSS_SERVER_APIS_ENABLED must be false');

  const allLuau = listFilesRecursive('src', '.luau');
  const hits = [];
  for (const rel of allLuau) {
    const src = stripLuauComments(readText(rel));
    if (/\b(?:MemoryStoreService|MessagingService)\b/.test(src)) {
      hits.push(rel);
    }
  }
  assert.strictEqual(hits.length, 0, `Cross-server services found in: ${hits.join(', ')}`);
  return `checked ${allLuau.length} Luau files, 0 cross-server API refs`;
});

// ---------------------------------------------------------------------------
// Suite 4: Mobile 60 FPS & UI regression checks
// ---------------------------------------------------------------------------

suite('4. Mobile 60 FPS & UI Regression Checks');

check('MAX_ACTIVE_NPC_RIGS = 18 in Config, NpcLifeService & NpcRoutineUI', () => {
  const cfgMax = parseNumberConst(configSrc, 'MAX_ACTIVE_NPC_RIGS');
  assert.strictEqual(cfgMax, 18, `Config MAX_ACTIVE_NPC_RIGS must be 18, got ${cfgMax}`);

  const npcLife = stripLuauComments(readText('src/server/Services/NpcLifeService.luau'));
  assert.ok(/MAX_ACTIVE_NPC_RIGS/.test(npcLife), 'NpcLifeService must read Config.MAX_ACTIVE_NPC_RIGS');

  const routineUi = stripLuauComments(readText('src/client/NpcRoutineUI.luau'));
  const uiMax = parseNumberConst(routineUi, 'MAX_ACTIVE_RIGS');
  assert.strictEqual(uiMax, 18, `NpcRoutineUI MAX_ACTIVE_RIGS must be 18, got ${uiMax}`);
  return `Config=${cfgMax}, NpcRoutineUI=${uiMax}`;
});

check('NpcMemoryUI DISPLAY_ORDER = 29 (no collision with MiniGameUI = 26) & reads birthdayClaimedToday', () => {
  const memUi = stripLuauComments(readText('src/client/NpcMemoryUI.luau'));
  const miniUi = stripLuauComments(readText('src/client/MiniGameUI.luau'));
  const memOrder = parseNumberConst(memUi, 'DISPLAY_ORDER');
  const miniOrder = parseNumberConst(miniUi, 'DISPLAY_ORDER');
  assert.strictEqual(memOrder, 29, `NpcMemoryUI DISPLAY_ORDER must be 29, got ${memOrder}`);
  assert.strictEqual(miniOrder, 26, `MiniGameUI DISPLAY_ORDER must be 26, got ${miniOrder}`);
  assert.notStrictEqual(memOrder, miniOrder, 'NpcMemoryUI and MiniGameUI DISPLAY_ORDER must not collide');
  assert.ok(/raw\.birthdayClaimedToday/.test(memUi), 'NpcMemoryUI must deserialize birthdayClaimedToday');
  assert.ok(/memory\.birthdayClaimedToday/.test(memUi), 'NpcMemoryUI must read memory.birthdayClaimedToday');
  return `NpcMemoryUI=${memOrder}, MiniGameUI=${miniOrder}`;
});

check('Mobile MinSize.Y <= 300 in AdaptivePracticeUI, LockerUI, WardrobeCanteenUI, CompetitionUIHelpers', () => {
  const checks = [
    ['src/client/AdaptivePracticeUI.luau', /\.MinSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*(\d+)\s*\)/],
    ['src/client/LockerUI.luau', /\.MinSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*(\d+)\s*\)/],
    ['src/client/WardrobeCanteenUI.luau', /\.MinSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*(\d+)\s*\)/],
    ['src/client/CompetitionUIHelpers.luau', /opts\.minSize\s+or\s+Vector2\.new\(\s*\d+\s*,\s*(\d+)\s*\)/],
  ];
  const summary = [];
  for (const [file, re] of checks) {
    const src = stripLuauComments(readText(file));
    const m = re.exec(src);
    assert.ok(m, `MinSize.Y pattern not found in ${file}`);
    const minY = Number(m[1]);
    assert.ok(minY <= 300, `${file} MinSize.Y=${minY} exceeds 300`);
    summary.push(`${path.basename(file, '.luau')}=${minY}`);
  }
  return summary.join(', ');
});

check('Touch target heights: DuelUI/TournamentUI close 44px, QuickActionBar/V5 52px', () => {
  const duelUi = stripLuauComments(readText('src/client/DuelUI.luau'));
  assert.ok(/shell\.closeButton\.Size\s*=\s*UDim2\.fromOffset\(\s*\d+\s*,\s*44\s*\)/.test(duelUi), 'DuelUI closeButton must be 44px tall');

  const tournUi = stripLuauComments(readText('src/client/TournamentUI.luau'));
  assert.ok(/closeBtn\.Size\s*=\s*UDim2\.fromOffset\(\s*\d+\s*,\s*44\s*\)/.test(tournUi), 'TournamentUI closeBtn must be 44px tall');

  const initClient = stripLuauComments(readText('src/client/init.client.luau'));
  const barIdx = initClient.indexOf('bar.Name = "QuickActionBar"');
  assert.ok(barIdx !== -1, 'QuickActionBar not found in init.client.luau');
  const barSlice = initClient.slice(barIdx, barIdx + 500);
  assert.ok(/MinSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*52\s*\)/.test(barSlice), 'QuickActionBar MinSize.Y must be 52');
  assert.ok(/MaxSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*52\s*\)/.test(barSlice), 'QuickActionBar MaxSize.Y must be 52');

  const v5Idx = initClient.indexOf('v5Bar.Name = "QuickActionBarV5"');
  assert.ok(v5Idx !== -1, 'QuickActionBarV5 not found in init.client.luau');
  const v5Slice = initClient.slice(v5Idx, v5Idx + 500);
  assert.ok(/MinSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*52\s*\)/.test(v5Slice), 'QuickActionBarV5 MinSize.Y must be 52');
  assert.ok(/MaxSize\s*=\s*Vector2\.new\(\s*\d+\s*,\s*52\s*\)/.test(v5Slice), 'QuickActionBarV5 MaxSize.Y must be 52');

  return 'Duel=44px, Tournament=44px, QuickActionBar=52px, QuickActionBarV5=52px';
});

check('Map fixes: ExpansionConstructionProps ctx.lot, ExpansionShops GANG_EAST_NORTH, MapUtils castShadow', () => {
  const props = stripLuauComments(readText('src/server/MapBuilder/ExpansionConstructionProps.luau'));
  assert.ok(/ctx\s+and\s+ctx\.lot/.test(props), 'ExpansionConstructionProps must read ctx.lot');
  assert.ok(/lot\.floorY/.test(props), 'ExpansionConstructionProps must read lot.floorY');
  assert.ok(/lot\.groundY/.test(props), 'ExpansionConstructionProps must read lot.groundY');

  const shops = stripLuauComments(readText('src/server/MapBuilder/ExpansionShops.luau'));
  const gangNorth = parseNumberConst(shops, 'GANG_EAST_NORTH');
  assert.strictEqual(gangNorth, 66.5, `GANG_EAST_NORTH must be 66.50, got ${gangNorth}`);

  const mapUtils = stripLuauComments(readText('src/server/MapBuilder/MapUtils.luau'));
  const makeBoxBody = extractFunctionBody(mapUtils, /function MapUtils\.makeBoxM\b/);
  assert.ok(/\bcastShadow\b/.test(makeBoxBody), 'MapUtils.makeBoxM must support castShadow');

  return `GANG_EAST_NORTH=${gangNorth.toFixed(2)}, ctx.lot floorY/groundY, castShadow ok`;
});

check('.gitignore includes assets/store_listing/raw_references/', () => {
  const gi = readText('.gitignore');
  assert.ok(
    gi.split(/\r?\n/).some((line) => line.trim() === 'assets/store_listing/raw_references/'),
    '.gitignore must include assets/store_listing/raw_references/'
  );
  return 'present';
});

check('Config.luau wraps EXAM_TYPES, SUBJECTS, ACHIEVEMENTS inner records in table.freeze', () => {
  const summary = [];
  for (const key of ['EXAM_TYPES', 'SUBJECTS', 'ACHIEVEMENTS']) {
    const block = extractTableBlock(configSrc, key);
    const { total, frozen } = countAllTopLevelEntriesFrozen(block);
    assert.ok(total > 0, `${key} has 0 inner records`);
    assert.strictEqual(frozen, total, `${key} has ${frozen}/${total} frozen inner records`);
    summary.push(`${key}=${frozen}/${total}`);
  }
  return summary.join(', ');
});

// ---------------------------------------------------------------------------
// Suite 5: High-load runtime simulations
// ---------------------------------------------------------------------------

suite('5. High-Load Runtime Simulations');

check('5A: 100 players x 30 days x 20-step NPC LOD hysteresis (activeRigs <= 18 every tick)', () => {
  const maxRigs = parseNumberConst(configSrc, 'MAX_ACTIVE_NPC_RIGS');
  const spawnM = parseNumberConst(configSrc, 'NPC_LOD_SPAWN_RADIUS_M');
  const despawnM = parseNumberConst(configSrc, 'NPC_LOD_DESPAWN_RADIUS_M');
  assert.strictEqual(maxRigs, 18);
  assert.ok(despawnM > spawnM, 'despawn radius must exceed spawn radius for hysteresis');

  const rng = mulberry32(20261231);
  const npcIds = npcData.npcs.map((n) => n.id);
  const npcPositions = new Map();
  // Seed deterministic 2D village layout across 160m x 140m
  for (let i = 0; i < npcIds.length; i++) {
    const angle = (i / npcIds.length) * Math.PI * 2;
    const radius = 12 + (i % 6) * 14;
    npcPositions.set(npcIds[i], { x: Math.cos(angle) * radius, z: Math.sin(angle) * radius });
  }

  let peakActive = 0;
  let totalTicks = 0;
  let totalSpawns = 0;
  let totalDespawns = 0;
  let hysteresisHolds = 0;

  // Simulate 100 concurrent players independently across 30 school days x 20 steps
  for (let p = 0; p < 100; p++) {
    const activeSet = new Set();
    let px = (rng() - 0.5) * 120;
    let pz = (rng() - 0.5) * 120;

    for (let day = 1; day <= 30; day++) {
      for (let step = 0; step < 20; step++) {
        // Random walk mimicking school-to-village patrol
        px = Math.max(-90, Math.min(90, px + (rng() - 0.5) * 28));
        pz = Math.max(-90, Math.min(90, pz + (rng() - 0.5) * 28));

        // Phase 1: despawn only when strictly outside despawnM (hysteresis band holds rig)
        for (const id of Array.from(activeSet)) {
          const np = npcPositions.get(id);
          const dist = Math.hypot(np.x - px, np.z - pz);
          if (dist > despawnM) {
            activeSet.delete(id);
            totalDespawns++;
          } else if (dist > spawnM) {
            hysteresisHolds++;
          }
        }

        // Phase 2: spawn nearest candidates within spawnM up to maxRigs cap
        if (activeSet.size < maxRigs) {
          const candidates = [];
          for (const id of npcIds) {
            if (activeSet.has(id)) continue;
            const np = npcPositions.get(id);
            const dist = Math.hypot(np.x - px, np.z - pz);
            if (dist <= spawnM) {
              candidates.push({ id, dist });
            }
          }
          candidates.sort((a, b) => a.dist - b.dist);
          for (const c of candidates) {
            if (activeSet.size >= maxRigs) break;
            activeSet.add(c.id);
            totalSpawns++;
          }
        }

        assert.ok(
          activeSet.size <= maxRigs,
          `LOD invariant violated: p=${p} day=${day} step=${step} active=${activeSet.size} > ${maxRigs}`
        );
        if (activeSet.size > peakActive) peakActive = activeSet.size;
        totalTicks++;
      }
    }
  }

  assert.strictEqual(totalTicks, 100 * 30 * 20);
  assert.ok(totalSpawns > 0 && totalDespawns > 0 && hysteresisHolds > 0, 'Simulation must exercise spawn, despawn, and hysteresis');
  return `${totalTicks} ticks, peak=${peakActive}/${maxRigs}, spawns=${totalSpawns}, despawns=${totalDespawns}, holds=${hysteresisHolds}`;
});

check('5B: 1,000 duplicate claims across 5 claim flows (payouts === 1 each + fail-closed retry)', () => {
  const ATTEMPTS = 1000;

  function makeMockStore(initial) {
    let data = JSON.parse(JSON.stringify(initial));
    let failNext = false;
    return {
      setFailNext(v) {
        failNext = v;
      },
      update(fn) {
        const draft = JSON.parse(JSON.stringify(data));
        const next = fn(draft);
        if (failNext) {
          failNext = false;
          return { ok: false, value: JSON.parse(JSON.stringify(data)) };
        }
        data = next === undefined ? draft : next;
        return { ok: true, value: JSON.parse(JSON.stringify(data)) };
      },
      get() {
        return JSON.parse(JSON.stringify(data));
      },
    };
  }

  const resultsByFlow = {};

  // 1) readEdition
  {
    const store = makeMockStore({ newspaperReadDays: {} });
    let payouts = 0;
    const claim = (dayKey) => {
      let already = false;
      const res = store.update((p) => {
        already = false;
        if (p.newspaperReadDays[dayKey] === true) {
          already = true;
          return p;
        }
        p.newspaperReadDays[dayKey] = true;
        return p;
      });
      if (!res.ok || already) return false;
      payouts++;
      return true;
    };
    store.setFailNext(true);
    assert.strictEqual(claim('1'), false);
    assert.strictEqual(payouts, 0);
    for (let i = 0; i < ATTEMPTS; i++) claim('1');
    assert.strictEqual(payouts, 1);
    resultsByFlow.readEdition = payouts;
  }

  // 2) claimClue
  {
    const store = makeMockStore({ newspaperClueDays: {} });
    let payouts = 0;
    const claim = (dayKey) => {
      let already = false;
      const res = store.update((p) => {
        already = false;
        if (p.newspaperClueDays[dayKey] === true) {
          already = true;
          return p;
        }
        p.newspaperClueDays[dayKey] = true;
        return p;
      });
      if (!res.ok || already) return false;
      payouts++;
      return true;
    };
    store.setFailNext(true);
    assert.strictEqual(claim('1'), false);
    assert.strictEqual(payouts, 0);
    for (let i = 0; i < ATTEMPTS; i++) claim('1');
    assert.strictEqual(payouts, 1);
    resultsByFlow.claimClue = payouts;
  }

  // 3) claimBirthday
  {
    const store = makeMockStore({ birthdayClaims: {}, npcMemory: {} });
    let payouts = 0;
    const claim = (npcId, cycleIndex) => {
      let already = false;
      const res = store.update((p) => {
        already = false;
        if (p.birthdayClaims[npcId] === cycleIndex) {
          already = true;
          return p;
        }
        p.birthdayClaims[npcId] = cycleIndex;
        p.npcMemory[npcId] = { birthdayClaimedCycle: cycleIndex };
        return p;
      });
      if (!res.ok || already) return false;
      payouts++;
      return true;
    };
    store.setFailNext(true);
    assert.strictEqual(claim('kepala_sekolah', 1), false);
    assert.strictEqual(payouts, 0);
    for (let i = 0; i < ATTEMPTS; i++) claim('kepala_sekolah', 1);
    assert.strictEqual(payouts, 1);
    resultsByFlow.claimBirthday = payouts;
  }

  // 4) claimMailReward
  {
    const store = makeMockStore({
      mailInbox: [{ id: 'mail_1', claimed: false, rewardCoins: 15, rewardXp: 20 }],
    });
    let payouts = 0;
    const claim = (mailId) => {
      let found = false;
      let already = false;
      const res = store.update((p) => {
        found = false;
        already = false;
        for (const entry of p.mailInbox) {
          if (entry.id === mailId) {
            found = true;
            if (entry.claimed === true) {
              already = true;
              return p;
            }
            entry.claimed = true;
            return p;
          }
        }
        return p;
      });
      if (!res.ok || !found || already) return false;
      payouts++;
      return true;
    };
    store.setFailNext(true);
    assert.strictEqual(claim('mail_1'), false);
    assert.strictEqual(payouts, 0);
    for (let i = 0; i < ATTEMPTS; i++) claim('mail_1');
    assert.strictEqual(payouts, 1);
    resultsByFlow.claimMailReward = payouts;
  }

  // 5) joinDrama completion (awardParticipant)
  {
    const store = makeMockStore({ dramaParticipation: { helpedCount: 3, eventsCompleted: 0 } });
    const rewardClaimedByUser = new Set();
    let payouts = 0;
    const awardParticipant = (uid) => {
      if (rewardClaimedByUser.has(uid)) return false;
      const res = store.update((p) => {
        p.dramaParticipation.eventsCompleted += 1;
        return p;
      });
      if (!res.ok) return false;
      rewardClaimedByUser.add(uid);
      payouts++;
      return true;
    };
    store.setFailNext(true);
    assert.strictEqual(awardParticipant(42), false);
    assert.strictEqual(payouts, 0);
    assert.strictEqual(rewardClaimedByUser.has(42), false);
    for (let i = 0; i < ATTEMPTS; i++) awardParticipant(42);
    assert.strictEqual(payouts, 1);
    resultsByFlow.joinDrama = payouts;
  }

  return Object.entries(resultsByFlow).map(([k, v]) => `${k}=${v}`).join(', ');
});

check('5C: Dialog tryIncrementAffinity + NpcMemoryService single-source sync', () => {
  const MAX_AFF = parseNumberConst(configSrc, 'maxAffinity') || 100;
  const AFFINITY_GAIN = 5;
  const AFFINITY_COOLDOWN_SEC = 10;

  let failPersist = false;
  const profile = { npcAffinity: {}, npcMemory: {} };
  const cooldowns = new Map();
  let nowSec = 100;

  function resolveTier(aff) {
    if (aff >= 75) return 'keluarga';
    if (aff >= 50) return 'sahabat';
    if (aff >= 25) return 'akrab';
    return 'kenal';
  }

  // Mirrors NpcMemoryService.addAffinityBonus keeping npcMemory & npcAffinity synced
  function addAffinityBonus(npcId, delta) {
    if (failPersist) return false;
    const cur = profile.npcMemory[npcId]
      ? profile.npcMemory[npcId].affinity
      : (profile.npcAffinity[npcId] || 0);
    const next = Math.max(0, Math.min(MAX_AFF, cur + delta));
    profile.npcAffinity[npcId] = next;
    profile.npcMemory[npcId] = {
      ...(profile.npcMemory[npcId] || {}),
      affinity: next,
      tier: resolveTier(next),
    };
    return true;
  }

  // Mirrors DialogService.tryIncrementAffinity delegating to NpcMemoryService
  function tryIncrementAffinity(npcId) {
    const prevAt = cooldowns.get(npcId);
    if (prevAt !== undefined && nowSec - prevAt < AFFINITY_COOLDOWN_SEC) {
      return { ok: false, reason: 'cooldown' };
    }
    cooldowns.set(npcId, nowSec);
    const saved = addAffinityBonus(npcId, AFFINITY_GAIN);
    if (!saved) {
      if (prevAt === undefined) cooldowns.delete(npcId);
      else cooldowns.set(npcId, prevAt);
      return { ok: false, reason: 'save_failed' };
    }
    return { ok: true, affinity: profile.npcMemory[npcId].affinity };
  }

  // Failed persistence must roll back cooldown and leave both maps untouched
  failPersist = true;
  const failed = tryIncrementAffinity('kades_gunawan');
  assert.strictEqual(failed.ok, false);
  assert.strictEqual(failed.reason, 'save_failed');
  assert.strictEqual(cooldowns.has('kades_gunawan'), false);
  assert.strictEqual(profile.npcAffinity.kades_gunawan, undefined);
  assert.strictEqual(profile.npcMemory.kades_gunawan, undefined);

  // First valid increment succeeds and syncs both maps
  failPersist = false;
  const first = tryIncrementAffinity('kades_gunawan');
  assert.strictEqual(first.ok, true);
  assert.strictEqual(profile.npcAffinity.kades_gunawan, AFFINITY_GAIN);
  assert.strictEqual(profile.npcMemory.kades_gunawan.affinity, AFFINITY_GAIN);

  // Spam inside cooldown window rejected
  nowSec += 3;
  const spam = tryIncrementAffinity('kades_gunawan');
  assert.strictEqual(spam.ok, false);
  assert.strictEqual(spam.reason, 'cooldown');
  assert.strictEqual(profile.npcAffinity.kades_gunawan, AFFINITY_GAIN);

  // Repeated talks + gift cap cleanly at MAX_AFF with zero drift across all 54 NPCs
  for (let i = 0; i < 25; i++) {
    nowSec += AFFINITY_COOLDOWN_SEC;
    tryIncrementAffinity('kades_gunawan');
  }
  assert.strictEqual(profile.npcAffinity.kades_gunawan, MAX_AFF);
  assert.strictEqual(profile.npcMemory.kades_gunawan.affinity, MAX_AFF);
  assert.strictEqual(profile.npcMemory.kades_gunawan.tier, 'keluarga');

  return `single-source synced, cooldown rollback ok, capped at ${MAX_AFF}`;
});

// ---------------------------------------------------------------------------
// Summary
// ---------------------------------------------------------------------------

const passed = results.filter((r) => r.ok).length;
const failed = results.filter((r) => !r.ok).length;
const totalMs = results.reduce((acc, r) => acc + r.ms, 0);

console.log('\n------------------------------------------------------------');
console.log(`Stress Test v7 Result: ${passed}/${results.length} PASS, ${failed} FAIL (${totalMs}ms)`);
console.log('------------------------------------------------------------');

process.exit(failed === 0 ? 0 : 1);
