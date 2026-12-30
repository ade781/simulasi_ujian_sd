#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');
const DATA_DIR = path.join(ROOT_DIR, 'data');

const BATCH_V4_FILES = [
  // Server services (17)
  'src/server/Services/DataPersistenceService.luau',
  'src/server/Services/ProgressionService.luau',
  'src/server/Services/CosmeticCatalogService.luau',
  'src/server/Services/DuelService.luau',
  'src/server/Services/DuelQuestionProvider.luau',
  'src/server/Services/DuelMatchmakingService.luau',
  'src/server/Services/TournamentService.luau',
  'src/server/Services/WeeklyLeaderboardService.luau',
  'src/server/Services/SocialInviteService.luau',
  'src/server/Services/QuestService.luau',
  'src/server/Services/StoryArcService.luau',
  'src/server/Services/DialogService.luau',
  'src/server/Services/TextChatCommandService.luau',
  'src/server/Services/InteractiveHighlightService.luau',
  'src/server/Services/LockerService.luau',
  'src/server/Services/AccessoryVisualService.luau',
  'src/server/Services/AdaptivePracticeService.luau',
  // MapBuilders (2)
  'src/server/MapBuilder/TournamentBoardBuilder.luau',
  'src/server/MapBuilder/LockerRoomBuilder.luau',
  // Client UIs (6)
  'src/client/DuelUI.luau',
  'src/client/TournamentUI.luau',
  'src/client/QuestTrackerUI.luau',
  'src/client/DialogUI.luau',
  'src/client/LockerUI.luau',
  'src/client/AdaptivePracticeUI.luau',
  // Data (4)
  'data/quests/quests_v4.json',
  'data/dialogs/dialogs_v4.json',
  'data/books/ensiklopedia_bantul_dan_sd.json',
  'data/books/tips_ujian_dan_trik_belajar.json',
  // Tools (7)
  'tools/audit_economy_v4.py',
  'tools/check_duel_logic.js',
  'tools/validate_quests.py',
  'tools/validate_dialogs.py',
  'tools/enrich_questions_v4.py',
  'tools/audit_security_v4.py',
  'tools/audit_performance_v4.py',
];

const FORBIDDEN_PATTERNS = [
  { label: 'MemoryStoreService', regex: /\bMemoryStoreService\b/g },
  { label: 'MessagingService', regex: /\bMessagingService\b/g },
  { label: 'MarketplaceService', regex: /\bMarketplaceService\b/g },
  { label: 'Enum.Material.Rubber', regex: /\bEnum\.Material\.Rubber\b/g },
  { label: 'Enum.Material.CorrugatedMetal', regex: /\bEnum\.Material\.CorrugatedMetal\b/g },
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g },
  { label: 'while true', regex: /\bwhile\s+true\b/g },
  { label: 'hardcoded 3.57', regex: /\b3\.57\b/g },
];

const BATCH_V4_SERVER_RF = [
  'GetProfileV2',
  'BuyCosmetic',
  'EquipCosmetic',
  'ClaimDailyLogin',
  'DuelInvite',
  'DuelRespond',
  'DuelJoinQueue',
  'DuelLeaveQueue',
  'DuelSubmitAnswer',
  'TournamentJoin',
  'TournamentSubmitAnswer',
  'TournamentGetState',
  'GetWeeklyLeaderboard',
  'GetQuests',
  'ClaimQuestReward',
  'GetStoryState',
  'DialogStart',
  'DialogChoose',
  'GetLockerState',
  'SaveLockerConfig',
  'SaveUniformPreset',
  'AdaptiveStartSession',
  'AdaptiveSubmitAnswer',
  'AdaptiveGetStats',
];

const BATCH_V4_SERVER_RE_CS = ['RecordSocialInvite'];

const BATCH_V4_SERVER_RE_SC = [
  { remote: 'DuelStateChanged', service: 'DuelService' },
  { remote: 'TournamentStateChanged', service: 'TournamentService' },
  { remote: 'QuestUpdated', service: 'QuestService' },
];

const VALID_DIFFICULTIES = new Set(['easy', 'medium', 'hard']);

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

