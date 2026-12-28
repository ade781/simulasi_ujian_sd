#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const QUESTIONS_DIR = path.join(ROOT_DIR, 'data', 'questions');

const ALLOWED_SUBJECTS = new Set([
  'matematika',
  'bahasa_indonesia',
  'ipas',
  'pendidikan_pancasila',
  'bahasa_inggris',
  'bahasa_jawa',
  'pai',
  'sbdp',
  'pjok',
]);
const ALLOWED_SEMESTERS = new Set([1, 2]);
const ALLOWED_EXAM_TYPES = new Set(['sts', 'sas', 'aspd_tka']);

function isNonEmptyStr(v) {
  return typeof v === 'string' && v.trim().length > 0;
}

function isPosInt(v) {
  return Number.isInteger(v) && v > 0;
}

function rel(filePath) {
  return path.relative(ROOT_DIR, filePath).replace(/\\/g, '/');
}

function parseArgs(argv) {
  let grades = null;
  let minQuestions = null;

  for (const arg of argv) {
    if (arg.startsWith('--grades=')) {
      const raw = arg.slice('--grades='.length).trim();
      const parsed = raw
        .split(',')
        .map((s) => Number(s.trim()))
        .filter((n) => Number.isInteger(n) && n >= 1 && n <= 6);
      if (!raw || parsed.length === 0) {
        console.error(`Invalid --grades value: "${raw}". Expected e.g. --grades=1,2`);
        process.exit(1);
      }
      grades = new Set(parsed);
    } else if (arg.startsWith('--min=')) {
      const raw = arg.slice('--min='.length).trim();
      const n = Number(raw);
      if (!Number.isInteger(n) || n < 0) {
        console.error(`Invalid --min value: "${raw}". Expected a non-negative integer.`);
        process.exit(1);
      }
      minQuestions = n;
    } else {
      console.error(`Unknown argument: "${arg}"`);
      console.error('Usage: node tools/qa_questions.js [--grades=1,2] [--min=25]');
      process.exit(1);
    }
  }

  // Default to 25 when --grades is passed without --min.
  if (grades && minQuestions === null) minQuestions = 25;

  return { grades, minQuestions };
}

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

function validateMode(data, field, ctx, errors) {
  const cfg = data[field];
  if (!cfg || typeof cfg !== 'object' || Array.isArray(cfg)) {
    errors.push(`${ctx}: missing or invalid '${field}' object`);
    return;
  }
  if (!isPosInt(cfg.question_count)) {
    errors.push(`${ctx}: ${field}.question_count must be a positive integer`);
  }
  if (!isPosInt(cfg.duration_minutes)) {
    errors.push(`${ctx}: ${field}.duration_minutes must be a positive integer`);
  }
}

