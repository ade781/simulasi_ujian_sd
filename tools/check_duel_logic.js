#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');

const REQUIRED_FILES = [
  'src/server/Services/DuelService.luau',
  'src/server/Services/DuelQuestionProvider.luau',
  'src/server/Services/DuelMatchmakingService.luau',
  'src/server/Services/ReportService.luau',
  'src/server/Services/ExamService.luau',
  'src/server/init.server.luau',
];

const FORBIDDEN_PATTERNS = [
  { label: 'MemoryStoreService', regex: /\bMemoryStoreService\b/g },
  { label: 'MessagingService', regex: /\bMessagingService\b/g },
  { label: 'MarketplaceService', regex: /\bMarketplaceService\b/g },
  { label: 'Enum.Material.Rubber', regex: /\bEnum\.Material\.Rubber\b/g },
  { label: 'Enum.Material.CorrugatedMetal', regex: /\bEnum\.Material\.CorrugatedMetal\b/g },
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g },
  { label: 'while true', regex: /\bwhile\s+true\b/g },
];

const DUEL_STATES = ['idle', 'invited', 'countdown', 'playing', 'sudden_death', 'finished'];

const DUEL_REMOTES = [
  'DuelInvite',
  'DuelRespond',
  'DuelJoinQueue',
  'DuelLeaveQueue',
  'DuelSubmitAnswer',
];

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

function readStripped(rel) {
  const full = path.join(ROOT_DIR, rel);
  if (!fs.existsSync(full)) return null;
  const raw = fs.readFileSync(full, 'utf8').replace(/^\uFEFF/, '');
  return { raw, code: stripLuauComments(raw) };
}

