#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const QUESTIONS_DIR = path.join(ROOT_DIR, 'data', 'questions');

function collectJsonFiles(dir) {
  const results = [];
  if (!fs.existsSync(dir)) return results;

  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectJsonFiles(full));
    } else if (entry.isFile() && entry.name.endsWith('.json') && !entry.name.startsWith('_')) {
      results.push(full);
    }
  }
  return results.sort();
}

function parseArgs(argv) {
  let strict = false;
  for (const arg of argv) {
    if (arg === '--strict') {
      strict = true;
    } else if (arg === '--warn-only') {
      strict = false;
    } else {
      console.error(`Unknown argument: "${arg}"`);
      console.error('Usage: node tools/check_question_balance.js [--warn-only | --strict]');
      process.exit(1);
    }
  }
  return { strict };
}

function main() {
  const { strict } = parseArgs(process.argv.slice(2));
  const files = collectJsonFiles(QUESTIONS_DIR);

  let balanced = 0;
  let skewed = 0;

  for (const file of files) {
    const rel = path.relative(ROOT_DIR, file).replace(/\\/g, '/');
    let data;
    try {
      data = JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch (err) {
      skewed++;
      console.log(`[SKEW] ${rel} (invalid JSON: ${err.message})`);
      continue;
    }

    const questions = Array.isArray(data.questions) ? data.questions : null;
    if (!questions) {
      skewed++;
      console.log(`[SKEW] ${rel} (missing 'questions' array)`);
      continue;
    }

    const counts = [0, 0, 0, 0];
    let invalidIdx = 0;
    for (const q of questions) {
      const idx = q && q.correct_index;
      if (Number.isInteger(idx) && idx >= 0 && idx <= 3) {
        counts[idx]++;
      } else {
        invalidIdx++;
      }
    }

    const spread = Math.max(...counts) - Math.min(...counts);
    const reasons = [];
    if (spread > 3) reasons.push(`spread=${spread}>3`);
    if (questions.length >= 8 && counts.some((c) => c === 0)) reasons.push('zero-count');
    if (invalidIdx > 0) reasons.push(`invalid_index=${invalidIdx}`);

    const tag = reasons.length > 0 ? '[SKEW]' : '[OK]  ';
    const suffix = reasons.length > 0 ? `  (${reasons.join(', ')})` : '';
    console.log(`${tag} ${rel}  n=${questions.length}  [${counts.join(',')}]${suffix}`);

    if (reasons.length > 0) skewed++;
    else balanced++;
  }

  console.log(`\nSummary: ${balanced} balanced, ${skewed} skewed (${files.length} total)`);

  if (strict && skewed > 0) process.exit(1);
}

main();