// Replace Luau comments with spaces while keeping newlines and string literals intact.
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

    // Quoted string literal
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

    // Comment (-- or --[=[ ... ]=])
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

    // Long string literal [=[ ... ]=]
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
      if (depth === 0) {
        return code.slice(openBrace + 1, i);
      }
    }
  }
  return null;
}

function countTableIds(code, keyName) {
  const block = extractTableBlock(code, keyName);
  if (block === null) return null;
  const matches = block.match(/\bid\s*=\s*"[^"]+"/g);
  return matches ? matches.length : 0;
}

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, ''));
}

function readCode(rel) {
  const full = path.join(ROOT_DIR, rel);
  if (!fs.existsSync(full)) return null;
  return stripLuauComments(fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, ''));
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

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

// 1. All Batch v4 files exist
const missingFiles = BATCH_V4_FILES.filter((f) => !fs.existsSync(path.join(ROOT_DIR, f)));
record(
  missingFiles.length === 0,
  `Batch v4 files exist (${BATCH_V4_FILES.length - missingFiles.length}/${BATCH_V4_FILES.length})`,
  missingFiles.map((f) => `Missing: ${f}`)
);

// 2. 100% --!strict, LF-only (no CRLF), and zero forbidden tokens across src/**/*.luau
const allLuauFiles = collectFiles(SRC_DIR, '.luau').sort();
const nonStrictFiles = [];
const crlfFiles = [];
const forbiddenHits = [];

for (const filePath of allLuauFiles) {
  const raw = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '');
  const rel = relPath(filePath);
  const firstLine = raw.split(/\r?\n/, 1)[0].trim();

  if (firstLine !== '--!strict') {
    nonStrictFiles.push(`${rel}:1 (got "${firstLine}")`);
  }
  if (raw.includes('\r\n')) {
    crlfFiles.push(`${rel} contains CRLF line endings`);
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
  nonStrictFiles.length === 0 && crlfFiles.length === 0,
  `All src/**/*.luau start with --!strict and use LF endings (${allLuauFiles.length} files)`,
  [...nonStrictFiles, ...crlfFiles]
);

record(
  forbiddenHits.length === 0,
  `Zero forbidden tokens (cross-server, Marketplace, Rubber, CorrugatedMetal, BlurEffect, while true, 3.57) across ${allLuauFiles.length} files`,
  forbiddenHits
);

// 3. Config.luau invariants
const configCode = readCode('src/shared/Config.luau');
if (configCode === null) {
  record(false, 'Config.luau Batch v4 invariants', ['Missing: src/shared/Config.luau']);
} else {
  const configErrors = [];
  const scalarChecks = [
    ['TOKO_SATI_UNDER_CONSTRUCTION = true', /\bTOKO_SATI_UNDER_CONSTRUCTION\s*=\s*true\b/],
    ['CROSS_SERVER_APIS_ENABLED = false', /\bCROSS_SERVER_APIS_ENABLED\s*=\s*false\b/],
    ['LIVE_ROBUX_ENABLED = false', /\bLIVE_ROBUX_ENABLED\s*=\s*false\b/],
    ['STUDS_PER_METER = 4.25', /\bSTUDS_PER_METER\s*=\s*4\.25\b/],
  ];
  for (const [desc, re] of scalarChecks) {
    if (!re.test(configCode)) configErrors.push(`Expected ${desc}`);
  }

  const cosmeticCount = countTableIds(configCode, 'COSMETIC_CATALOG');
  if (cosmeticCount === null || cosmeticCount < 15) {
    configErrors.push(
      `Expected >= 15 cosmetics in COSMETIC_CATALOG, found ${cosmeticCount === null ? 'missing table' : cosmeticCount}`
    );
  }

  const monetizationBlock = extractTableBlock(configCode, 'MONETIZATION_PLACEHOLDERS');
  if (monetizationBlock === null || !/\benabled\s*=\s*false\b/.test(monetizationBlock)) {
    configErrors.push('Expected MONETIZATION_PLACEHOLDERS to have enabled = false');
  }

  record(
    configErrors.length === 0,
    `Config.luau Batch v4 invariants (${cosmeticCount ?? 0} cosmetics, flags disabled, STUDS_PER_METER = 4.25)`,
    configErrors
  );
}

