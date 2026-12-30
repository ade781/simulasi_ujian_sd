#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');

const V6_BUILDERS = [
  'VillageHallBuilder',
  'PlaygroundBuilder',
  'BigRiceFieldBuilder',
  'SchoolGardenBuilder',
  'ExpansionRoadsV6',
  'KoperasiBoothBuilder',
];

const V6_SERVICES = [
  'FarmService',
  'FarmVisualService',
  'KoperasiService',
  'KitchenService',
  'DeliveryService',
  'PlaygroundService',
];

const V6_UIS = [
  'FarmUI',
  'KoperasiUI',
  'KitchenUI',
  'DeliveryUI',
  'PlaygroundUI',
];

const BATCH_V6_FILES = [
  ...V6_BUILDERS.map((name) => `src/server/MapBuilder/${name}.luau`),
  ...V6_SERVICES.map((name) => `src/server/Services/${name}.luau`),
  ...V6_UIS.map((name) => `src/client/${name}.luau`),
  'data/economy/v6_economy_data.json',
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

const BATCH_V6_RF = [
  'FarmGetState',
  'FarmPlant',
  'FarmWater',
  'FarmHarvest',
  'FarmSell',
  'KoperasiGetCatalog',
  'KoperasiBuy',
  'KoperasiEquip',
  'KitchenGetRecipes',
  'KitchenCook',
  'KitchenEatOrSell',
  'DeliveryGetJob',
  'DeliveryAccept',
  'DeliveryComplete',
  'DeliveryCancel',
  'VillageHallGetInfo',
  'PlaygroundAction',
];

const BATCH_V6_RE = ['DeliveryUpdated'];

const V6_BADGE_IDS = [
  'petani_cimpon',
  'koki_bantul',
  'kurir_teladan',
  'kolektor_koperasi',
  'atlet_taman',
];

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

// 1. All Batch v6 files exist
const missingFiles = BATCH_V6_FILES.filter((f) => !fs.existsSync(path.join(ROOT_DIR, f)));
record(
  missingFiles.length === 0,
  `Batch v6 files exist (${BATCH_V6_FILES.length - missingFiles.length}/${BATCH_V6_FILES.length})`,
  missingFiles.map((f) => `Missing: ${f}`)
);

// 2. default.project.json maps EconomyV6Data
const projErrors = [];
if (fs.existsSync(path.join(ROOT_DIR, 'default.project.json'))) {
  const proj = readJson('default.project.json');
  const ss = proj && proj.tree && proj.tree.ServerStorage ? proj.tree.ServerStorage : {};
  const actualPath = ss.EconomyV6Data && ss.EconomyV6Data.$path;
  if (actualPath !== 'data/economy') {
    projErrors.push(`ServerStorage.EconomyV6Data.$path expected "data/economy", got "${actualPath}"`);
  }
} else {
  projErrors.push('Missing: default.project.json');
}
record(projErrors.length === 0, 'default.project.json maps EconomyV6Data -> data/economy', projErrors);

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

// 4. Config.luau Batch v6 invariants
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
    ['MAX_ACTIVE_NPC_RIGS = 18', /\bMAX_ACTIVE_NPC_RIGS\s*=\s*18\b/],
  ];
  for (const [desc, re] of checks) {
    if (!re.test(configCode)) configErrors.push(`Expected ${desc}`);
  }
  const boundsBlock = extractTableBlock(configCode, 'EXPANSION_BOUNDS_M');
  if (boundsBlock === null) {
    configErrors.push('Missing: EXPANSION_BOUNDS_M table');
  } else {
    const xMaxMatch = /\bxMax\s*=\s*(-?\d+(?:\.\d+)?)/.exec(boundsBlock);
    const zMaxMatch = /\bzMax\s*=\s*(-?\d+(?:\.\d+)?)/.exec(boundsBlock);
    const xMax = xMaxMatch ? Number(xMaxMatch[1]) : NaN;
    const zMax = zMaxMatch ? Number(zMaxMatch[1]) : NaN;
    if (xMax !== 178) {
      configErrors.push(`EXPANSION_BOUNDS_M.xMax expected 178, got "${xMaxMatch ? xMaxMatch[1] : 'missing'}"`);
    }
    if (zMax !== 156) {
      configErrors.push(`EXPANSION_BOUNDS_M.zMax expected 156, got "${zMaxMatch ? zMaxMatch[1] : 'missing'}"`);
    }
  }
}
record(configErrors.length === 0, 'Config.luau Batch v6 invariants', configErrors);

// 5. All 18 Batch v6 remotes defined in Remotes.luau & wired server/client-side
const remotesCode = readCode('src/shared/Remotes.luau');
const serverCode = readCode('src/server/init.server.luau');
const deliverySvcCode = readCode('src/server/Services/DeliveryService.luau');
const deliveryUiCode = readCode('src/client/DeliveryUI.luau');
const allV6Remotes = [...BATCH_V6_RF, ...BATCH_V6_RE];
const remoteErrors = [];

