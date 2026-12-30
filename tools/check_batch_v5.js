#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');

const BATCH_V5_FILES = [
  'default.project.json',
  'data/npcs/npc_families_v5.json',
  'data/dialogs/dialogs_v5.json',
  'data/quests/secret_missions_v5.json',
  'data/minigames/minigames_v5.json',
  'src/server/Services/VillageWaypointGraph.luau',
  'src/server/Services/NpcLifeService.luau',
  'src/server/Services/SecretMissionService.luau',
  'src/server/Services/WeatherService.luau',
  'src/server/Services/FishingService.luau',
  'src/server/MapBuilder/FishingSpotBuilder.luau',
  'src/server/Services/GotongRoyongService.luau',
  'src/server/Services/ClubService.luau',
  'src/server/MapBuilder/ClubCornerBuilder.luau',
  'src/server/Services/MiniGameService.luau',
  'src/client/RemoteInvokeHelper.luau',
  'src/client/BookReaderHelpers.luau',
  'src/client/ExamUIHelpers.luau',
  'src/client/ReportUIHelpers.luau',
  'src/client/CompetitionUIHelpers.luau',
  'src/client/WeatherClientFX.luau',
  'src/client/FishingUI.luau',
  'src/client/ClubUI.luau',
  'src/client/MiniGameUI.luau',
  'src/client/NpcRoutineUI.luau',
];

const FORBIDDEN_PATTERNS = [
  { label: 'MemoryStoreService', regex: /\bMemoryStoreService\b/g },
  { label: 'MessagingService', regex: /\bMessagingService\b/g },
  { label: 'MarketplaceService', regex: /\bMarketplaceService\b/g },
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g },
  { label: 'Enum.Material.Rubber', regex: /\bEnum\.Material\.Rubber\b/g },
  { label: 'Enum.Material.CorrugatedMetal', regex: /\bEnum\.Material\.CorrugatedMetal\b/g },
  { label: 'while true', regex: /\bwhile\s+true\b/g },
  { label: 'hardcoded 3.57', regex: /\b3\.57\b/g },
];

const BATCH_V5_RF = [
  'GetNpcLifeSnapshot',
  'InspectSecretClue',
  'GetSecretMissions',
  'GetWeatherState',
  'FishingCast',
  'FishingReel',
  'FishingSellAll',
  'FishingBuyRod',
  'FishingGetState',
  'GotongRoyongAction',
  'ClubGetState',
  'ClubJoin',
  'ClubGetLeaderboard',
  'MiniGameStart',
  'MiniGameSubmit',
  'MiniGameGetStats',
];

const BATCH_V5_RE_FIRED = [
  { remote: 'SecretMissionEvent', service: 'SecretMissionService' },
  { remote: 'WeatherChanged', service: 'WeatherService' },
  { remote: 'GotongRoyongUpdated', service: 'GotongRoyongService', requireClient: true },
  { remote: 'NpcLifeUpdated', service: 'NpcLifeService', requireClient: true },
];

const EXPECTED_PROJECT_MAPPINGS = {
  QuestsData: 'data/quests',
  DialogsData: 'data/dialogs',
  NpcLifeData: 'data/npcs',
  MiniGamesData: 'data/minigames',
};

const EXPECTED_MINIGAMES = ['aksara_jawa', 'math_sprint', 'ipas_chain', 'bind_spell'];

function relPath(filePath) {
  return path.relative(ROOT_DIR, filePath).replace(/\\/g, '/');
}

function collectFiles(dir, ext, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      collectFiles(full, ext, out);
    } else if (entry.isFile() && entry.name.endsWith(ext)) {
      out.push(full);
    }
  }
  return out;
}

// Replace Luau comments with spaces while preserving newlines and string literals.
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
        const closeToken = ']' + '='.repeat(eqCount) + ']';
        const closeIdx = src.indexOf(closeToken, i + 4 + eqCount);
        const end = closeIdx === -1 ? n : closeIdx + closeToken.length;
        for (let k = i; k < end; k++) {
          out += src[k] === '\n' ? '\n' : ' ';
        }
        i = end;
      } else {
        while (i < n && src[i] !== '\n') {
          out += ' ';
          i++;
        }
      }
      continue;
    }

    const eqCount = matchLongBracket(i);
    if (eqCount >= 0) {
      const closeToken = ']' + '='.repeat(eqCount) + ']';
      const closeIdx = src.indexOf(closeToken, i + 2 + eqCount);
      const end = closeIdx === -1 ? n : closeIdx + closeToken.length;
      out += src.slice(i, end);
      i = end;
      continue;
    }

    out += ch;
    i++;
  }
  return out;
}