// 4. All 28 Batch v4 remotes exist in Remotes.luau and are wired server-side in init.server.luau
const remotesCode = readCode('src/shared/Remotes.luau');
const serverCode = readCode('src/server/init.server.luau');
const allV4Remotes = [
  ...BATCH_V4_SERVER_RF,
  ...BATCH_V4_SERVER_RE_CS,
  ...BATCH_V4_SERVER_RE_SC.map((e) => e.remote),
];
const remoteErrors = [];

if (remotesCode === null) {
  remoteErrors.push('Missing: src/shared/Remotes.luau');
} else {
  const namesBlock = extractTableBlock(remotesCode, 'NAMES') || '';
  const ensureBody = extractFunctionBody(remotesCode, 'ensureAll') || '';
  const waitBody = extractFunctionBody(remotesCode, 'waitForAll') || '';

  for (const name of allV4Remotes) {
    const defRe = new RegExp(`\\b${name}\\s*=\\s*"${name}"`);
    const refRe = new RegExp(`NAMES\\.${name}\\b`);
    if (!defRe.test(namesBlock)) remoteErrors.push(`Remotes.luau NAMES missing ${name}`);
    if (!refRe.test(ensureBody)) remoteErrors.push(`Remotes.luau ensureAll() missing ${name}`);
    if (!refRe.test(waitBody)) remoteErrors.push(`Remotes.luau waitForAll() missing ${name}`);
  }
}

if (serverCode === null) {
  remoteErrors.push('Missing: src/server/init.server.luau');
} else {
  for (const name of BATCH_V4_SERVER_RF) {
    const handlerRe = new RegExp(`\\bremotes\\.${name}\\.OnServerInvoke\\s*=`);
    if (!handlerRe.test(serverCode)) {
      remoteErrors.push(`init.server.luau missing OnServerInvoke handler for ${name}`);
    }
  }
  for (const name of BATCH_V4_SERVER_RE_CS) {
    const handlerRe = new RegExp(`\\bremotes\\.${name}\\.OnServerEvent:Connect\\(`);
    if (!handlerRe.test(serverCode)) {
      remoteErrors.push(`init.server.luau missing OnServerEvent handler for ${name}`);
    }
  }
  for (const { remote, service } of BATCH_V4_SERVER_RE_SC) {
    const startRe = new RegExp(`startOptionalService\\(\\s*"${service}"\\s*,\\s*remotes\\b`);
    if (!startRe.test(serverCode)) {
      remoteErrors.push(`init.server.luau does not pass remotes to ${service} (for ${remote})`);
    }
    const svcCode = readCode(`src/server/Services/${service}.luau`);
    if (svcCode === null || !new RegExp(`\\b${remote}\\b`).test(svcCode)) {
      remoteErrors.push(`${service}.luau does not reference S->C event ${remote}`);
    }
  }
}

record(
  remoteErrors.length === 0,
  `All ${allV4Remotes.length} Batch v4 remotes defined & wired (25 handlers + 3 S->C events)`,
  remoteErrors
);

// 5. Anti-double-claim & safety markers
const safetyErrors = [];

