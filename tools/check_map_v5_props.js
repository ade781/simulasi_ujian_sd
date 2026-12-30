#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');

function readText(rel) {
  return fs.readFileSync(path.join(ROOT_DIR, rel), 'utf8').replace(/^\uFEFF/, '');
}

function readJson(rel) {
  return JSON.parse(readText(rel));
}

function stripComments(src) {
  return src.replace(/--.*$/gm, '');
}

function parseVector3Const(code, name) {
  const re = new RegExp(
    `local\\s+${name}\\s*=\\s*Vector3\\.new\\(\\s*(-?[\\d.]+)\\s*,\\s*(-?[\\d.]+)\\s*,\\s*(-?[\\d.]+)\\s*\\)`
  );
  const m = re.exec(code);
  if (!m) return null;
  return { x: Number(m[1]), y: Number(m[2]), z: Number(m[3]) };
}

function parseNumberConst(code, name) {
  const re = new RegExp(`local\\s+${name}\\s*=\\s*(-?[\\d.]+)`);
  const m = re.exec(code);
  return m ? Number(m[1]) : null;
}

function approxEq(a, b, eps = 1e-3) {
  return Math.abs(a - b) <= eps;
}

function aabbOverlaps(a, b) {
  return a.xMin < b.xMax && a.xMax > b.xMin && a.zMin < b.zMax && a.zMax > b.zMin;
}

function aabbGap(a, b) {
  const dx = Math.max(0, Math.max(a.xMin - b.xMax, b.xMin - a.xMax));
  const dz = Math.max(0, Math.max(a.zMin - b.zMax, b.zMin - a.zMax));
  return Math.hypot(dx, dz);
}

function dist2D(p1, p2) {
  return Math.hypot(p1.x - p2.x, p1.z - p2.z);
}

const results = [];
let failures = 0;

function record(ok, label, details = []) {
  results.push({ ok, label, details });
  if (!ok) failures++;
}

// 1. FishingSpotBuilder.luau
const fishErrors = [];
const fishCode = stripComments(readText('src/server/MapBuilder/FishingSpotBuilder.luau'));
const configCode = stripComments(readText('src/shared/Config.luau'));
const mapJson = readJson('data/map/dusun_cimpon_expanded.json');
const zonesById = new Map((mapJson.zones || []).map((z) => [z.id, z]));