function lineNumberAt(text, index) {
  let line = 1;
  for (let i = 0; i < index; i++) {
    if (text[i] === '\n') line++;
  }
  return line;
}

function extractTableBlock(code, keyName) {
  const re = new RegExp(`\\b${keyName}\\s*=\\s*(?:table\\.freeze\\s*\\(\\s*)?\\{`);
  const match = re.exec(code);
  if (!match) return null;
  const openBrace = match.index + match[0].length - 1;
  let depth = 0;
  for (let i = openBrace; i < code.length; i++) {
    if (code[i] === '{') depth++;
    else if (code[i] === '}') {
      depth--;
      if (depth === 0) return code.slice(openBrace + 1, i);
    }
  }
  return null;
}

function extractFunctionBody(code, fnName) {
  const re = new RegExp(`function\\s+[A-Za-z0-9_.]*\\b${fnName}\\s*\\(`);
  const match = re.exec(code);
  if (!match) return null;
  const nextFn = code.indexOf('\nfunction ', match.index + 1);
  const nextLocalFn = code.indexOf('\nlocal function ', match.index + 1);
  const candidates = [nextFn, nextLocalFn].filter((idx) => idx !== -1);
  const end = candidates.length > 0 ? Math.min(...candidates) : code.length;
  return code.slice(match.index, end);
}

function extractCallArgs(code, fnName) {
  const results = [];
  const re = new RegExp(`\\b${fnName}\\s*\\(`, 'g');
  let m;
  while ((m = re.exec(code)) !== null) {
    const before = code.slice(Math.max(0, m.index - 20), m.index);
    if (/\bfunction\s+$/.test(before)) continue;
    let i = m.index + m[0].length;
    let depth = 1;
    const args = [];
    let cur = '';
    while (i < code.length && depth > 0) {
      const ch = code[i];
      if (ch === '(' || ch === '{') {
        depth++;
        cur += ch;
      } else if (ch === ')' || ch === '}') {
        depth--;
        if (depth === 0) {
          args.push(cur.trim());
          break;
        }
        cur += ch;
      } else if (ch === ',' && depth === 1) {
        args.push(cur.trim());
        cur = '';
      } else {
        cur += ch;
      }
      i++;
    }
    results.push({ args, line: lineNumberAt(code, m.index) });
  }
  return results;
}

function readJson(rel) {
  const full = path.join(ROOT_DIR, rel);
  return JSON.parse(fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, ''));
}

function readCode(rel) {
  const full = path.join(ROOT_DIR, rel);
  if (!fs.existsSync(full)) return null;
  return stripLuauComments(fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, ''));
}

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

// 1. All Batch v5 files exist
const missingFiles = BATCH_V5_FILES.filter((f) => !fs.existsSync(path.join(ROOT_DIR, f)));
record(
  missingFiles.length === 0,
  `Batch v5 files exist (${BATCH_V5_FILES.length - missingFiles.length}/${BATCH_V5_FILES.length})`,
  missingFiles.map((f) => `Missing: ${f}`)
);

// 2. default.project.json mappings
const projErrors = [];
if (fs.existsSync(path.join(ROOT_DIR, 'default.project.json'))) {
  const proj = readJson('default.project.json');
  const ss = proj && proj.tree && proj.tree.ServerStorage ? proj.tree.ServerStorage : {};
  for (const [key, expectedPath] of Object.entries(EXPECTED_PROJECT_MAPPINGS)) {
    const actualPath = ss[key] && ss[key].$path;
    if (actualPath !== expectedPath) {
      projErrors.push(`ServerStorage.${key}.$path expected "${expectedPath}", got "${actualPath}"`);
    }
  }
} else {
  projErrors.push('Missing: default.project.json');
}
record(
  projErrors.length === 0,
  'default.project.json maps QuestsData, DialogsData, NpcLifeData, MiniGamesData',
  projErrors
);

// 3. All src/**/*.luau start with --!strict, LF-only, zero forbidden tokens
const allLuauFiles = collectFiles(SRC_DIR, '.luau').sort();
const lineErrors = [];
const forbiddenHits = [];