// Find matching closing delimiter starting at openIndex, skipping quoted strings.
function findBalanced(code, openIndex, openChar, closeChar) {
  let depth = 0;
  for (let i = openIndex; i < code.length; i++) {
    const ch = code[i];
    if (ch === '"' || ch === "'") {
      i++;
      while (i < code.length) {
        if (code[i] === '\\') {
          i += 2;
          continue;
        }
        if (code[i] === ch) break;
        i++;
      }
      continue;
    }
    if (ch === openChar) depth++;
    else if (ch === closeChar) {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

function extractFunctionBody(code, fnName) {
  const patterns = [
    new RegExp(`\\bfunction\\s+(?:[A-Za-z_][A-Za-z0-9_]*[.:])?${fnName}\\s*\\(`),
    new RegExp(`\\b${fnName}\\s*=\\s*function\\s*\\(`),
  ];
  let match = null;
  for (const re of patterns) {
    match = re.exec(code);
    if (match) break;
  }
  if (!match) return null;

  const openParen = match.index + match[0].length - 1;
  const closeParen = findBalanced(code, openParen, '(', ')');
  if (closeParen === -1) return null;

  // Mask string literals when tracking Luau block keywords.
  const start = closeParen + 1;
  let depth = 1;
  const tokenRe = /"([^"\\]|\\.)*"|'([^'\\]|\\.)*'|\b(function|if|do|repeat|end|until)\b/g;
  tokenRe.lastIndex = start;
  let tok;
  while ((tok = tokenRe.exec(code)) !== null) {
    const word = tok[3];
    if (!word) continue;
    if (word === 'function' || word === 'if' || word === 'do' || word === 'repeat') {
      depth++;
    } else if (word === 'end' || word === 'until') {
      depth--;
      if (depth === 0) {
        return code.slice(start, tok.index);
      }
    }
  }
  return code.slice(start);
}

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

const fileCache = new Map();
const missingOrNonStrict = [];
const forbiddenHits = [];

// 1. Check required files exist & start with --!strict.
for (const rel of REQUIRED_FILES) {
  const entry = readStripped(rel);
  if (!entry) {
    missingOrNonStrict.push(`Missing: ${rel}`);
    continue;
  }
  fileCache.set(rel, entry);
  const firstLine = entry.raw.split(/\r?\n/, 1)[0].trim();
  if (firstLine !== '--!strict') {
    missingOrNonStrict.push(`${rel}:1 does not start with --!strict (got "${firstLine}")`);
  }
}

record(
  missingOrNonStrict.length === 0,
  `Required files exist and start with --!strict (${REQUIRED_FILES.length - missingOrNonStrict.length}/${REQUIRED_FILES.length})`,
  missingOrNonStrict
);

// 2. Check zero forbidden tokens across loaded files (comments stripped).
for (const [rel, { code }] of fileCache.entries()) {
  for (const { label, regex } of FORBIDDEN_PATTERNS) {
    regex.lastIndex = 0;
    let m;
    while ((m = regex.exec(code)) !== null) {
      forbiddenHits.push(`${rel}:${lineNumberAt(code, m.index)} uses "${label}"`);
    }
  }
}

record(
  forbiddenHits.length === 0,
  `Zero forbidden tokens across ${fileCache.size} checked file(s)`,
  forbiddenHits
);

// 3. Check DuelService.luau invariants.
const duelEntry = fileCache.get('src/server/Services/DuelService.luau');
if (!duelEntry) {
  record(false, 'DuelService.luau state machine & safety checks', ['Missing: src/server/Services/DuelService.luau']);
} else {
  const { code } = duelEntry;
  const errors = [];

  for (const state of DUEL_STATES) {
    const stateRe = new RegExp(`["']${state}["']`);
    if (!stateRe.test(code)) {
      errors.push(`Missing duel state "${state}"`);
    }
  }
  if (!/\bPlayerRemoving\b/.test(code)) {
    errors.push('Missing PlayerRemoving handler');
  }
  if (!/cooldown/i.test(code)) {
    errors.push('Missing invite cooldown logic');
  }
  if (!/timeout/i.test(code)) {
    errors.push('Missing timeout logic');
  }

  const fireRe = /\bFireClient\s*\(/g;
  let m;
  while ((m = fireRe.exec(code)) !== null) {
    const openParen = m.index + m[0].length - 1;
    const closeParen = findBalanced(code, openParen, '(', ')');
    const payload = closeParen === -1 ? code.slice(openParen) : code.slice(openParen + 1, closeParen);
    if (/\bcorrectIndex\b/.test(payload)) {
      errors.push(`FireClient payload at line ${lineNumberAt(code, m.index)} references correctIndex`);
    }
  }

  record(errors.length === 0, 'DuelService.luau states, cleanup, cooldown, timeout & safe FireClient payloads', errors);
}

// 4. Check DuelQuestionProvider.luau invariants.
const providerEntry = fileCache.get('src/server/Services/DuelQuestionProvider.luau');
if (!providerEntry) {
  record(false, 'DuelQuestionProvider.luau provider & answer hiding checks', ['Missing: src/server/Services/DuelQuestionProvider.luau']);
} else {
  const { code } = providerEntry;
  const errors = [];

  if (!/\bQuestionsData\b/.test(code)) {
    errors.push('Does not reference QuestionsData');
  }
  if (!extractFunctionBody(code, 'scoreAnswer')) {
    errors.push('Missing scoreAnswer function');
  }

  const toClientBody = extractFunctionBody(code, 'toClientQuestion');
  if (!toClientBody) {
    errors.push('Missing toClientQuestion function');
  } else {
    const returnObjRe = /\breturn\s*\{/g;
    let foundReturnObj = false;
    let rm;
    while ((rm = returnObjRe.exec(toClientBody)) !== null) {
      foundReturnObj = true;
      const openBrace = rm.index + rm[0].length - 1;
      const closeBrace = findBalanced(toClientBody, openBrace, '{', '}');
      const retBlock = closeBrace === -1 ? toClientBody.slice(openBrace) : toClientBody.slice(openBrace + 1, closeBrace);
      if (/\bcorrectIndex\b/.test(retBlock)) {
        errors.push('toClientQuestion return block includes correctIndex');
      }
    }
    if (!foundReturnObj) {
      const varReturn = /\breturn\s+([A-Za-z_][A-Za-z0-9_]*)\b/.exec(toClientBody);
      if (varReturn) {
        const assignRe = new RegExp(`\\b${varReturn[1]}\\s*=\\s*\\{`);
        const am = assignRe.exec(toClientBody);
        if (am) {
          const openBrace = am.index + am[0].length - 1;
          const closeBrace = findBalanced(toClientBody, openBrace, '{', '}');
          const objBlock = closeBrace === -1 ? toClientBody.slice(openBrace) : toClientBody.slice(openBrace + 1, closeBrace);
          if (/\bcorrectIndex\b/.test(objBlock)) {
            errors.push('toClientQuestion returned table includes correctIndex');
          }
        } else if (/\bcorrectIndex\b/.test(toClientBody)) {
          errors.push('toClientQuestion references correctIndex');
        }
      } else if (/\bcorrectIndex\b/.test(toClientBody)) {
        errors.push('toClientQuestion references correctIndex');
      }
    }
  }

  record(errors.length === 0, 'DuelQuestionProvider.luau QuestionsData, scoreAnswer & safe toClientQuestion', errors);
}

// 5. Check ReportService.luau & ExamService.luau hooks.
const reportEntry = fileCache.get('src/server/Services/ReportService.luau');
const examEntry = fileCache.get('src/server/Services/ExamService.luau');
const integrationErrors = [];
if (!reportEntry) {
  integrationErrors.push('Missing: src/server/Services/ReportService.luau');
} else {
  if (!/["']penantang_ulung["']/.test(reportEntry.code)) {
    integrationErrors.push('ReportService.luau missing "penantang_ulung"');
  }
  if (!/["']juara_duel_5["']/.test(reportEntry.code)) {
    integrationErrors.push('ReportService.luau missing "juara_duel_5"');
  }
}
if (!examEntry) {
  integrationErrors.push('Missing: src/server/Services/ExamService.luau');
} else if (!/\bProgressionService\b/.test(examEntry.code)) {
  integrationErrors.push('ExamService.luau does not hook ProgressionService');
}
record(
  integrationErrors.length === 0,
  'ReportService.luau duel titles & ExamService.luau ProgressionService hook',
  integrationErrors
);

// 6. Check all 5 Duel remotes are wired in src/server/init.server.luau.
const initEntry = fileCache.get('src/server/init.server.luau');
const remoteErrors = [];
if (!initEntry) {
  remoteErrors.push('Missing: src/server/init.server.luau');
} else {
  for (const name of DUEL_REMOTES) {
    const wireRe = new RegExp(`\\bremotes\\.${name}\\.OnServerInvoke\\s*=`);
    if (!wireRe.test(initEntry.code)) {
      remoteErrors.push(`Missing remotes.${name}.OnServerInvoke wiring`);
    }
  }
}
record(
  remoteErrors.length === 0,
  `All ${DUEL_REMOTES.length} Duel remotes wired in src/server/init.server.luau`,
  remoteErrors
);

// 7. Print summary and exit accordingly.
console.log('=== Batch v4 Phase 3 Duel Logic Verification ===');
for (const r of results) {
  console.log(`[${r.ok ? 'PASS' : 'FAIL'}] ${r.label}`);
  for (const d of r.details) {
    console.log(`       - ${d}`);
  }
}
console.log('------------------------------------------------');
console.log(
  `Result: ${failures === 0 ? 'PASS' : 'FAIL'} (${results.length - failures}/${results.length} checks passed, ${failures} failed)`
);

process.exit(failures === 0 ? 0 : 1);