if (remotesCode === null) {
  remoteErrors.push('Missing: src/shared/Remotes.luau');
} else {
  const namesBlock = extractTableBlock(remotesCode, 'NAMES') || '';
  const ensureBody = extractFunctionBody(remotesCode, 'ensureAll') || '';
  const waitBody = extractFunctionBody(remotesCode, 'waitForAll') || '';
  for (const name of allV6Remotes) {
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
  for (const name of BATCH_V6_RF) {
    if (!new RegExp(`\\bremotes\\.${name}\\.OnServerInvoke\\s*=`).test(serverCode)) {
      remoteErrors.push(`init.server.luau missing OnServerInvoke handler for ${name}`);
    }
  }
  const deliveryStartRe = /startOptionalService\(\s*"DeliveryService"\s*,\s*\{[^}]*remotes\s*=\s*remotes/s;
  if (!deliveryStartRe.test(serverCode)) {
    remoteErrors.push('init.server.luau does not pass remotes to DeliveryService (for DeliveryUpdated)');
  }
}

if (deliverySvcCode === null) {
  remoteErrors.push('Missing: src/server/Services/DeliveryService.luau');
} else {
  const refsEvent = /\bDeliveryUpdated\b/.test(deliverySvcCode);
  const firesClient = /\bFireClient\b/.test(deliverySvcCode);
  if (!refsEvent || !firesClient) {
    remoteErrors.push('DeliveryService.luau must reference DeliveryUpdated and call FireClient');
  }
}

if (deliveryUiCode === null) {
  remoteErrors.push('Missing: src/client/DeliveryUI.luau');
} else if (!/\bDeliveryUpdated\s*\.\s*OnClientEvent\b/.test(deliveryUiCode)) {
  remoteErrors.push('DeliveryUI.luau missing DeliveryUpdated.OnClientEvent listener');
}

record(
  remoteErrors.length === 0,
  `All ${allV6Remotes.length} Batch v6 remotes defined & wired (${BATCH_V6_RF.length} RF + ${BATCH_V6_RE.length} RE DeliveryUpdated)`,
  remoteErrors
);

// 6. All 5 new v6 UIs: minSize Y <= 300, gui.Destroying cleanup, 0 raw InvokeServer, 0 BlurEffect
const uiErrors = [];
for (const uiName of V6_UIS) {
  const rel = `src/client/${uiName}.luau`;
  const code = readCode(rel);
  if (code === null) {
    uiErrors.push(`Missing: ${rel}`);
    continue;
  }
  const minSizeRe = /\bminSize\s*=\s*Vector2\.new\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)/g;
  const minSizes = [...code.matchAll(minSizeRe)];
  if (minSizes.length === 0) {
    uiErrors.push(`${uiName}: missing minSize = Vector2.new(x, y)`);
  } else {
    for (const m of minSizes) {
      const y = Number(m[2]);
      if (!Number.isFinite(y) || y > 300) {
        uiErrors.push(`${uiName}: minSize Y must be <= 300, got ${m[2]}`);
      }
    }
  }
  if (!/\bgui\.Destroying\s*:\s*Connect\s*\(/.test(code)) {
    uiErrors.push(`${uiName}: missing gui.Destroying:Connect(...) cleanup`);
  }
  if (/\bInvokeServer\b/.test(code)) {
    uiErrors.push(`${uiName}: contains raw InvokeServer call`);
  }
  if (/\bBlurEffect\b/.test(code)) {
    uiErrors.push(`${uiName}: contains forbidden BlurEffect`);
  }
}
record(
  uiErrors.length === 0,
  `All ${V6_UIS.length} v6 UIs valid (minSize Y<=300, gui.Destroying, 0 InvokeServer, 0 BlurEffect)`,
  uiErrors
);

// 7. ReportUIHelpers.luau has >= 21 badges (incl. 5 v6)
const reportCode = readCode('src/client/ReportUIHelpers.luau');
const badgeErrors = [];
let badgeCount = 0;
if (reportCode === null) {
  badgeErrors.push('Missing: src/client/ReportUIHelpers.luau');
} else {
  const badgeBlock = extractTableBlock(reportCode, 'DEFAULT_EXPLORATION_BADGES') || '';
  const ids = [...badgeBlock.matchAll(/\bid\s*=\s*"([^"]+)"/g)].map((m) => m[1]);
  badgeCount = ids.length;
  if (badgeCount < 21) {
    badgeErrors.push(`Expected >= 21 badges in DEFAULT_EXPLORATION_BADGES, got ${badgeCount}`);
  }
  const idSet = new Set(ids);
  for (const v6Id of V6_BADGE_IDS) {
    if (!idSet.has(v6Id)) {
      badgeErrors.push(`Missing v6 badge id "${v6Id}"`);
    }
  }
}
record(
  badgeErrors.length === 0,
  `ReportUIHelpers.luau has ${badgeCount} badges (>= 21, incl. 5 v6 badges)`,
  badgeErrors
);

// 8. All 6 new MapBuilders registered in src/server/MapBuilder/init.luau
const mapInitCode = readCode('src/server/MapBuilder/init.luau');
const builderErrors = [];
if (mapInitCode === null) {
  builderErrors.push('Missing: src/server/MapBuilder/init.luau');
} else {
  for (const name of V6_BUILDERS) {
    const registered =
      new RegExp(`runOptionalModule\\([^,]+,\\s*"${name}"`).test(mapInitCode) ||
      new RegExp(`require\\(script\\.${name}\\)`).test(mapInitCode);
    if (!registered) {
      builderErrors.push(`MapBuilder/init.luau does not register ${name}`);
    }
  }
}
record(
  builderErrors.length === 0,
  `All ${V6_BUILDERS.length} new MapBuilders registered in src/server/MapBuilder/init.luau`,
  builderErrors
);

console.log('=== Batch v6 Verification Summary ===');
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