for (const filePath of allLuauFiles) {
  const raw = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '');
  const rel = relPath(filePath);
  const firstLine = raw.split(/\r?\n/, 1)[0].trim();

  if (firstLine !== '--!strict') {
    lineErrors.push(`${rel}:1 expected --!strict, got "${firstLine}"`);
  }
  if (raw.includes('\r\n')) {
    lineErrors.push(`${rel} contains CRLF line endings`);
  }

  const codeOnly = stripLuauComments(raw);
  for (const { label, regex } of FORBIDDEN_PATTERNS) {
    regex.lastIndex = 0;
    let m;
    while ((m = regex.exec(codeOnly)) !== null) {
      forbiddenHits.push(`${rel}:${lineNumberAt(codeOnly, m.index)} uses "${label}"`);
    }
  }
}

record(
  lineErrors.length === 0,
  `All src/**/*.luau start with --!strict and use LF only (${allLuauFiles.length} files)`,
  lineErrors
);

record(
  forbiddenHits.length === 0,
  `Zero forbidden tokens across ${allLuauFiles.length} src/**/*.luau files`,
  forbiddenHits
);

// 4. Config.luau Batch v5 invariants
const configCode = readCode('src/shared/Config.luau');
const configErrors = [];
if (configCode === null) {
  configErrors.push('Missing: src/shared/Config.luau');
} else {
  const checks = [
    ['STUDS_PER_METER = 4.25', /\bSTUDS_PER_METER\s*=\s*4\.25\b/],
    ['TOKO_SATI_UNDER_CONSTRUCTION = true', /\bTOKO_SATI_UNDER_CONSTRUCTION\s*=\s*true\b/],
    ['CROSS_SERVER_APIS_ENABLED = false', /\bCROSS_SERVER_APIS_ENABLED\s*=\s*false\b/],
    ['LIVE_ROBUX_ENABLED = false', /\bLIVE_ROBUX_ENABLED\s*=\s*false\b/],
    ['NPC_LIFE_V5_ENABLED = true', /\bNPC_LIFE_V5_ENABLED\s*=\s*true\b/],
    ['MAX_ACTIVE_NPC_RIGS = 18', /\bMAX_ACTIVE_NPC_RIGS\s*=\s*18\b/],
  ];
  for (const [desc, re] of checks) {
    if (!re.test(configCode)) configErrors.push(`Expected ${desc}`);
  }
}
record(configErrors.length === 0, 'Config.luau Batch v5 invariants', configErrors);

// 5. All 20 Batch v5 remotes defined in Remotes.luau & wired on server (and client for synced REs)
const remotesCode = readCode('src/shared/Remotes.luau');
const serverCode = readCode('src/server/init.server.luau');
const clientLuauFiles = collectFiles(path.join(SRC_DIR, 'client'), '.luau').sort();
const clientCodes = clientLuauFiles.map((fp) => ({
  rel: relPath(fp),
  code: stripLuauComments(fs.readFileSync(fp, 'utf8').replace(/^\uFEFF/, '')),
}));
const allV5Remotes = [
  ...BATCH_V5_RF,
  ...BATCH_V5_RE_FIRED.map((e) => e.remote),
];
const remoteErrors = [];

function hasClientListener(remoteName) {
  const directRe = new RegExp(`\\b${remoteName}\\s*\\.\\s*OnClientEvent\\b`);
  const aliasRe = new RegExp(`local\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=[^\\n]*\\b${remoteName}\\b`, 'g');
  for (const { code } of clientCodes) {
    if (directRe.test(code)) return true;
    aliasRe.lastIndex = 0;
    let m;
    while ((m = aliasRe.exec(code)) !== null) {
      if (new RegExp(`\\b${m[1]}\\s*\\.\\s*OnClientEvent\\b`).test(code)) return true;
    }
  }
  return false;
}

if (remotesCode === null) {
  remoteErrors.push('Missing: src/shared/Remotes.luau');
} else {
  const namesBlock = extractTableBlock(remotesCode, 'NAMES') || '';
  const ensureBody = extractFunctionBody(remotesCode, 'ensureAll') || '';
  const waitBody = extractFunctionBody(remotesCode, 'waitForAll') || '';
  for (const name of allV5Remotes) {
    if (!new RegExp(`\\b${name}\\s*=\\s*"${name}"`).test(namesBlock)) {
      remoteErrors.push(`Remotes.luau NAMES missing ${name}`);
    }
    if (!new RegExp(`NAMES\\.${name}\\b`).test(ensureBody)) {
      remoteErrors.push(`Remotes.luau ensureAll() missing ${name}`);
    }
    if (!new RegExp(`NAMES\\.${name}\\b`).test(waitBody)) {
      remoteErrors.push(`Remotes.luau waitForAll() missing ${name}`);
    }
  }
}

