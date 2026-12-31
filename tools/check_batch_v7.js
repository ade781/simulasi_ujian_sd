#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');
const SERVER_DIR = path.join(SRC_DIR, 'server');
const CLIENT_DIR = path.join(SRC_DIR, 'client');

const V7_SERVICES = [
  'NpcMemoryService',
  'NewspaperService',
  'VillageDramaService',
  'VillageMailService',
];

const V7_UIS = [
  'NpcMemoryUI',
  'NewspaperUI',
  'VillageDramaUI',
  'VillageMailUI',
];

const BATCH_V7_FILES = [
  ...V7_SERVICES.map((name) => `src/server/Services/${name}.luau`),
  ...V7_UIS.map((name) => `src/client/${name}.luau`),
  'data/newspaper/templates_v7.json',
];

const FORBIDDEN_PATTERNS = [
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g },
  { label: 'Rubber', regex: /\bRubber\b/g },
  { label: 'CorrugatedMetal', regex: /\bCorrugatedMetal\b/g },
  { label: 'while true', regex: /\bwhile\s+true\b/g },
  { label: 'MemoryStoreService', regex: /\bMemoryStoreService\b/g },
  { label: 'MessagingService', regex: /\bMessagingService\b/g },
  { label: 'hardcoded 3.57', regex: /\b3\.57\b/g },
];

const BATCH_V7_RF = [
  'GetNpcMemory',
  'GiftNpcItem',
  'NpcBirthdayClaim',
  'GetNewspaper',
  'ClaimNewspaperClue',
  'GetVillageDrama',
  'JoinVillageDrama',
  'GetVillageMail',
  'SendVillageMail',
  'ClaimMailReward',
  'GetVillageHallState',
  'SecretV7Sync',
];

const BATCH_V7_RE = ['NewspaperUpdated', 'VillageDramaUpdated'];

// Server-ready RFs without a dedicated v7 client caller yet (see check_batch_v6.js / VillageHallGetInfo).
const BATCH_V7_SERVER_ONLY_RF = new Set(['GetVillageHallState', 'SecretV7Sync']);

const NEWSPAPER_CATEGORIES = [
  'berita_dusun',
  'pasar_koperasi',
  'kegiatan_sekolah',
  'rahasia_petunjuk',
];

const V7_BADGE_IDS = [
  'sahabat_cimpon',
  'pembaca_koran',
  'pahlawan_dusun',
  'pengirim_surat',
  'master_rahasia_26',
];

function relPath(filePath) {
  return path.relative(ROOT_DIR, filePath).replace(/\\/g, '/');
}

function collectFiles(dir, ext, out = []) {
  if (!fs.existsSync(dir)) return out;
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

function readJson(rel) {
  const full = path.join(ROOT_DIR, rel);
  return JSON.parse(fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, ''));
}

function readCode(rel) {
  const full = path.join(ROOT_DIR, rel);
  if (!fs.existsSync(full)) return null;
  return stripLuauComments(fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, ''));
}

function countTableEntries(block) {
  let depth = 0;
  let count = 0;
  for (let i = 0; i < block.length; i++) {
    if (block[i] === '{') {
      if (depth === 0) count++;
      depth++;
    } else if (block[i] === '}') {
      depth--;
    }
  }
  return count;
}

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

// 1. All Batch v7 files exist
const missingFiles = BATCH_V7_FILES.filter((f) => !fs.existsSync(path.join(ROOT_DIR, f)));
record(
  missingFiles.length === 0,
  `Batch v7 files exist (${BATCH_V7_FILES.length - missingFiles.length}/${BATCH_V7_FILES.length})`,
  missingFiles.map((f) => `Missing: ${f}`)
);

