#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const SRC_DIR = path.join(ROOT_DIR, 'src');
const MAX_LINE_WIDTH = 100;
const TAB_WIDTH = 4;
const TOP_FILES_LIMIT = 15;
const TOP_WIDTH_OFFENDERS_LIMIT = 15;
const CONNECT_WARN_THRESHOLD = 3;

const FORBIDDEN_TOKENS = [
  { label: 'BlurEffect', regex: /\bBlurEffect\b/g, severity: 'critical' },
  { label: 'Enum.Material.Rubber', regex: /\bEnum\.Material\.Rubber\b/g, severity: 'critical' },
  {
    label: 'Enum.Material.CorrugatedMetal',
    regex: /\bEnum\.Material\.CorrugatedMetal\b/g,
    severity: 'critical',
  },
  { label: 'MemoryStoreService', regex: /\bMemoryStoreService\b/g, severity: 'critical' },
  { label: 'MessagingService', regex: /\bMessagingService\b/g, severity: 'critical' },
  { label: 'while true', regex: /\bwhile\s+true\b/g, severity: 'critical' },
  {
    label: 'hardcoded 3.57 (use STUDS_PER_METER = 4.25)',
    regex: /(?<![\w.])3\.57(?![\w])/g,
    severity: 'critical',
  },
];

const MARKETPLACE_CHARGE_METHODS = [
  'PromptProductPurchase',
  'PromptGamePassPurchase',
  'UserOwnsGamePassAsync',
  'PromptPurchase',
  'PromptBundlePurchase',
  'PromptPremiumPurchase',
  'PromptSubscriptionPurchase',
];

const MARKETPLACE_CHARGE_REGEX = new RegExp(
  `\\b(?:${MARKETPLACE_CHARGE_METHODS.join('|')})\\b`,
  'g'
);