if (serverCode === null) {
  remoteErrors.push('Missing: src/server/init.server.luau');
} else {
  for (const name of BATCH_V5_RF) {
    if (!new RegExp(`\\bremotes\\.${name}\\.OnServerInvoke\\s*=`).test(serverCode)) {
      remoteErrors.push(`init.server.luau missing OnServerInvoke handler for ${name}`);
    }
  }
  for (const { remote, service, requireClient } of BATCH_V5_RE_FIRED) {
    const startRe = new RegExp(`startOptionalService\\(\\s*"${service}"\\s*,\\s*\\{[^}]*remotes\\s*=\\s*remotes`, 's');
    if (!startRe.test(serverCode)) {
      remoteErrors.push(`init.server.luau does not pass remotes to ${service} (for ${remote})`);
    }
    const svcCode = readCode(`src/server/Services/${service}.luau`);
    if (svcCode === null || !new RegExp(`\\b${remote}\\b`).test(svcCode)) {
      remoteErrors.push(`${service}.luau does not reference S->C event ${remote}`);
    }
    if (requireClient && !hasClientListener(remote)) {
      remoteErrors.push(`src/client/**/*.luau missing OnClientEvent listener for ${remote}`);
    }
  }
}

record(
  remoteErrors.length === 0,
  `All ${allV5Remotes.length} Batch v5 remotes defined & wired (${BATCH_V5_RF.length} RF + ${BATCH_V5_RE_FIRED.length} RE, incl. both-sides check for NpcLifeUpdated & GotongRoyongUpdated)`,
  remoteErrors
);

// 6. data/minigames/minigames_v5.json validation
const mgErrors = [];
let mgTotal = 0;
let mgCount = 0;
if (!fs.existsSync(path.join(ROOT_DIR, 'data/minigames/minigames_v5.json'))) {
  mgErrors.push('Missing: data/minigames/minigames_v5.json');
} else {
  const mgData = readJson('data/minigames/minigames_v5.json');
  const games = mgData && mgData.games && typeof mgData.games === 'object' ? mgData.games : {};
  const gameKeys = Object.keys(games);
  mgCount = gameKeys.length;
  if (mgCount !== 4) {
    mgErrors.push(`Expected 4 games, got ${mgCount} (${gameKeys.join(', ')})`);
  }
  for (const expected of EXPECTED_MINIGAMES) {
    if (!Array.isArray(games[expected])) {
      mgErrors.push(`Missing game array: ${expected}`);
    }
  }
  const seenIds = new Set();
  for (const [gameId, questions] of Object.entries(games)) {
    if (!Array.isArray(questions)) {
      mgErrors.push(`Game "${gameId}" is not an array`);
      continue;
    }
    if (questions.length !== 16) {
      mgErrors.push(`Game "${gameId}" expected 16 questions, got ${questions.length}`);
    }
    for (const q of questions) {
      mgTotal++;
      if (!q || typeof q.id !== 'string' || !q.id) {
        mgErrors.push(`${gameId}: question missing valid id`);
        continue;
      }
      if (seenIds.has(q.id)) mgErrors.push(`${gameId}: duplicate question id "${q.id}"`);
      seenIds.add(q.id);
      if (!Array.isArray(q.options) || q.options.length !== 4) {
        mgErrors.push(`${q.id}: expected 4 options, got ${Array.isArray(q.options) ? q.options.length : 'non-array'}`);
      }
      if (!Number.isInteger(q.correctIndex) || q.correctIndex < 0 || q.correctIndex > 3) {
        mgErrors.push(`${q.id}: invalid correctIndex ${q.correctIndex}`);
      }
      const exp = typeof q.explanation === 'string' ? q.explanation.trim() : '';
      if (exp.length < 25) {
        mgErrors.push(`${q.id}: explanation too short (${exp.length} chars, min 25)`);
      }
    }
  }
  if (mgTotal !== 64) {
    mgErrors.push(`Expected 64 total questions, got ${mgTotal}`);
  }
}
record(
  mgErrors.length === 0,
  `data/minigames/minigames_v5.json valid (${mgCount} games, ${mgTotal} questions)`,
  mgErrors
);

