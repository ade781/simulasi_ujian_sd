#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const QUESTIONS_DIR = path.join(ROOT_DIR, 'data', 'questions');
const MAX_SAMPLES = 15;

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
      console.error('Usage: node tools/check_question_dupes.js [--warn-only | --strict]');
      process.exit(1);
    }
  }
  return { strict };
}

function normalizePrompt(text) {
  return text
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function main() {
  const { strict } = parseArgs(process.argv.slice(2));
  const files = collectJsonFiles(QUESTIONS_DIR);

  const byPrompt = new Map();
  let totalQuestions = 0;
  let readErrors = 0;

  for (const file of files) {
    const rel = path.relative(ROOT_DIR, file).replace(/\\/g, '/');
    let data;
    try {
      data = JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch (err) {
      readErrors++;
      console.log(`[ERR] ${rel} (invalid JSON: ${err.message})`);
      continue;
    }

    if (!Array.isArray(data.questions)) {
      readErrors++;
      console.log(`[ERR] ${rel} (missing 'questions' array)`);
      continue;
    }

    for (const q of data.questions) {
      totalQuestions++;
      if (!q || typeof q.prompt !== 'string') continue;
      const norm = normalizePrompt(q.prompt);
      if (!norm) continue;

      if (!byPrompt.has(norm)) byPrompt.set(norm, []);
      byPrompt.get(norm).push({
        file: rel,
        id: q.id || '(no-id)',
        prompt: q.prompt.trim().replace(/\s+/g, ' '),
      });
    }
  }

  const dupes = [];
  let extraOccurrences = 0;
  for (const [norm, occurrences] of byPrompt.entries()) {
    if (occurrences.length > 1) {
      dupes.push({ norm, occurrences });
      extraOccurrences += occurrences.length - 1;
    }
  }

  dupes.sort((a, b) => b.occurrences.length - a.occurrences.length || a.norm.localeCompare(b.norm));

  if (dupes.length > 0) {
    const shown = dupes.slice(0, MAX_SAMPLES);
    console.log(`Duplicate prompts found (showing ${shown.length} of ${dupes.length} group(s)):`);
    for (let i = 0; i < shown.length; i++) {
      const { occurrences } = shown[i];
      const preview = occurrences[0].prompt;
      console.log(`\n${i + 1}. (${occurrences.length}x) "${preview}"`);
      for (const occ of occurrences) {
        console.log(`   - ${occ.file} :: ${occ.id}`);
      }
    }
    if (dupes.length > MAX_SAMPLES) {
      console.log(`\n... and ${dupes.length - MAX_SAMPLES} more duplicate group(s).`);
    }
  } else {
    console.log('No exact normalized duplicate prompts found.');
  }

  console.log(
    `\nSummary: ${files.length} file(s), ${totalQuestions} question(s), ${dupes.length} duplicate group(s) (${extraOccurrences} extra occurrence(s)), ${readErrors} read error(s)`
  );

  if (strict && (dupes.length > 0 || readErrors > 0)) {
    process.exit(1);
  }
}

main();