// 2. default.project.json maps NewspaperData -> data/newspaper
const projErrors = [];
if (fs.existsSync(path.join(ROOT_DIR, 'default.project.json'))) {
  const proj = readJson('default.project.json');
  const ss = proj && proj.tree && proj.tree.ServerStorage ? proj.tree.ServerStorage : {};
  const actualPath = ss.NewspaperData && ss.NewspaperData.$path;
  if (actualPath !== 'data/newspaper') {
    projErrors.push(`ServerStorage.NewspaperData.$path expected "data/newspaper", got "${actualPath}"`);
  }
} else {
  projErrors.push('Missing: default.project.json');
}
record(projErrors.length === 0, 'default.project.json maps NewspaperData -> data/newspaper', projErrors);

// 3. All src/**/*.luau start with --!strict, LF-only (0 CR), zero critical forbidden tokens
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
  if (raw.includes('\r')) {
    lineErrors.push(`${rel} contains CR byte(s)`);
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

// 4. Config.luau Batch v7 invariants
const configCode = readCode('src/shared/Config.luau');
const configErrors = [];
if (configCode === null) {
  configErrors.push('Missing: src/shared/Config.luau');
} else {
  const scalarChecks = [
    ['NPC_TOTAL_TARGET = 54', /\bNPC_TOTAL_TARGET\s*=\s*54\b/],
    ['NPC_FAMILY_TARGET = 15', /\bNPC_FAMILY_TARGET\s*=\s*15\b/],
    ['MAX_ACTIVE_NPC_RIGS = 18', /\bMAX_ACTIVE_NPC_RIGS\s*=\s*18\b/],
  ];
  for (const [desc, re] of scalarChecks) {
    if (!re.test(configCode)) configErrors.push(`Expected ${desc}`);
  }

  const newspaperBlock = extractTableBlock(configCode, 'NEWSPAPER_CONFIG');
  if (newspaperBlock === null) {
    configErrors.push('Missing: NEWSPAPER_CONFIG table');
  }

  const dramaBlock = extractTableBlock(configCode, 'RANDOM_EVENT_CONFIG');
  if (dramaBlock === null) {
    configErrors.push('Missing: RANDOM_EVENT_CONFIG table');
  } else {
    if (!/\bmaxProps\s*=\s*6\b/.test(dramaBlock)) {
      configErrors.push('RANDOM_EVENT_CONFIG.maxProps expected 6');
    }
    const scenariosBlock = extractTableBlock(dramaBlock, 'scenarios');
    const scenarioStrings = scenariosBlock ? [...scenariosBlock.matchAll(/"([^"]+)"/g)] : [];
    if (scenarioStrings.length !== 6) {
      configErrors.push(`RANDOM_EVENT_CONFIG.scenarios expected 6 entries, got ${scenarioStrings.length}`);
    }
  }

  const mailBlock = extractTableBlock(configCode, 'VILLAGE_MAIL_CONFIG');
  if (mailBlock === null) {
    configErrors.push('Missing: VILLAGE_MAIL_CONFIG table');
  } else {
    const presetsBlock = extractTableBlock(mailBlock, 'presets');
    const presetCount = presetsBlock ? countTableEntries(presetsBlock) : 0;
    if (presetCount !== 6) {
      configErrors.push(`VILLAGE_MAIL_CONFIG.presets expected 6 entries, got ${presetCount}`);
    }
  }

  const secretV7Block = extractTableBlock(configCode, 'SECRET_V7_CONFIG');
  if (secretV7Block === null) {
    configErrors.push('Missing: SECRET_V7_CONFIG table');
  } else {
    if (!/\btotalMissions\s*=\s*26\b/.test(secretV7Block)) {
      configErrors.push('SECRET_V7_CONFIG.totalMissions expected 26');
    }
    if (!/\bmaxCluesActive\s*=\s*12\b/.test(secretV7Block)) {
      configErrors.push('SECRET_V7_CONFIG.maxCluesActive expected 12');
    }
  }
}
record(configErrors.length === 0, 'Config.luau Batch v7 invariants', configErrors);

// 5. Remotes.luau has 103+ remotes (85+ RF + 18+ RE, incl. 3 ActivityRundown remotes), and all 14 v7 remotes wired
const remotesCode = readCode('src/shared/Remotes.luau');
const allV7Remotes = [...BATCH_V7_RF, ...BATCH_V7_RE];
const remoteErrors = [];
let rfCount = 0;
let reCount = 0;

if (remotesCode === null) {
  remoteErrors.push('Missing: src/shared/Remotes.luau');
} else {
  const namesBlock = extractTableBlock(remotesCode, 'NAMES') || '';
  const ensureBody = extractFunctionBody(remotesCode, 'ensureAll') || '';
  const waitBody = extractFunctionBody(remotesCode, 'waitForAll') || '';

  rfCount = [...ensureBody.matchAll(/\bensureRemoteFunction\s*\(\s*folder\s*,\s*NAMES\.([A-Za-z0-9_]+)\s*\)/g)].length;
  reCount = [...ensureBody.matchAll(/\bensureRemoteEvent\s*\(\s*folder\s*,\s*NAMES\.([A-Za-z0-9_]+)\s*\)/g)].length;
  const totalCount = rfCount + reCount;

  if (rfCount < 83) remoteErrors.push(`Remotes.luau ensureAll() RF count expected >= 83, got ${rfCount}`);
  if (reCount < 17) remoteErrors.push(`Remotes.luau ensureAll() RE count expected >= 17, got ${reCount}`);
  if (totalCount < 100) remoteErrors.push(`Remotes.luau ensureAll() total expected >= 100, got ${totalCount}`);

  const nameEntries = [...namesBlock.matchAll(/\b([A-Za-z0-9_]+)\s*=\s*"([^"]+)"/g)];
  if (nameEntries.length !== totalCount) {
    remoteErrors.push(`Remotes.luau NAMES entry count (${nameEntries.length}) != ensureAll() (${totalCount})`);
  }

  for (const name of allV7Remotes) {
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

const serverCodeCombined = collectFiles(SERVER_DIR, '.luau')
  .map((f) => stripLuauComments(fs.readFileSync(f, 'utf8').replace(/^\uFEFF/, '')))
  .join('\n');
const clientFilesCode = collectFiles(CLIENT_DIR, '.luau').map((f) =>
  stripLuauComments(fs.readFileSync(f, 'utf8').replace(/^\uFEFF/, ''))
);
const clientCodeCombined = clientFilesCode.join('\n');

for (const name of BATCH_V7_RF) {
  if (!new RegExp(`\\bremotes\\.${name}\\.OnServerInvoke\\s*=`).test(serverCodeCombined)) {
    remoteErrors.push(`Server code missing OnServerInvoke handler for ${name}`);
  }
  if (!BATCH_V7_SERVER_ONLY_RF.has(name) && !new RegExp(`\\b${name}\\b`).test(clientCodeCombined)) {
    remoteErrors.push(`Client code does not reference remote ${name}`);
  }
}

for (const name of BATCH_V7_RE) {
  if (!new RegExp(`\\b${name}\\b`).test(serverCodeCombined)) {
    remoteErrors.push(`Server code does not reference event ${name}`);
  }
  const hasListener = clientFilesCode.some((src) => {
    if (new RegExp(`\\b${name}\\s*\\.\\s*OnClientEvent\\b`).test(src)) return true;
    const aliasMatch = new RegExp(`local\\s+([A-Za-z0-9_]+)\\s*=\\s*[A-Za-z0-9_.]+\\.${name}\\b`).exec(src);
    return aliasMatch
      ? new RegExp(`\\b${aliasMatch[1]}\\s*\\.\\s*OnClientEvent\\b`).test(src.slice(aliasMatch.index))
      : false;
  });
  if (!hasListener) {
    remoteErrors.push(`Client code missing ${name}.OnClientEvent listener`);
  }
}

const serverOnlyList = [...BATCH_V7_SERVER_ONLY_RF].join(', ');
record(
  remoteErrors.length === 0,
  `Remotes.luau has ${rfCount + reCount} remotes (${rfCount} RF + ${reCount} RE) and all ${allV7Remotes.length} v7 remotes wired (server-only RF: ${serverOnlyList})`,
  remoteErrors
);

// Load npc_families_v5.json for checks 6 & 7
let npcData = null;
const npcErrors = [];
const npcIds = new Set();

if (!fs.existsSync(path.join(ROOT_DIR, 'data/npcs/npc_families_v5.json'))) {
  npcErrors.push('Missing: data/npcs/npc_families_v5.json');
} else {
  npcData = readJson('data/npcs/npc_families_v5.json');
  const families = Array.isArray(npcData.families) ? npcData.families : [];
  const npcs = Array.isArray(npcData.npcs) ? npcData.npcs : [];

  if (families.length !== 15) {
    npcErrors.push(`Expected 15 families, got ${families.length}`);
  }
  if (npcs.length !== 54) {
    npcErrors.push(`Expected 54 NPCs, got ${npcs.length}`);
  }

  let giftCount = 0;
  let birthdayCount = 0;
  for (const npc of npcs) {
    if (npc && typeof npc.id === 'string' && npc.id.length > 0) {
      if (npcIds.has(npc.id)) npcErrors.push(`Duplicate NPC id "${npc.id}"`);
      npcIds.add(npc.id);
    } else {
      npcErrors.push('NPC missing valid string id');
    }

    if (npc && typeof npc.favoriteGiftId === 'string' && npc.favoriteGiftId.length > 0) {
      giftCount++;
    } else {
      npcErrors.push(`NPC "${npc && npc.id}" missing valid favoriteGiftId`);
    }

    const bd = npc && npc.birthdayDay;
    if (typeof bd === 'number' && Number.isInteger(bd) && bd >= 1 && bd <= 14) {
      birthdayCount++;
    } else {
      npcErrors.push(`NPC "${npc && npc.id}" birthdayDay must be integer in 1..14, got ${bd}`);
    }
  }

  if (giftCount !== 54) npcErrors.push(`Expected 54 favoriteGiftIds, got ${giftCount}`);
  if (birthdayCount !== 54) npcErrors.push(`Expected 54 birthdayDays in 1..14, got ${birthdayCount}`);
}

// 6. data/newspaper/templates_v7.json valid
const newsErrors = [];
let newsArticleCount = 0;
if (!fs.existsSync(path.join(ROOT_DIR, 'data/newspaper/templates_v7.json'))) {
  newsErrors.push('Missing: data/newspaper/templates_v7.json');
} else {
  const newsData = readJson('data/newspaper/templates_v7.json');
  if (newsData.schema_version !== 7) {
    newsErrors.push(`schema_version expected 7, got ${newsData.schema_version}`);
  }

  const articles = Array.isArray(newsData.articles) ? newsData.articles : [];
  newsArticleCount = articles.length;
  if (articles.length < 32) {
    newsErrors.push(`Expected >= 32 articles, got ${articles.length}`);
  }

  const seenIds = new Set();
  const seenClues = new Set();
  const seenCats = new Set();
  const allowedCats = new Set(NEWSPAPER_CATEGORIES);

  for (const art of articles) {
    if (!art || typeof art.id !== 'string' || art.id.length === 0) {
      newsErrors.push('Article missing valid id');
    } else if (seenIds.has(art.id)) {
      newsErrors.push(`Duplicate article id "${art.id}"`);
    } else {
      seenIds.add(art.id);
    }

    if (!art || !allowedCats.has(art.category)) {
      newsErrors.push(`Article "${art && art.id}" invalid category "${art && art.category}"`);
    } else {
      seenCats.add(art.category);
    }

    if (art && art.secretClueId !== null && art.secretClueId !== undefined) {
      if (typeof art.secretClueId !== 'string' || art.secretClueId.length === 0) {
        newsErrors.push(`Article "${art.id}" invalid secretClueId`);
      } else if (seenClues.has(art.secretClueId)) {
        newsErrors.push(`Duplicate secretClueId "${art.secretClueId}"`);
      } else {
        seenClues.add(art.secretClueId);
      }
    }

    if (art && npcIds.size > 0) {
      if (typeof art.relatedNpcId !== 'string' || !npcIds.has(art.relatedNpcId)) {
        newsErrors.push(`Article "${art.id}" invalid relatedNpcId "${art.relatedNpcId}"`);
      }
    }
  }

  for (const cat of NEWSPAPER_CATEGORIES) {
    if (!seenCats.has(cat)) newsErrors.push(`Missing articles for category "${cat}"`);
  }
}
record(
  newsErrors.length === 0,
  `data/newspaper/templates_v7.json valid (schema_version=7, ${newsArticleCount} articles, 4 categories)`,
  newsErrors
);

// 7. data/npcs/npc_families_v5.json valid
record(
  npcErrors.length === 0,
  'data/npcs/npc_families_v5.json valid (15 families, 54 NPCs, 54 gifts, 54 birthdays in 1..14)',
  npcErrors
);

// 8. data/quests/secret_missions_v5.json valid
const secretErrors = [];
let secretCount = 0;
let clueInspectCount = 0;
if (!fs.existsSync(path.join(ROOT_DIR, 'data/quests/secret_missions_v5.json'))) {
  secretErrors.push('Missing: data/quests/secret_missions_v5.json');
} else {
  const secretData = readJson('data/quests/secret_missions_v5.json');
  if (secretData.schema_version !== 7) {
    secretErrors.push(`schema_version expected 7, got ${secretData.schema_version}`);
  }

  const missions = Array.isArray(secretData.missions) ? secretData.missions : [];
  secretCount = missions.length;
  if (missions.length !== 26) {
    secretErrors.push(`Expected 26 missions, got ${missions.length}`);
  }

  const seenMissionIds = new Set();
  let hasMasterBadge = false;

  for (const m of missions) {
    if (!m || typeof m.id !== 'string' || m.id.length === 0) {
      secretErrors.push('Mission missing valid id');
    } else if (seenMissionIds.has(m.id)) {
      secretErrors.push(`Duplicate mission id "${m.id}"`);
    } else {
      seenMissionIds.add(m.id);
    }

    if (m && m.triggerType === 'clue_inspect') clueInspectCount++;
    if (m && m.badgeId === 'master_rahasia_26') hasMasterBadge = true;
  }

  if (clueInspectCount > 12) {
    secretErrors.push(`clue_inspect count must be <= 12, got ${clueInspectCount}`);
  }
  if (!hasMasterBadge) {
    secretErrors.push('Missing badgeId "master_rahasia_26" in secret missions');
  }
}
record(
  secretErrors.length === 0,
  `data/quests/secret_missions_v5.json valid (schema_version=7, ${secretCount}/26 missions, ${clueInspectCount}/12 clue_inspect, master_rahasia_26)`,
  secretErrors
);

// 9. Safety & UI markers
const safetyErrors = [];

const mailUiCode = readCode('src/client/VillageMailUI.luau');
if (mailUiCode === null) {
  safetyErrors.push('Missing: src/client/VillageMailUI.luau');
} else if (/\bTextBox\b/.test(mailUiCode)) {
  safetyErrors.push('VillageMailUI.luau must have 0 TextBox instances (preset-only safety)');
}

const mailSvcCode = readCode('src/server/Services/VillageMailService.luau');
if (mailSvcCode === null) {
  safetyErrors.push('Missing: src/server/Services/VillageMailService.luau');
} else if (!/\bPRESETS_BY_ID\b/.test(mailSvcCode)) {
  safetyErrors.push('VillageMailService.luau must enforce PRESETS_BY_ID whitelist');
}

for (const uiName of V7_UIS) {
  const rel = `src/client/${uiName}.luau`;
  const code = readCode(rel);
  if (code === null) {
    safetyErrors.push(`Missing: ${rel}`);
    continue;
  }
  if (!/\bgui\.Destroying\b/.test(code)) {
    safetyErrors.push(`${uiName}: missing gui.Destroying cleanup`);
  }
  if (!/\bRemoteInvokeHelper\b/.test(code)) {
    safetyErrors.push(`${uiName}: missing RemoteInvokeHelper usage`);
  }
  if (/:InvokeServer\s*\(/.test(code)) {
    safetyErrors.push(`${uiName}: contains raw :InvokeServer( call`);
  }
  const minSizes = [...code.matchAll(/\b[mM]inSize\s*=\s*Vector2\.new\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)/g)];
  if (minSizes.length === 0) {
    safetyErrors.push(`${uiName}: missing MinSize/minSize = Vector2.new(x, y)`);
  } else {
    for (const m of minSizes) {
      const y = Number(m[2]);
      if (!Number.isFinite(y) || y > 300) {
        safetyErrors.push(`${uiName}: MinSize Y must be <= 300, got ${m[2]}`);
      }
    }
  }
}

const dpsCode = readCode('src/server/Services/DataPersistenceService.luau');
if (dpsCode === null) {
  safetyErrors.push('Missing: src/server/Services/DataPersistenceService.luau');
} else {
  const maxSecretMatch = /\bMAX_SECRET_MISSIONS\s*=\s*(\d+)/.exec(dpsCode);
  const maxSecret = maxSecretMatch ? Number(maxSecretMatch[1]) : NaN;
  if (!Number.isFinite(maxSecret) || maxSecret < 26) {
    safetyErrors.push(`DataPersistenceService MAX_SECRET_MISSIONS must be >= 26, got ${maxSecretMatch ? maxSecretMatch[1] : 'missing'}`);
  }
  const maxAffMatch = /\bMAX_NPC_AFFINITY\s*=\s*(\d+)/.exec(dpsCode);
  const maxAff = maxAffMatch ? Number(maxAffMatch[1]) : NaN;
  if (!Number.isFinite(maxAff) || maxAff < 54) {
    safetyErrors.push(`DataPersistenceService MAX_NPC_AFFINITY must be >= 54, got ${maxAffMatch ? maxAffMatch[1] : 'missing'}`);
  }
}

const reportUiCode = readCode('src/client/ReportUIHelpers.luau');
if (reportUiCode === null) {
  safetyErrors.push('Missing: src/client/ReportUIHelpers.luau');
} else {
  const badgeBlock = extractTableBlock(reportUiCode, 'DEFAULT_EXPLORATION_BADGES') || '';
  const uiBadgeIds = [...badgeBlock.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map((m) => m[1]);
  if (uiBadgeIds.length < 26) {
    safetyErrors.push(`ReportUIHelpers.luau expected >= 26 badges, got ${uiBadgeIds.length}`);
  }
  const uiBadgeSet = new Set(uiBadgeIds);
  for (const id of V7_BADGE_IDS) {
    if (!uiBadgeSet.has(id)) safetyErrors.push(`ReportUIHelpers.luau missing v7 badge "${id}"`);
  }
}

const reportSvcCode = readCode('src/server/Services/ReportService.luau');
if (reportSvcCode === null) {
  safetyErrors.push('Missing: src/server/Services/ReportService.luau');
} else {
  const fnBody = extractFunctionBody(reportSvcCode, 'getExplorationBadges') || '';
  const svcBadgeIds = [...fnBody.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map((m) => m[1]);
  if (svcBadgeIds.length < 26) {
    safetyErrors.push(`ReportService.luau expected >= 26 badges, got ${svcBadgeIds.length}`);
  }
  const svcBadgeSet = new Set(svcBadgeIds);
  for (const id of V7_BADGE_IDS) {
    if (!svcBadgeSet.has(id)) safetyErrors.push(`ReportService.luau missing v7 badge "${id}"`);
  }
}

record(
  safetyErrors.length === 0,
  'Safety & UI markers (preset-only mail, 4 v7 UIs, DataPersistence bounds, >=26 badges)',
  safetyErrors
);

console.log('=== Batch v7 Verification Summary ===');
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