// 7. data/quests/secret_missions_v5.json validation
const smErrors = [];
let smCount = 0;
if (!fs.existsSync(path.join(ROOT_DIR, 'data/quests/secret_missions_v5.json'))) {
  smErrors.push('Missing: data/quests/secret_missions_v5.json');
} else {
  const smData = readJson('data/quests/secret_missions_v5.json');
  const missions = Array.isArray(smData && smData.missions) ? smData.missions : [];
  smCount = missions.length;
  const seen = new Set();
  if (smCount !== 12 && smCount !== 26) {
    smErrors.push(`Expected 12 or 26 secret missions, got ${smCount}`);
  }
  for (const m of missions) {
    if (!m || typeof m.id !== 'string' || !m.id) {
      smErrors.push('Mission missing valid id');
      continue;
    }
    if (seen.has(m.id)) smErrors.push(`Duplicate mission id: ${m.id}`);
    seen.add(m.id);
    for (const field of ['rewardCoins', 'rewardStars', 'rewardXp']) {
      if (typeof m[field] !== 'number' || m[field] <= 0) {
        smErrors.push(`${m.id}: ${field} must be > 0 (got ${m[field]})`);
      }
    }
  }
}
record(
  smErrors.length === 0,
  `data/quests/secret_missions_v5.json valid (${smCount} unique missions, positive rewards)`,
  smErrors
);

// 8. Safety markers
const safetyErrors = [];

const dpCode = readCode('src/server/Services/DataPersistenceService.luau');
if (dpCode === null) {
  safetyErrors.push('Missing: DataPersistenceService.luau');
} else if (!/\ballowLockTakeoverOnLast\s*:\s*boolean\b/.test(dpCode)) {
  safetyErrors.push('DataPersistenceService.luau missing allowLockTakeoverOnLast parameter');
} else {
  const calls = extractCallArgs(dpCode, 'runUpdateAsyncWithRetry');
  if (calls.length === 0) {
    safetyErrors.push('DataPersistenceService.luau has no runUpdateAsyncWithRetry() call sites');
  }
  for (const c of calls) {
    if (c.args[3] !== 'false') {
      safetyErrors.push(
        `DataPersistenceService.luau:${c.line} runUpdateAsyncWithRetry allowLockTakeoverOnLast arg expected false, got "${c.args[3]}"`
      );
    }
  }
}

const cosCode = readCode('src/server/Services/CosmeticCatalogService.luau');
if (cosCode === null || !/\bactivePurchases\b/.test(cosCode)) {
  safetyErrors.push('CosmeticCatalogService.luau missing activePurchases guard');
}

if (serverCode === null || !/\bfunction\s+isAdminOrStudio\s*\(/.test(serverCode)) {
  safetyErrors.push('init.server.luau missing isAdminOrStudio helper');
}

const smSvcCode = readCode('src/server/Services/SecretMissionService.luau');
if (smSvcCode === null) {
  safetyErrors.push('Missing: SecretMissionService.luau');
} else {
  const fnBody = extractFunctionBody(smSvcCode, 'getClientMissions');
  if (fnBody === null) {
    safetyErrors.push('SecretMissionService.luau missing getClientMissions()');
  } else if (!/entry\.status\s*~=\s*"undiscovered"/.test(fnBody)) {
    safetyErrors.push('SecretMissionService.getClientMissions() missing undiscovered anti-spoiler filter');
  }
}

const reportCode = readCode('src/client/ReportUIHelpers.luau');
let badgeCount = 0;
if (reportCode === null) {
  safetyErrors.push('Missing: ReportUIHelpers.luau');
} else {
  const badgeBlock = extractTableBlock(reportCode, 'DEFAULT_EXPLORATION_BADGES');
  const matches = badgeBlock ? badgeBlock.match(/\bid\s*=\s*"[^"]+"/g) : null;
  badgeCount = matches ? matches.length : 0;
  if (badgeCount < 16) {
    safetyErrors.push(`ReportUIHelpers.luau expected >= 16 badges in DEFAULT_EXPLORATION_BADGES, got ${badgeCount}`);
  }
}

record(
  safetyErrors.length === 0,
  `Safety markers (allowLockTakeoverOnLast=false, activePurchases, isAdminOrStudio, getClientMissions anti-spoiler, ${badgeCount} badges)`,
  safetyErrors
);

console.log('=== Batch v5 Verification Summary ===');
for (const r of results) {
  console.log(`[${r.ok ? 'PASS' : 'FAIL'}] ${r.label}`);
  for (const d of r.details) {
    console.log(`       - ${d}`);
  }
}
console.log('-------------------------------------');
console.log(
  `Result: ${failures === 0 ? 'PASS' : 'FAIL'} (${results.length - failures}/${results.length} checks passed, ${failures} failed)`
);

process.exit(failures === 0 ? 0 : 1);
