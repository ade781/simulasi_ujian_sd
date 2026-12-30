#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');

const BATCH_V3_FILES = [
  'src/server/Services/SchoolScheduleService.luau',
  'src/server/Services/EconomyService.luau',
  'src/server/Services/UniformService.luau',
  'src/server/Services/DynamicNpcScheduleService.luau',
  'src/server/Services/NpcWaypointGraph.luau',
  'src/server/MapBuilder/CeremonyBuilder.luau',
  'src/server/Services/CeremonyService.luau',
  'src/server/MapBuilder/CanteenBuilder.luau',
  'src/server/Services/CanteenService.luau',
  'src/server/Services/WorshipService.luau',
  'src/server/MapBuilder/ActivityPropsBuilder.luau',
  'src/server/Services/ScoutSportService.luau',
  'src/client/ActivityMiniUI.luau',
  'src/client/SchoolScheduleUI.luau',
  'src/client/WardrobeCanteenUI.luau',
];

const FORBIDDEN_PATTERNS = [
  { label: 'Enum.Material.Rubber', regex: /\bEnum\.Material\.Rubber\b/g },
  { label: 'Enum.Material.CorrugatedMetal', regex: /\bEnum\.Material\.CorrugatedMetal\b/g },
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g },
  { label: 'while true', regex: /\bwhile\s+true\b/g },
];

function relPath(filePath) {
  return path.relative(ROOT_DIR, filePath).replace(/\\/g, '/');
}

function collectLuauFiles(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      collectLuauFiles(full, out);
    } else if (entry.isFile() && entry.name.endsWith('.luau')) {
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

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

// 1. Verify all 15 Batch v3 Luau files exist.
const missingBatchFiles = BATCH_V3_FILES.filter(
  (f) => !fs.existsSync(path.join(ROOT_DIR, f))
);
record(
  missingBatchFiles.length === 0,
  `Batch v3 Luau files exist (${BATCH_V3_FILES.length - missingBatchFiles.length}/${BATCH_V3_FILES.length})`,
  missingBatchFiles.map((f) => `Missing: ${f}`)
);

// 2. Verify every .luau file in src/ starts with --!strict and has 0 forbidden code usages.
const allLuauFiles = collectLuauFiles(SRC_DIR).sort();
const nonStrictFiles = [];
const forbiddenHits = [];

for (const filePath of allLuauFiles) {
  const raw = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '');
  const firstLine = raw.split(/\r?\n/, 1)[0].trim();
  const rel = relPath(filePath);

  if (firstLine !== '--!strict') {
    nonStrictFiles.push(`${rel}:1 (got "${firstLine}")`);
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
  nonStrictFiles.length === 0,
  `All src/**/*.luau files start with --!strict (${allLuauFiles.length} files checked)`,
  nonStrictFiles
);

record(
  forbiddenHits.length === 0,
  `Zero forbidden code usages (Rubber, CorrugatedMetal, BlurEffect, while true) across ${allLuauFiles.length} files`,
  forbiddenHits
);

// 3. Verify src/shared/Config.luau invariants.
const configPath = path.join(ROOT_DIR, 'src/shared/Config.luau');
if (!fs.existsSync(configPath)) {
  record(false, 'Config.luau invariants', ['Missing: src/shared/Config.luau']);
} else {
  const configCode = stripLuauComments(fs.readFileSync(configPath, 'utf8'));
  const configErrors = [];

  const scalarChecks = [
    ['STUDS_PER_METER = 4.25', /\bSTUDS_PER_METER\s*=\s*4\.25\b/],
    ['DAY_CYCLE_SECONDS = 360', /\bDAY_CYCLE_SECONDS\s*=\s*360\b/],
    ['TOKO_SATI_UNDER_CONSTRUCTION = true', /\bTOKO_SATI_UNDER_CONSTRUCTION\s*=\s*true\b/],
  ];
  for (const [desc, re] of scalarChecks) {
    if (!re.test(configCode)) {
      configErrors.push(`Expected ${desc}`);
    }
  }

  const tableChecks = [
    ['SCHOOL_SCHEDULE_SLOTS', 6],
    ['CANTEEN_MENU', 6],
    ['UNIFORMS', 4],
  ];
  for (const [key, expected] of tableChecks) {
    const actual = countTableIds(configCode, key);
    if (actual !== expected) {
      configErrors.push(`Expected ${expected} items in ${key}, found ${actual === null ? 'missing table' : actual}`);
    }
  }

  record(configErrors.length === 0, 'Config.luau Batch v3 invariants', configErrors);
}

// 4. Verify DynamicNpcScheduleService.luau uses BulkMoveTo.
const dynamicNpcPath = path.join(ROOT_DIR, 'src/server/Services/DynamicNpcScheduleService.luau');
if (!fs.existsSync(dynamicNpcPath)) {
  record(false, 'DynamicNpcScheduleService.luau uses BulkMoveTo', ['Missing file']);
} else {
  const code = stripLuauComments(fs.readFileSync(dynamicNpcPath, 'utf8'));
  const ok = /\bBulkMoveTo\b/.test(code);
  record(ok, 'DynamicNpcScheduleService.luau uses BulkMoveTo', ok ? [] : ['BulkMoveTo not found in code']);
}

// 5. Verify ActivityPropsBuilder.luau uses setActiveOwner & ActivityPropsStash.
const activityPropsPath = path.join(ROOT_DIR, 'src/server/MapBuilder/ActivityPropsBuilder.luau');
if (!fs.existsSync(activityPropsPath)) {
  record(false, 'ActivityPropsBuilder.luau uses setActiveOwner & ActivityPropsStash', ['Missing file']);
} else {
  const code = stripLuauComments(fs.readFileSync(activityPropsPath, 'utf8'));
  const missing = [];
  if (!/\bsetActiveOwner\b/.test(code)) missing.push('setActiveOwner not found in code');
  if (!/\bActivityPropsStash\b/.test(code)) missing.push('ActivityPropsStash not found in code');
  record(
    missing.length === 0,
    'ActivityPropsBuilder.luau uses setActiveOwner & ActivityPropsStash',
    missing
  );
}

// Print PASS/FAIL summary.
console.log('=== Batch v3 Verification Summary ===');
for (const r of results) {
  console.log(`[${r.ok ? 'PASS' : 'FAIL'}] ${r.label}`);
  for (const d of r.details) {
    console.log(`       - ${d}`);
  }
}
console.log('-------------------------------------');
console.log(`Result: ${failures === 0 ? 'PASS' : 'FAIL'} (${results.length - failures}/${results.length} checks passed, ${failures} failed)`);

process.exit(failures === 0 ? 0 : 1);