const fishBuildStart = fishCode.indexOf('function FishingSpotBuilder.build');
const fishBuildBody = fishBuildStart === -1 ? fishCode : fishCode.slice(fishBuildStart);
const fishDirectMakePart = (fishCode.match(/\bmakePart\s*\(/g) || []).length;
const fishEffectiveParts =
  (fishBuildBody.match(/\bmakeBoxLocal\s*\(/g) || []).length +
  (fishBuildBody.match(/\bmakeCylinderLocal\s*\(/g) || []).length;

if (fishDirectMakePart > 18) {
  fishErrors.push(`Direct makePart calls ${fishDirectMakePart} > 18`);
}
if (fishEffectiveParts === 0 || fishEffectiveParts > 18) {
  fishErrors.push(`Instantiated parts via makeBoxLocal/makeCylinderLocal = ${fishEffectiveParts} (expected 1..18)`);
}

const fishCenter = parseVector3Const(fishCode, 'DEFAULT_CENTER_M');
const fishW = parseNumberConst(fishCode, 'FOOTPRINT_W_M');
const fishD = parseNumberConst(fishCode, 'FOOTPRINT_D_M');
if (!fishCenter || !approxEq(fishCenter.x, 98.0) || !approxEq(fishCenter.y, 0.37) || !approxEq(fishCenter.z, 106.5)) {
  fishErrors.push(`Expected DEFAULT_CENTER_M = (98.0, 0.37, 106.5), got ${JSON.stringify(fishCenter)}`);
}
const cfgSpotMatch = configCode.match(
  /spotCenterM\s*=\s*table\.freeze\(\s*\{\s*x\s*=\s*(-?[\d.]+)\s*,\s*y\s*=\s*(-?[\d.]+)\s*,\s*z\s*=\s*(-?[\d.]+)\s*\}\s*\)/
);
if (
  !cfgSpotMatch ||
  !approxEq(Number(cfgSpotMatch[1]), 98.0) ||
  !approxEq(Number(cfgSpotMatch[2]), 0.37) ||
  !approxEq(Number(cfgSpotMatch[3]), 106.5)
) {
  fishErrors.push('Config.FISHING_CONFIG.spotCenterM does not match (98.0, 0.37, 106.5)');
}
if (!/"FishingPrompt"/.test(fishCode)) {
  fishErrors.push('Missing FishingPrompt in FishingSpotBuilder.luau');
}

const fishClearanceNotes = [];
if (fishCenter && fishW !== null && fishD !== null) {
  const fishBox = {
    xMin: fishCenter.x - fishW / 2,
    xMax: fishCenter.x + fishW / 2,
    zMin: fishCenter.z - fishD / 2,
    zMax: fishCenter.z + fishD / 2,
  };
  for (const zid of ['sawah_kecil_nana', 'toko_mbak_sati', 'nana_pancing']) {
    const z = zonesById.get(zid);
    if (!z || !z.meters) {
      fishErrors.push(`Zone "${zid}" missing from data/map/dusun_cimpon_expanded.json`);
      continue;
    }
    const zBox = {
      xMin: z.meters.x_min,
      xMax: z.meters.x_max,
      zMin: z.meters.z_min,
      zMax: z.meters.z_max,
    };
    if (aabbOverlaps(fishBox, zBox)) {
      fishErrors.push(`FishingSpot overlaps zone "${zid}"`);
    } else {
      fishClearanceNotes.push(`clear of ${zid} by ${aabbGap(fishBox, zBox).toFixed(2)} m`);
    }
  }
}

record(
  fishErrors.length === 0,
  `FishingSpotBuilder.luau (${fishDirectMakePart} makePart ref / ${fishEffectiveParts} built parts <= 18, center (98.0, 0.37, 106.5), FishingPrompt, zero overlaps)`,
  [...fishErrors, ...fishClearanceNotes]
);

// 2. ClubCornerBuilder.luau
const clubErrors = [];
const clubCode = stripComments(readText('src/server/MapBuilder/ClubCornerBuilder.luau'));
const clubBuildStart = clubCode.indexOf('function ClubCornerBuilder.build');
const clubBuildBody = clubBuildStart === -1 ? clubCode : clubCode.slice(clubBuildStart);
const clubDirectMakePart = (clubCode.match(/\bmakePart\s*\(/g) || []).length;

// Count effective makeLocalBox calls accounting for the two {-1, 1} loops and PENNANTS table.
const pennantMatches = clubCode.match(/name\s*=\s*"Pennant[^"]+"/g) || [];
const loopCount = (clubBuildBody.match(/for\s+_,\s*side\s+in\s+ipairs\(\{\s*-1,\s*1\s*\}\)/g) || []).length;
const rawLocalBoxCalls = (clubBuildBody.match(/\bmakeLocalBox\s*\(/g) || []).length;
const hasPennantLoop = /for\s+_,\s*pennant\s+in\s+ipairs\(PENNANTS\)/.test(clubBuildBody);
const clubEffectiveParts =
  rawLocalBoxCalls + loopCount * 1 + (hasPennantLoop ? pennantMatches.length - 1 : 0);

if (clubDirectMakePart > 16) {
  clubErrors.push(`Direct makePart calls ${clubDirectMakePart} > 16`);
}
if (clubEffectiveParts === 0 || clubEffectiveParts > 16) {
  clubErrors.push(`Instantiated parts = ${clubEffectiveParts} (expected 1..16)`);
}

const clubCenter = parseVector3Const(clubCode, 'CENTER_M');
if (!clubCenter || !approxEq(clubCenter.x, -1.48) || !approxEq(clubCenter.y, 0.0) || !approxEq(clubCenter.z, -15.70)) {
  clubErrors.push(`Expected CENTER_M = (-1.48, 0.0, -15.70), got ${JSON.stringify(clubCenter)}`);
}
if (!/"ClubBoardPrompt"/.test(clubCode)) {
  clubErrors.push('Missing ClubBoardPrompt in ClubCornerBuilder.luau');
}

const tBoardCode = stripComments(readText('src/server/MapBuilder/TournamentBoardBuilder.luau'));
const lockerCode = stripComments(readText('src/server/MapBuilder/LockerRoomBuilder.luau'));
const tBoardPos = {
  x: parseNumberConst(tBoardCode, 'BOARD_X_M'),
  z: parseNumberConst(tBoardCode, 'BOARD_Z_M'),
};
const lockerPos = {
  x: parseNumberConst(lockerCode, 'BANK_CENTER_X_M'),
  z: parseNumberConst(lockerCode, 'BANK_CENTER_Z_M'),
};

const clubClearanceNotes = [];
if (clubCenter) {
  const obstacles = [
    { name: 'TournamentBoard', expected: { x: -2.15, z: -4.35 }, parsed: tBoardPos },
    { name: 'StudentLockers', expected: { x: -6.0, z: 5.85 }, parsed: lockerPos },
  ];
  for (const obs of obstacles) {
    if (obs.parsed.x === null || obs.parsed.z === null) {
      clubErrors.push(`Could not parse ${obs.name} coordinates from builder`);
      continue;
    }
    if (!approxEq(obs.parsed.x, obs.expected.x) || !approxEq(obs.parsed.z, obs.expected.z)) {
      clubErrors.push(
        `${obs.name} coordinate drift: expected (${obs.expected.x}, ${obs.expected.z}), got (${obs.parsed.x}, ${obs.parsed.z})`
      );
    }
    const d = dist2D(clubCenter, obs.parsed);
    if (d < 5.0) {
      clubErrors.push(`ClubCorner too close to ${obs.name}: ${d.toFixed(2)} m (< 5.0 m)`);
    } else {
      clubClearanceNotes.push(`clear of ${obs.name} (${obs.parsed.x}, ${obs.parsed.z}) by ${d.toFixed(2)} m`);
    }
  }
}

record(
  clubErrors.length === 0,
  `ClubCornerBuilder.luau (${clubDirectMakePart} makePart ref / ${clubEffectiveParts} built parts <= 16, center (-1.48, 0.0, -15.70), ClubBoardPrompt, clearance >= 5 m)`,
  [...clubErrors, ...clubClearanceNotes]
);

// 3. Registration in src/server/MapBuilder/init.luau
const mapInitCode = stripComments(readText('src/server/MapBuilder/init.luau'));
const regErrors = [];
for (const mod of ['FishingSpotBuilder', 'ClubCornerBuilder']) {
  const re = new RegExp(`runOptionalModule\\s*\\([^)]*"${mod}"`);
  if (!re.test(mapInitCode)) {
    regErrors.push(`${mod} is not registered via runOptionalModule in MapBuilder/init.luau`);
  }
}
record(
  regErrors.length === 0,
  'FishingSpotBuilder & ClubCornerBuilder registered in src/server/MapBuilder/init.luau',
  regErrors
);

console.log('=== Map v5 Props Verification Summary ===');
for (const r of results) {
  console.log(`[${r.ok ? 'PASS' : 'FAIL'}] ${r.label}`);
  for (const d of r.details) {
    console.log(`       - ${d}`);
  }
}
console.log('-----------------------------------------');
console.log(
  `Result: ${failures === 0 ? 'PASS' : 'FAIL'} (${results.length - failures}/${results.length} checks passed, ${failures} failed)`
);

process.exit(failures === 0 ? 0 : 1);