const questSvcCode = readCode('src/server/Services/QuestService.luau');
if (questSvcCode === null) {
  safetyErrors.push('Missing: src/server/Services/QuestService.luau');
} else {
  const claimBody = extractFunctionBody(questSvcCode, 'claimReward');
  if (claimBody === null) {
    safetyErrors.push('QuestService.luau missing claimReward()');
  } else {
    const claimedIdx = claimBody.search(/\.claimed\s*=\s*true\b/);
    const grantIdx = claimBody.search(/\bgrantQuestRewards\s*\(/);
    if (claimedIdx === -1) {
      safetyErrors.push('QuestService.claimReward() does not set claimed = true');
    } else if (grantIdx === -1) {
      safetyErrors.push('QuestService.claimReward() does not call grantQuestRewards()');
    } else if (claimedIdx > grantIdx) {
      safetyErrors.push('QuestService.claimReward() calls grantQuestRewards() before setting claimed = true');
    }
    if (!/\bupdateStoredData\s*\(/.test(claimBody)) {
      safetyErrors.push('QuestService.claimReward() does not persist claim via updateStoredData()');
    }
  }
}

const dialogSvcCode = readCode('src/server/Services/DialogService.luau');
if (dialogSvcCode === null) {
  safetyErrors.push('Missing: src/server/Services/DialogService.luau');
} else {
  const tryClaimBody = extractFunctionBody(dialogSvcCode, 'tryClaimTriviaKey');
  const chooseBody = extractFunctionBody(dialogSvcCode, 'chooseOption');
  if (tryClaimBody === null || !/\.claimedTrivia\[[^\]]+\]\s*=\s*true\b/.test(tryClaimBody)) {
    safetyErrors.push('DialogService.luau tryClaimTriviaKey() does not mark claimedTrivia[...] = true');
  }
  if (chooseBody === null) {
    safetyErrors.push('DialogService.luau missing chooseOption()');
  } else {
    const claimCallIdx = chooseBody.search(/\btryClaimTriviaKey\s*\(/);
    const grantCallIdx = chooseBody.search(/\bgrantTriviaReward\s*\(/);
    if (claimCallIdx === -1 || grantCallIdx === -1 || claimCallIdx > grantCallIdx) {
      safetyErrors.push('DialogService.chooseOption() must call tryClaimTriviaKey() before grantTriviaReward()');
    }
  }
}

const lbSvcCode = readCode('src/server/Services/WeeklyLeaderboardService.luau');
if (lbSvcCode === null || !/\bGetOrderedDataStore\b/.test(lbSvcCode)) {
  safetyErrors.push('WeeklyLeaderboardService.luau must use GetOrderedDataStore');
}

const hlSvcCode = readCode('src/server/Services/InteractiveHighlightService.luau');
if (hlSvcCode === null || !/\bCollectionService\b/.test(hlSvcCode)) {
  safetyErrors.push('InteractiveHighlightService.luau must use CollectionService');
}

const clientCode = readCode('src/client/init.client.luau');
if (clientCode === null) {
  safetyErrors.push('Missing: src/client/init.client.luau');
} else {
  if (!/\(\s*\([^)]*\)\.init\s*,\s*remotes\s*,\s*v4UiOptions\s*\)/.test(clientCode) && !/\.init\s*\(\s*remotes\s*,\s*v4UiOptions\s*\)/.test(clientCode)) {
    safetyErrors.push('init.client.luau does not pass (remotes, v4UiOptions) to v4 UI init');
  }
  const poolMatch = clientCode.match(/\bMAX_POOLED_HIGHLIGHTS\s*=\s*(\d+)\b/);
  if (!poolMatch) {
    safetyErrors.push('init.client.luau missing MAX_POOLED_HIGHLIGHTS constant');
  } else if (Number(poolMatch[1]) > 2) {
    safetyErrors.push(`init.client.luau pools ${poolMatch[1]} Highlights (must be <= 2)`);
  }
  const hlNewCount = (clientCode.match(/Instance\.new\s*\(\s*["']Highlight["']\s*\)/g) || []).length;
  if (hlNewCount !== 1) {
    safetyErrors.push(`Expected 1 pooled Instance.new("Highlight") call in init.client.luau, found ${hlNewCount}`);
  }
}

record(
  safetyErrors.length === 0,
  'Anti-double-claim & safety markers (QuestService, DialogService, WeeklyLeaderboard, Highlight pool <= 2)',
  safetyErrors
);

// 6. Data check: quests_v4.json
const questsPath = path.join(DATA_DIR, 'quests', 'quests_v4.json');
if (!fs.existsSync(questsPath)) {
  record(false, 'data/quests/quests_v4.json validation', ['Missing file']);
} else {
  const questErrors = [];
  const data = readJson(questsPath);
  const quests = Array.isArray(data) ? data : Array.isArray(data.quests) ? data.quests : [];
  const counts = { daily: 0, weekly: 0, story: 0 };
  const byId = new Map();

  for (const q of quests) {
    if (!q || typeof q.id !== 'string' || !q.id) {
      questErrors.push('Quest entry missing valid id');
      continue;
    }
    if (byId.has(q.id)) questErrors.push(`Duplicate quest id: ${q.id}`);
    byId.set(q.id, q);
    if (Object.prototype.hasOwnProperty.call(counts, q.kind)) counts[q.kind]++;
  }

  if (quests.length < 30) questErrors.push(`Expected >= 30 quests, got ${quests.length}`);
  if (counts.daily < 12) questErrors.push(`Expected >= 12 daily quests, got ${counts.daily}`);
  if (counts.weekly < 6) questErrors.push(`Expected >= 6 weekly quests, got ${counts.weekly}`);
  if (counts.story < 12) questErrors.push(`Expected >= 12 story quests, got ${counts.story}`);

  // Missing prerequisite check + cycle detection (3-color DFS)
  const color = new Map(); // 0=unvisited, 1=visiting, 2=done
  let cycles = 0;
  function dfs(id, trail) {
    color.set(id, 1);
    const q = byId.get(id);
    const prereqs = q && Array.isArray(q.prerequisiteIds) ? q.prerequisiteIds : [];
    for (const pid of prereqs) {
      if (!byId.has(pid)) {
        questErrors.push(`Quest "${id}" references missing prerequisite "${pid}"`);
        continue;
      }
      const c = color.get(pid) || 0;
      if (c === 1) {
        cycles++;
        questErrors.push(`Cycle detected: ${[...trail, id, pid].join(' -> ')}`);
      } else if (c === 0) {
        dfs(pid, [...trail, id]);
      }
    }
    color.set(id, 2);
  }
  for (const id of byId.keys()) {
    if ((color.get(id) || 0) === 0) dfs(id, []);
  }

  record(
    questErrors.length === 0,
    `quests_v4.json valid DAG (${quests.length} quests: ${counts.daily} daily, ${counts.weekly} weekly, ${counts.story} story, ${cycles} cycles)`,
    questErrors
  );
}

// 7. Data check: dialogs_v4.json
const dialogsPath = path.join(DATA_DIR, 'dialogs', 'dialogs_v4.json');
if (!fs.existsSync(dialogsPath)) {
  record(false, 'data/dialogs/dialogs_v4.json validation', ['Missing file']);
} else {
  const dialogErrors = [];
  const data = readJson(dialogsPath);
  const startNodes = data.start_nodes && typeof data.start_nodes === 'object' ? data.start_nodes : {};
  const nodes = Array.isArray(data.nodes) ? data.nodes : [];
  const nodeById = new Map();
  const npcs = new Set();

  for (const node of nodes) {
    if (!node || typeof node.id !== 'string' || !node.id) {
      dialogErrors.push('Dialog node missing valid id');
      continue;
    }
    if (nodeById.has(node.id)) dialogErrors.push(`Duplicate node id: ${node.id}`);
    nodeById.set(node.id, node);
    if (typeof node.npcId === 'string' && node.npcId) npcs.add(node.npcId);
  }

  if (npcs.size < 10) {
    dialogErrors.push(`Expected >= 10 NPCs in dialogs_v4.json, got ${npcs.size}`);
  }

  let brokenLinks = 0;
  for (const node of nodes) {
    const choices = Array.isArray(node.choices) ? node.choices : [];
    for (const ch of choices) {
      if (ch && ch.nextNodeId !== undefined && ch.nextNodeId !== null) {
        if (!nodeById.has(ch.nextNodeId)) {
          brokenLinks++;
          dialogErrors.push(`Node "${node.id}" choice "${ch.id}" has broken nextNodeId "${ch.nextNodeId}"`);
        }
      }
    }
  }

  // BFS from start_nodes to detect orphan nodes
  const visited = new Set();
  const queue = [];
  for (const [npcId, startId] of Object.entries(startNodes)) {
    if (!nodeById.has(startId)) {
      dialogErrors.push(`start_nodes["${npcId}"] points to missing node "${startId}"`);
      continue;
    }
    if (!visited.has(startId)) {
      visited.add(startId);
      queue.push(startId);
    }
  }
  while (queue.length > 0) {
    const currId = queue.shift();
    const curr = nodeById.get(currId);
    const choices = curr && Array.isArray(curr.choices) ? curr.choices : [];
    for (const ch of choices) {
      const nextId = ch && ch.nextNodeId;
      if (nextId && nodeById.has(nextId) && !visited.has(nextId)) {
        visited.add(nextId);
        queue.push(nextId);
      }
    }
  }

  const orphans = [...nodeById.keys()].filter((id) => !visited.has(id));
  for (const oid of orphans) {
    dialogErrors.push(`Orphan dialog node (unreachable from start_nodes): "${oid}"`);
  }

  record(
    dialogErrors.length === 0,
    `dialogs_v4.json valid (${npcs.size} NPCs, ${nodes.length} nodes, ${brokenLinks} broken links, ${orphans.length} orphans)`,
    dialogErrors
  );
}

// 8. Data check: new books JSON files
const bookFiles = [
  'data/books/ensiklopedia_bantul_dan_sd.json',
  'data/books/tips_ujian_dan_trik_belajar.json',
];
const bookErrors = [];
const seenBookIds = new Set();
let totalNewBooks = 0;

for (const bf of bookFiles) {
  const full = path.join(ROOT_DIR, bf);
  if (!fs.existsSync(full)) {
    bookErrors.push(`Missing: ${bf}`);
    continue;
  }
  const data = readJson(full);
  const books = Array.isArray(data) ? data : Array.isArray(data.books) ? data.books : [];
  totalNewBooks += books.length;
  for (const b of books) {
    if (!b || typeof b.id !== 'string' || !b.id) {
      bookErrors.push(`${bf}: book missing id`);
      continue;
    }
    if (seenBookIds.has(b.id)) bookErrors.push(`${bf}: duplicate book id "${b.id}"`);
    seenBookIds.add(b.id);
  }
}
if (totalNewBooks < 12) {
  bookErrors.push(`Expected >= 12 new books across v4 book files, got ${totalNewBooks}`);
}
record(
  bookErrors.length === 0,
  `Batch v4 books valid (${totalNewBooks} new books across ${bookFiles.length} files)`,
  bookErrors
);

// 9. Data check: data/questions/ (159 files, 4128 questions, valid difficulty, explanation >= 30 chars)
const questionsDir = path.join(DATA_DIR, 'questions');
const qFiles = fs.existsSync(questionsDir) ? collectFiles(questionsDir, '.json').sort() : [];
const questionErrors = [];
let totalQuestions = 0;
let badDifficulty = 0;
let shortExplanation = 0;

for (const filePath of qFiles) {
  const rel = relPath(filePath);
  const data = readJson(filePath);
  const questions = Array.isArray(data.questions) ? data.questions : [];
  for (const q of questions) {
    totalQuestions++;
    const diff = typeof q.difficulty === 'string' ? q.difficulty.trim().toLowerCase() : '';
    if (!VALID_DIFFICULTIES.has(diff)) {
      badDifficulty++;
      if (questionErrors.length < 20) {
        questionErrors.push(`${rel} [${q.id || '?'}]: invalid/missing difficulty "${q.difficulty}"`);
      }
    }
    const exp = typeof q.explanation === 'string' ? q.explanation.trim() : '';
    if (exp.length < 30) {
      shortExplanation++;
      if (questionErrors.length < 20) {
        questionErrors.push(`${rel} [${q.id || '?'}]: explanation too short (${exp.length} chars)`);
      }
    }
  }
}

if (qFiles.length !== 159) {
  questionErrors.unshift(`Expected 159 question files, found ${qFiles.length}`);
}
if (totalQuestions !== 4128) {
  questionErrors.unshift(`Expected 4128 questions, found ${totalQuestions}`);
}
if (badDifficulty > 0) {
  questionErrors.unshift(`Total missing/invalid difficulty: ${badDifficulty}`);
}
if (shortExplanation > 0) {
  questionErrors.unshift(`Total explanations < 30 chars: ${shortExplanation}`);
}

record(
  qFiles.length === 159 && totalQuestions === 4128 && badDifficulty === 0 && shortExplanation === 0,
  `data/questions/ valid (${qFiles.length} files, ${totalQuestions} questions, ${badDifficulty} bad difficulty, ${shortExplanation} short explanations)`,
  questionErrors
);

// Print PASS/FAIL summary
console.log('=== Batch v4 Verification Summary ===');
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