const CLEANUP_MARKERS = [
  { label: 'Disconnect', regex: /\bDisconnect\b/ },
  { label: 'Destroying', regex: /\bDestroying\b/ },
  { label: 'PlayerRemoving', regex: /\bPlayerRemoving\b/ },
  { label: ':Destroy()', regex: /:Destroy\s*\(/ },
  { label: 'connections table', regex: /\b_?[cC]onnections\b/ },
];

const CLIENT_KEY_LEAK_TOKENS = [
  { label: 'correctIndex', regex: /\bcorrectIndex\b/g },
  { label: 'correct_index', regex: /\bcorrect_index\b/g },
  { label: 'QuestionsData', regex: /\bQuestionsData\b/g },
];

const POST_ANSWER_PREFIX_REGEX = /(?:^|[^\w.])(?:res|item)\.$/;
const ASSIGNMENT_SUFFIX_REGEX = /^\s*=(?!=)/;
const POST_ANSWER_REASON = 'post-answer review read (verify server gating)';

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

function matchLongBracket(src, pos) {
  if (src[pos] !== '[') return -1;
  let j = pos + 1;
  while (j < src.length && src[j] === '=') j++;
  return src[j] === '[' ? j - pos - 1 : -1;
}

function findLongBracketClose(src, start, level) {
  const closing = ']' + '='.repeat(level) + ']';
  const idx = src.indexOf(closing, start);
  return idx === -1 ? src.length : idx + closing.length;
}

/**
 * Split Luau source into line-aligned `code` and `comments` strings.
 * Preserves newlines in both so line numbers match the original file.
 */
function splitLuauCodeAndComments(src) {
  let code = '';
  let comments = '';
  let i = 0;
  const n = src.length;

  const pushCode = (chunk) => {
    code += chunk;
    comments += chunk.replace(/[^\n]/g, ' ');
  };

  const pushComment = (chunk) => {
    code += chunk.replace(/[^\n]/g, ' ');
    comments += chunk;
  };

  while (i < n) {
    const ch = src[i];

    // Quoted or backtick-interpolated string literal
    if (ch === '"' || ch === "'" || ch === '`') {
      const start = i;
      const quote = ch;
      i++;
      while (i < n) {
        if (src[i] === '\\' && i + 1 < n) {
          i += 2;
          continue;
        }
        if (src[i] === quote) {
          i++;
          break;
        }
        i++;
      }
      pushCode(src.slice(start, i));
      continue;
    }

    // Comment
    if (ch === '-' && src[i + 1] === '-') {
      const start = i;
      const level = matchLongBracket(src, i + 2);
      if (level >= 0) {
        i = findLongBracketClose(src, i + 4 + level, level);
      } else {
        while (i < n && src[i] !== '\n') i++;
      }
      pushComment(src.slice(start, i));
      continue;
    }

    // Long bracket string literal
    if (ch === '[') {
      const level = matchLongBracket(src, i);
      if (level >= 0) {
        const start = i;
        i = findLongBracketClose(src, i + 2 + level, level);
        pushCode(src.slice(start, i));
        continue;
      }
    }

    pushCode(ch);
    i++;
  }

  return { code, comments };
}

function visualWidth(line) {
  let col = 0;
  for (let i = 0; i < line.length; i++) {
    col += line[i] === '\t' ? TAB_WIDTH : 1;
  }
  return col;
}

function isLineGuardedAsDisabled(codeLines, lineIndex) {
  const windowStart = Math.max(0, lineIndex - 8);
  const nearby = codeLines.slice(windowStart, lineIndex + 1).join('\n');
  if (/\bif\s+false\s+then\b/.test(nearby)) return true;
  if (/\b(?:disabled|DISABLED|MONETIZATION_ENABLED|PASS_ENABLED|SHOP_ROBUX_ENABLED)\s*==\s*false\b/.test(nearby)) {
    return true;
  }
  if (/\bif\s+not\s+\w*(?:ENABLE|ENABLED|ROBUX|PAID|MONETIZ|MARKETPLACE)\w*\s+then\b/i.test(nearby)) {
    return true;
  }
  if (/\breturn\b[^\n]*(?:disabled|nonaktif)/i.test(codeLines.slice(Math.max(0, lineIndex - 3), lineIndex).join('\n'))) {
    return true;
  }
  return false;
}

function findTokenMatches(lines, regex, file, label, extra = {}) {
  const hits = [];
  for (let idx = 0; idx < lines.length; idx++) {
    const line = lines[idx];
    regex.lastIndex = 0;
    let m;
    while ((m = regex.exec(line)) !== null) {
      hits.push({
        file,
        line: idx + 1,
        column: m.index,
        token: label,
        match: m[0],
        snippet: line.trim().slice(0, 120),
        ...extra,
      });
    }
  }
  return hits;
}

function parseArgs(argv) {
  return {
    json: argv.includes('--json'),
    strictStyle: argv.includes('--strict-style'),
  };
}

function main() {
  const options = parseArgs(process.argv.slice(2));
  if (!fs.existsSync(SRC_DIR)) {
    console.error(`Error: source directory not found: ${SRC_DIR}`);
    process.exit(1);
  }

  const files = collectLuauFiles(SRC_DIR).sort();
  const report = {
    summary: {
      totalFiles: files.length,
      clientFiles: 0,
      totalLines: 0,
      totalBytes: 0,
      criticalCount: 0,
      advisoryCount: 0,
      strictStyle: options.strictStyle,
    },
    missingStrict: [],
    crlfFiles: [],
    lineWidth: {
      maxWidth: MAX_LINE_WIDTH,
      tabWidth: TAB_WIDTH,
      totalOffendingLines: 0,
      offendingFileCount: 0,
      byFile: [],
      topOffenders: [],
    },
    forbiddenTokens: [],
    forbiddenInComments: [],
    marketplace: {
      liveChargeCalls: [],
      guardedOrOtherRefs: [],
    },
    connectCleanupWarnings: [],
    clientKeyLeaks: [],
    clientKeyReviewReads: [],
    topFilesByLines: [],
  };

  const fileSizes = [];
  const widthLinesAll = [];

  for (const fullPath of files) {
    const rel = relPath(fullPath);
    const isClient = rel.startsWith('src/client/');
    if (isClient) report.summary.clientFiles++;

    const rawBuf = fs.readFileSync(fullPath);
    const raw = rawBuf.toString('utf8');
    const bytes = rawBuf.length;
    const hasCrlf = raw.includes('\r');
    const normalized = raw.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    const rawLines = normalized.split('\n');
    const lineCount = normalized.endsWith('\n') ? rawLines.length - 1 : rawLines.length;

    report.summary.totalLines += lineCount;
    report.summary.totalBytes += bytes;
    fileSizes.push({ file: rel, lines: lineCount, bytes });

    // 1. --!strict header & LF-only check
    const firstLine = rawLines[0] || '';
    if (firstLine !== '--!strict') {
      report.missingStrict.push({
        file: rel,
        firstLine: firstLine.slice(0, 60),
      });
    }
    if (hasCrlf) {
      const crlfCount = (raw.match(/\r\n/g) || []).length;
      const strayCrCount = (raw.match(/\r(?!\n)/g) || []).length;
      report.crlfFiles.push({ file: rel, crlfCount, strayCrCount });
    }

    // 2. Visual line width <= 100 (tab = 4 columns)
    const fileWidthHits = [];
    for (let idx = 0; idx < lineCount; idx++) {
      const width = visualWidth(rawLines[idx]);
      if (width > MAX_LINE_WIDTH) {
        const hit = { file: rel, line: idx + 1, width };
        fileWidthHits.push(hit);
        widthLinesAll.push(hit);
      }
    }
    if (fileWidthHits.length > 0) {
      report.lineWidth.totalOffendingLines += fileWidthHits.length;
      report.lineWidth.offendingFileCount++;
      const maxLineWidth = Math.max(...fileWidthHits.map((h) => h.width));
      report.lineWidth.byFile.push({
        file: rel,
        count: fileWidthHits.length,
        maxWidth: maxLineWidth,
      });
    }

    // Split code vs comments for accurate static checks
    const { code, comments } = splitLuauCodeAndComments(normalized);
    const codeLines = code.split('\n');
    const commentLines = comments.split('\n');

    // 3. Forbidden tokens
    for (const rule of FORBIDDEN_TOKENS) {
      const codeHits = findTokenMatches(codeLines, rule.regex, rel, rule.label);
      report.forbiddenTokens.push(...codeHits);
      const commentHits = findTokenMatches(commentLines, rule.regex, rel, rule.label);
      report.forbiddenInComments.push(...commentHits);
    }

    // MarketplaceService: flag live charge methods outside disabled guards as critical
    const mpRefs = findTokenMatches(codeLines, /\bMarketplaceService\b/g, rel, 'MarketplaceService');
    const mpChargeHits = findTokenMatches(
      codeLines,
      MARKETPLACE_CHARGE_REGEX,
      rel,
      'MarketplaceService charge method'
    );
    const chargeLineSet = new Set();
    for (const hit of mpChargeHits) {
      chargeLineSet.add(hit.line);
      const guarded = isLineGuardedAsDisabled(codeLines, hit.line - 1);
      if (guarded) {
        report.marketplace.guardedOrOtherRefs.push({ ...hit, reason: 'guarded/disabled' });
      } else {
        report.marketplace.liveChargeCalls.push(hit);
      }
    }
    for (const hit of mpRefs) {
      if (!chargeLineSet.has(hit.line)) {
        report.marketplace.guardedOrOtherRefs.push({ ...hit, reason: 'service reference' });
      }
    }

    // 4. .Connect( vs cleanup markers
    const connectCount = (code.match(/\.Connect\s*\(/g) || []).length;
    if (connectCount >= CONNECT_WARN_THRESHOLD) {
      const matchedMarkers = CLEANUP_MARKERS.filter((m) => m.regex.test(code)).map((m) => m.label);
      if (matchedMarkers.length === 0) {
        report.connectCleanupWarnings.push({ file: rel, connectCount });
      }
    }

    // 5. Client key leak check
    if (isClient) {
      for (const rule of CLIENT_KEY_LEAK_TOKENS) {
        const hits = findTokenMatches(codeLines, rule.regex, rel, rule.label);
        for (const hit of hits) {
          if (rule.label === 'correctIndex') {
            const codeLine = codeLines[hit.line - 1] || '';
            const prefix = codeLine.slice(0, hit.column);
            const suffix = codeLine.slice(hit.column + hit.match.length);
            if (POST_ANSWER_PREFIX_REGEX.test(prefix) && !ASSIGNMENT_SUFFIX_REGEX.test(suffix)) {
              report.clientKeyReviewReads.push({ ...hit, reason: POST_ANSWER_REASON });
              continue;
            }
          }
          report.clientKeyLeaks.push(hit);
        }
      }
    }
  }

  // Sort summaries
  report.lineWidth.byFile.sort((a, b) => b.count - a.count || b.maxWidth - a.maxWidth);
  report.lineWidth.topOffenders = widthLinesAll
    .sort((a, b) => b.width - a.width || a.file.localeCompare(b.file))
    .slice(0, TOP_WIDTH_OFFENDERS_LIMIT);
  report.connectCleanupWarnings.sort((a, b) => b.connectCount - a.connectCount);
  report.topFilesByLines = fileSizes
    .sort((a, b) => b.lines - a.lines || b.bytes - a.bytes)
    .slice(0, TOP_FILES_LIMIT);

  const criticalCount =
    report.missingStrict.length +
    report.crlfFiles.length +
    report.forbiddenTokens.length +
    report.marketplace.liveChargeCalls.length +
    report.clientKeyLeaks.length;

  const advisoryCount =
    report.lineWidth.totalOffendingLines +
    report.connectCleanupWarnings.length +
    report.forbiddenInComments.length +
    report.marketplace.guardedOrOtherRefs.length +
    report.clientKeyReviewReads.length;

  report.summary.criticalCount = criticalCount;
  report.summary.advisoryCount = advisoryCount;

  if (options.json) {
    console.log(JSON.stringify(report, null, 2));
  } else {
    printHumanReport(report);
  }

  const failed = criticalCount > 0 || (options.strictStyle && advisoryCount > 0);
  process.exit(failed ? 1 : 0);
}

function printHumanReport(report) {
  const s = report.summary;
  const line = '='.repeat(68);
  console.log(line);
  console.log('AUDIT DEEP V5 — Luau Static Analyzer (src/**/*.luau)');
  console.log(line);
  console.log(
    `Files: ${s.totalFiles} (${s.clientFiles} client) | Lines: ${s.totalLines} | Size: ${(s.totalBytes / 1024).toFixed(1)} KB`
  );
  console.log(`Critical blockers: ${s.criticalCount} | Advisory findings: ${s.advisoryCount}`);
  console.log('');

  // 1. --!strict & LF
  console.log('[1] --!strict Header & Line Endings (CRITICAL)');
  if (report.missingStrict.length === 0 && report.crlfFiles.length === 0) {
    console.log('  OK — All files start with --!strict and use LF only.');
  } else {
    for (const m of report.missingStrict) {
      console.log(`  CRITICAL missing --!strict: ${m.file} (line 1: ${JSON.stringify(m.firstLine)})`);
    }
    for (const c of report.crlfFiles) {
      console.log(`  CRITICAL non-LF endings: ${c.file} (CRLF: ${c.crlfCount}, stray CR: ${c.strayCrCount})`);
    }
  }
  console.log('');

  // 2. Visual line width
  console.log(`[2] Visual Line Width > ${report.lineWidth.maxWidth} (tab=${report.lineWidth.tabWidth} cols) (ADVISORY)`);
  if (report.lineWidth.totalOffendingLines === 0) {
    console.log('  OK — No lines exceed visual width 100.');
  } else {
    console.log(
      `  Found ${report.lineWidth.totalOffendingLines} offending line(s) across ${report.lineWidth.offendingFileCount} file(s).`
    );
    console.log('  Top files by offending line count:');
    for (const f of report.lineWidth.byFile.slice(0, 10)) {
      console.log(`    ${String(f.count).padStart(4)} lines  (max ${String(f.maxWidth).padStart(3)})  ${f.file}`);
    }
    console.log('  Longest individual lines:');
    for (const o of report.lineWidth.topOffenders.slice(0, 10)) {
      console.log(`    ${String(o.width).padStart(4)} cols  ${o.file}:${o.line}`);
    }
  }
  console.log('');

  // 3. Forbidden tokens & MarketplaceService
  console.log('[3] Forbidden Tokens & Live Marketplace APIs');
  if (report.forbiddenTokens.length === 0 && report.marketplace.liveChargeCalls.length === 0) {
    console.log('  OK — Zero critical forbidden tokens or unguarded MarketplaceService charge calls.');
  } else {
    for (const hit of report.forbiddenTokens) {
      console.log(`  CRITICAL [${hit.token}] ${hit.file}:${hit.line} — ${hit.snippet}`);
    }
    for (const hit of report.marketplace.liveChargeCalls) {
      console.log(`  CRITICAL [Marketplace:${hit.match}] ${hit.file}:${hit.line} — ${hit.snippet}`);
    }
  }
  if (report.marketplace.guardedOrOtherRefs.length > 0) {
    console.log(`  Advisory MarketplaceService refs (${report.marketplace.guardedOrOtherRefs.length}):`);
    for (const hit of report.marketplace.guardedOrOtherRefs) {
      console.log(`    ADVISORY [${hit.reason}] ${hit.file}:${hit.line} (${hit.match}) — ${hit.snippet}`);
    }
  }
  if (report.forbiddenInComments.length > 0) {
    console.log(`  Advisory forbidden tokens inside comments (${report.forbiddenInComments.length}):`);
    for (const hit of report.forbiddenInComments) {
      console.log(`    ADVISORY [comment:${hit.token}] ${hit.file}:${hit.line} — ${hit.snippet}`);
    }
  }
  console.log('');

  // 4. .Connect( cleanup heuristic
  console.log(`[4] .Connect( Cleanup Heuristic (>= ${CONNECT_WARN_THRESHOLD} connects, no cleanup marker) (ADVISORY)`);
  if (report.connectCleanupWarnings.length === 0) {
    console.log('  OK — All files with >= 3 .Connect( calls include cleanup indicators.');
  } else {
    for (const w of report.connectCleanupWarnings) {
      console.log(`  ADVISORY ${w.file} (${w.connectCount} .Connect( calls, 0 cleanup markers)`);
    }
  }
  console.log('');

  // 5. Client key leak check
  console.log('[5] Client Answer-Key Leak Check (src/client/**/*.luau) (CRITICAL)');
  if (report.clientKeyLeaks.length === 0) {
    console.log(
      '  OK — Zero critical client references to correct_index, QuestionsData, or unverified correctIndex.'
    );
  } else {
    for (const hit of report.clientKeyLeaks) {
      console.log(`  CRITICAL [${hit.token}] ${hit.file}:${hit.line} — ${hit.snippet}`);
    }
  }
  if (report.clientKeyReviewReads.length > 0) {
    console.log(`  Advisory post-answer review reads (${report.clientKeyReviewReads.length}):`);
    for (const hit of report.clientKeyReviewReads) {
      console.log(`    ADVISORY [${hit.reason}] ${hit.file}:${hit.line} (${hit.token}) — ${hit.snippet}`);
    }
  }
  console.log('');

  // 6. Ranked file size summary
  console.log(`[6] Top ${TOP_FILES_LIMIT} Longest .luau Files`);
  for (let i = 0; i < report.topFilesByLines.length; i++) {
    const f = report.topFilesByLines[i];
    console.log(
      `  ${String(i + 1).padStart(2)}. ${String(f.lines).padStart(5)} lines  ${(f.bytes / 1024).toFixed(1).padStart(6)} KB  ${f.file}`
    );
  }
  console.log('');
  console.log(line);
  if (s.criticalCount > 0) {
    console.log(`RESULT: FAIL (${s.criticalCount} critical blocker(s), ${s.advisoryCount} advisory)`);
  } else if (s.strictStyle && s.advisoryCount > 0) {
    console.log(`RESULT: FAIL (--strict-style: 0 critical, ${s.advisoryCount} advisory)`);
  } else {
    console.log(`RESULT: PASS (0 critical blockers, ${s.advisoryCount} advisory)`);
  }
  console.log(line);
}

main();