function main() {
  const { grades: focusGrades, minQuestions } = parseArgs(process.argv.slice(2));
  const files = collectJsonFiles(QUESTIONS_DIR);

  const errors = [];
  const globalIds = new Map();
  const balanceByGrade = new Map();
  const balanceTotal = [0, 0, 0, 0];
  const coverage = new Map(); // grade -> Map(subject -> { packets, questions })

  for (let g = 1; g <= 6; g++) {
    balanceByGrade.set(g, [0, 0, 0, 0]);
    coverage.set(g, new Map());
  }

  for (const file of files) {
    const ctx = rel(file);
    let data;
    try {
      data = JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch (err) {
      errors.push(`${ctx}: invalid JSON (${err.message})`);
      continue;
    }

    if (!data || typeof data !== 'object' || Array.isArray(data)) {
      errors.push(`${ctx}: root must be a JSON object`);
      continue;
    }

    if (data.schema_version !== 1) {
      errors.push(`${ctx}: schema_version must be 1`);
    }

    const grade = data.grade;
    const validGrade = Number.isInteger(grade) && grade >= 1 && grade <= 6;
    if (!validGrade) {
      errors.push(`${ctx}: grade must be an integer in 1..6`);
    }

    const subject = data.subject;
    const validSubject = ALLOWED_SUBJECTS.has(subject);
    if (!validSubject) {
      errors.push(`${ctx}: subject '${subject}' is not in allowed list`);
    }

    if (!ALLOWED_SEMESTERS.has(data.semester)) {
      errors.push(`${ctx}: semester must be 1 or 2`);
    }

    if (!ALLOWED_EXAM_TYPES.has(data.exam_type)) {
      errors.push(`${ctx}: exam_type '${data.exam_type}' must be sts, sas, or aspd_tka`);
    } else if (data.exam_type === 'aspd_tka' && grade !== 6) {
      errors.push(`${ctx}: exam_type 'aspd_tka' is only allowed for grade 6`);
    }

    validateMode(data, 'quick_mode', ctx, errors);
    validateMode(data, 'real_mode', ctx, errors);

    if (!Array.isArray(data.questions)) {
      errors.push(`${ctx}: 'questions' must be an array`);
      continue;
    }

    const qCount = data.questions.length;
    if (
      minQuestions !== null &&
      validGrade &&
      (!focusGrades || focusGrades.has(grade)) &&
      qCount < minQuestions
    ) {
      errors.push(`${ctx}: has ${qCount} question(s), minimum required is ${minQuestions}`);
    }

    if (validGrade && validSubject) {
      const bySubj = coverage.get(grade);
      const entry = bySubj.get(subject) || { packets: 0, questions: 0 };
      entry.packets += 1;
      entry.questions += qCount;
      bySubj.set(subject, entry);
    }

    data.questions.forEach((q, idx) => {
      let qctx = `${ctx} questions[${idx}]`;
      if (!q || typeof q !== 'object' || Array.isArray(q)) {
        errors.push(`${qctx}: question must be an object`);
        return;
      }

      if (!isNonEmptyStr(q.id)) {
        errors.push(`${qctx}: id must be a non-empty string`);
      } else {
        qctx = `${ctx} question '${q.id}'`;
        if (globalIds.has(q.id)) {
          errors.push(`${qctx}: duplicate id (already in ${globalIds.get(q.id)})`);
        } else {
          globalIds.set(q.id, ctx);
        }
      }

      for (const field of ['topic', 'prompt', 'explanation']) {
        if (!isNonEmptyStr(q[field])) {
          errors.push(`${qctx}: ${field} must be a non-empty string`);
        }
      }

      if (!Array.isArray(q.options) || q.options.length !== 4) {
        errors.push(`${qctx}: options must be an array of exactly 4 strings`);
      } else {
        const trimmed = [];
        q.options.forEach((opt, oi) => {
          if (!isNonEmptyStr(opt)) {
            errors.push(`${qctx}: options[${oi}] must be a non-empty string`);
          } else {
            trimmed.push(opt.trim());
          }
        });
        if (trimmed.length === 4 && new Set(trimmed).size !== 4) {
          errors.push(`${qctx}: options must be distinct`);
        }
      }

      const ci = q.correct_index;
      if (!Number.isInteger(ci) || ci < 0 || ci > 3) {
        errors.push(`${qctx}: correct_index must be an integer in 0..3`);
      } else {
        balanceTotal[ci] += 1;
        if (validGrade) balanceByGrade.get(grade)[ci] += 1;
      }

      if (typeof q.shuffle_options !== 'boolean') {
        errors.push(`${qctx}: shuffle_options must be a boolean`);
      }
    });
  }

  // Coverage report
  console.log('Coverage Report (packets / questions):');
  let totalPackets = 0;
  let totalQuestions = 0;
  for (let g = 1; g <= 6; g++) {
    const bySubj = coverage.get(g);
    const parts = [];
    let gPackets = 0;
    let gQuestions = 0;
    for (const subj of [...bySubj.keys()].sort()) {
      const { packets, questions } = bySubj.get(subj);
      gPackets += packets;
      gQuestions += questions;
      parts.push(`${subj}: ${packets}p/${questions}q`);
    }
    totalPackets += gPackets;
    totalQuestions += gQuestions;
    const detail = parts.length > 0 ? parts.join(', ') : '-';
    console.log(`  Grade ${g}: ${gPackets}p / ${gQuestions}q  [${detail}]`);
  }
  console.log(`  Total:   ${totalPackets}p / ${totalQuestions}q`);
  console.log();

  // Balance report
  console.log('Answer Key Balance (correct_index 0/1/2/3):');
  for (let g = 1; g <= 6; g++) {
    const c = balanceByGrade.get(g);
    const sum = c[0] + c[1] + c[2] + c[3];
    console.log(`  Grade ${g}: [0]=${c[0]} [1]=${c[1]} [2]=${c[2]} [3]=${c[3]} (n=${sum})`);
  }
  const allSum = balanceTotal[0] + balanceTotal[1] + balanceTotal[2] + balanceTotal[3];
  console.log(
    `  Overall: [0]=${balanceTotal[0]} [1]=${balanceTotal[1]} [2]=${balanceTotal[2]} [3]=${balanceTotal[3]} (n=${allSum})`
  );
  console.log();

  if (errors.length > 0) {
    console.log(`Errors (${errors.length}):`);
    for (const e of errors) console.log(`  [ERR] ${e}`);
    console.log();
  }

  const scope = focusGrades
    ? ` grades=${[...focusGrades].sort().join(',')} min=${minQuestions}`
    : minQuestions !== null
      ? ` min=${minQuestions}`
      : '';
  console.log(
    `Result: ${errors.length === 0 ? 'PASS' : 'FAIL'} | ${files.length} file(s) | ${globalIds.size} unique id(s) | ${errors.length} error(s)${scope}`
  );
  process.exit(errors.length === 0 ? 0 : 1);
}

main();
