#!/usr/bin/env node
"use strict";

const fs = require("fs");
const path = require("path");

const ROOT_DIR = path.resolve(__dirname, "..");
const DIALOGS_PATH = path.join(ROOT_DIR, "data", "dialogs", "dialogs_v5.json");
const NPC_FAMILIES_PATH = path.join(ROOT_DIR, "data", "npcs", "npc_families_v5.json");
const SECRETS_PATH = path.join(ROOT_DIR, "data", "quests", "secret_missions_v5.json");
const CONFIG_PATH = path.join(ROOT_DIR, "src", "shared", "Config.luau");

const VALID_SCHEMA_VERSIONS = new Set([5, 7]);
const EXPECTED_NPCS = 54;
const MIN_NODES = 275;
const EXPECTED_DIALOG_SECRETS = 9;
const DIALOG_TRIGGER_TYPES = new Set(["dialog_choice", "weather_talk", "time_talk"]);
const EXPECTED_CLUBS = 4;

const VALID_ACTIONS = new Set([
  "none",
  "close",
  "end",
  "give_quest",
  "start_quest",
  "quest_event",
  "quest_talk",
  "record_quest",
  "open_canteen",
  "open_library",
  "open_uniform",
  "open_wardrobe",
  "open_exam",
  "open_duel",
  "open_tournament",
  "open_locker",
  "open_practice",
  "open_quests",
  "open_schedule",
  "open_panel",
  "trivia_reward",
  "give_reward",
  "trigger_secret",
  "npc_affinity",
  "club_info",
  "gift_prompt",
  "mail_hint",
  "drama_help",
]);

const REQUIRED_PLACEHOLDERS = [
  "{nama_npc}",
  "{keluarga}",
  "{aktivitas}",
  "{cuaca}",
  "{waktu}",
];

// Matches claims that Toko Mbak Sati is already finished/open; ignores negated forms.
const KIOSK_OPEN_OR_DONE_RE =
  /(?<!belum )(?<!tidak )(?<!masih belum )\b(sudah selesai|telah selesai|selesai dibangun|sudah jadi|telah jadi|sudah buka|telah buka|resmi buka|kios buka|sudah beroperasi|telah beroperasi|sudah rampung|telah rampung|rampung|siap digunakan|sudah siap|finished|now open|already open)\b/i;

const CONSTRUCTION_CUE_RE =
  /\b(pembangunan|pagar seng|belum selesai|konstruksi|sedang dibangun|proyek|material|renovas\w*|under construction|wip|setengah jadi)\b/i;

function isNonEmptyStr(val) {
  return typeof val === "string" && val.trim().length > 0;
}

function extractClubIds(configSource) {
  const blockMatch = /CLUB_CONFIG\s*=\s*table\.freeze\s*\(\s*\{/.exec(configSource);
  if (!blockMatch) {
    throw new Error("Could not locate CLUB_CONFIG in Config.luau");
  }
  const clubsMatch = /clubs\s*=\s*table\.freeze\s*\(\s*\{/.exec(configSource.slice(blockMatch.index));
  if (!clubsMatch) {
    throw new Error("Could not locate CLUB_CONFIG.clubs in Config.luau");
  }
  const openIdx = blockMatch.index + clubsMatch.index + clubsMatch[0].length - 1;
  let depth = 0;
  let endIdx = -1;
  for (let i = openIdx; i < configSource.length; i++) {
    if (configSource[i] === "{") depth++;
    else if (configSource[i] === "}") {
      depth--;
      if (depth === 0) {
        endIdx = i;
        break;
      }
    }
  }
  if (endIdx === -1) {
    throw new Error("Unclosed CLUB_CONFIG.clubs table in Config.luau");
  }
  const clubsBody = configSource.slice(openIdx + 1, endIdx);
  const ids = new Set();
  const idRe = /\bid\s*=\s*"([a-zA-Z0-9_]+)"/g;
  let m;
  while ((m = idRe.exec(clubsBody)) !== null) {
    ids.add(m[1]);
  }
  return ids;
}

function checkCanon(label, npcId, speaker, text, errors, warnings, checkMissingCue) {
  const refLower = `${npcId} ${speaker} ${text}`.toLowerCase();
  const mentionsSati =
    refLower.includes("toko_mbak_sati") ||
    refLower.includes("toko mbak sati") ||
    refLower.includes("toko sati");
  const isProjectNpc = npcId === "mandor_proyek" || npcId === "tukang_parjo";
  if (!mentionsSati && !isProjectNpc) return;

  const badMatch = KIOSK_OPEN_OR_DONE_RE.exec(text);
  if (badMatch) {
    errors.push(
      `${label} violates Toko Mbak Sati WIP canon with '${badMatch[0]}' (must remain under construction)`
    );
  } else if (checkMissingCue && mentionsSati && !CONSTRUCTION_CUE_RE.test(text)) {
    warnings.push(`${label} mentions Toko Mbak Sati without explicit WIP/construction cue`);
  }
}

function main() {
  const errors = [];
  const warnings = [];

  let dialogs;
  let famData;
  let secretsData;
  let validClubs;

  try {
    dialogs = JSON.parse(fs.readFileSync(DIALOGS_PATH, "utf8"));
  } catch (err) {
    console.error(`ERROR: Failed to read/parse ${DIALOGS_PATH}: ${err.message}`);
    process.exit(1);
  }
  try {
    famData = JSON.parse(fs.readFileSync(NPC_FAMILIES_PATH, "utf8"));
  } catch (err) {
    console.error(`ERROR: Failed to read/parse ${NPC_FAMILIES_PATH}: ${err.message}`);
    process.exit(1);
  }
  try {
    secretsData = JSON.parse(fs.readFileSync(SECRETS_PATH, "utf8"));
  } catch (err) {
    console.error(`ERROR: Failed to read/parse ${SECRETS_PATH}: ${err.message}`);
    process.exit(1);
  }
  try {
    validClubs = extractClubIds(fs.readFileSync(CONFIG_PATH, "utf8"));
  } catch (err) {
    console.error(`ERROR: Failed to parse ${CONFIG_PATH}: ${err.message}`);
    process.exit(1);
  }

  if (validClubs.size !== EXPECTED_CLUBS) {
    errors.push(`Expected ${EXPECTED_CLUBS} clubs in Config.CLUB_CONFIG, found ${validClubs.size}`);
  }

  // Index families & NPCs for cross-checks.
  const familyById = new Map();
  for (const fam of famData.families || []) {
    familyById.set(fam.id, fam);
  }
  const npcById = new Map();
  for (const npc of famData.npcs || []) {
    npcById.set(npc.id, npc);
  }

  // Index secrets.
  const secretById = new Map();
  const dialogTriggerableSecrets = new Set();
  for (const mission of secretsData.missions || []) {
    secretById.set(mission.id, mission);
    if (DIALOG_TRIGGER_TYPES.has(mission.triggerType)) {
      dialogTriggerableSecrets.add(mission.id);
    }
  }
  if (dialogTriggerableSecrets.size !== EXPECTED_DIALOG_SECRETS) {
    errors.push(
      `Expected ${EXPECTED_DIALOG_SECRETS} dialog-triggerable secrets in secret_missions_v5.json, found ${dialogTriggerableSecrets.size}`
    );
  }

  // Schema & node count checks.
  if (!VALID_SCHEMA_VERSIONS.has(dialogs.schema_version)) {
    errors.push(`schema_version must be 5 or 7, got ${JSON.stringify(dialogs.schema_version)}`);
  }

  const startNodes = dialogs.start_nodes && typeof dialogs.start_nodes === "object" ? dialogs.start_nodes : {};
  const nodes = Array.isArray(dialogs.nodes) ? dialogs.nodes : [];
  if (nodes.length < MIN_NODES) {
    errors.push(`Expected >= ${MIN_NODES} dialog nodes, got ${nodes.length}`);
  }

  // Pass 1: index nodes, validate fields, actions, secrets, clubs, trivia, canon.
  const nodesById = new Map();
  const edges = new Map();
  const revEdges = new Map();
  const terminalNodes = new Set();
  const nodesByNpc = new Map();
  const triviaArgs = new Map();
  const triggeredSecrets = new Set();
  const referencedClubs = new Set();
  const actionCounts = new Map();
  let totalChoices = 0;
  let deadEnds = 0;
  let brokenNextLinks = 0;
  let crossNpcLinks = 0;

  const validateAction = (clabel, npcId, actionType, actionArg) => {
    if (!isNonEmptyStr(actionType) || !VALID_ACTIONS.has(actionType)) {
      errors.push(`${clabel} has invalid action '${actionType}'`);
      return;
    }
    actionCounts.set(actionType, (actionCounts.get(actionType) || 0) + 1);

    if (actionType === "trigger_secret") {
      if (!isNonEmptyStr(actionArg)) {
        errors.push(`${clabel} trigger_secret missing actionArg/arg`);
      } else {
        const secret = secretById.get(actionArg);
        if (!secret) {
          errors.push(`${clabel} trigger_secret references unknown secret '${actionArg}'`);
        } else {
          if (!DIALOG_TRIGGER_TYPES.has(secret.triggerType)) {
            errors.push(`${clabel} trigger_secret '${actionArg}' has triggerType '${secret.triggerType}', not dialog-triggered`);
          }
          if (secret.npcId && secret.npcId !== npcId) {
            warnings.push(
              `${clabel} trigger_secret '${actionArg}' triggered by '${npcId}', mission lists npcId='${secret.npcId}'`
            );
          }
          triggeredSecrets.add(actionArg);
        }
      }
    } else if (actionType === "club_info") {
      if (!isNonEmptyStr(actionArg)) {
        errors.push(`${clabel} club_info missing actionArg/arg`);
      } else if (!validClubs.has(actionArg)) {
        errors.push(`${clabel} club_info references unknown club '${actionArg}'`);
      } else {
        referencedClubs.add(actionArg);
      }
    } else if (actionType === "trivia_reward") {
      if (!isNonEmptyStr(actionArg)) {
        errors.push(`${clabel} trivia_reward missing actionArg/arg`);
      } else if (triviaArgs.has(actionArg)) {
        errors.push(`${clabel} duplicate trivia_reward arg '${actionArg}' (already in ${triviaArgs.get(actionArg)})`);
      } else {
        triviaArgs.set(actionArg, clabel);
      }
    }
  };

  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    if (!node || typeof node !== "object" || !isNonEmptyStr(node.id)) {
      errors.push(`nodes[${i}] missing valid id`);
      continue;
    }
    const nid = node.id.trim();
    if (nodesById.has(nid)) {
      errors.push(`Duplicate node id '${nid}'`);
      continue;
    }
    nodesById.set(nid, node);
    edges.set(nid, []);
    revEdges.set(nid, []);

    const npcId = isNonEmptyStr(node.npcId) ? node.npcId.trim() : "";
    const speaker = isNonEmptyStr(node.speaker) ? node.speaker.trim() : "";
    const text = isNonEmptyStr(node.text) ? node.text.trim() : "";
    if (!npcId) errors.push(`node '${nid}' missing npcId`);
    if (!speaker) errors.push(`node '${nid}' missing speaker`);
    if (!text) errors.push(`node '${nid}' missing text`);

    if (npcId) {
      if (!nodesByNpc.has(npcId)) nodesByNpc.set(npcId, []);
      nodesByNpc.get(npcId).push(node);
    }

    checkCanon(`node '${nid}'`, npcId, speaker, text, errors, warnings, true);

    const choices = Array.isArray(node.choices) ? node.choices : null;
    if (!choices) {
      errors.push(`node '${nid}'.choices must be an array`);
      deadEnds++;
      continue;
    }
    if (choices.length === 0) {
      deadEnds++;
      errors.push(`node '${nid}' is a dead-end (0 choices)`);
      continue;
    }

    const seenChoiceIds = new Set();
    for (let cidx = 0; cidx < choices.length; cidx++) {
      const choice = choices[cidx];
      const clabel = `node '${nid}'.choices[${cidx}]`;
      if (!choice || typeof choice !== "object") {
        errors.push(`${clabel} must be an object`);
        continue;
      }
      totalChoices++;
      const cid = isNonEmptyStr(choice.id) ? choice.id.trim() : "";
      if (!cid) {
        errors.push(`${clabel} missing id`);
      } else if (seenChoiceIds.has(cid)) {
        errors.push(`node '${nid}' has duplicate choice id '${cid}'`);
      } else {
        seenChoiceIds.add(cid);
      }

      const ctext = isNonEmptyStr(choice.text) ? choice.text.trim() : "";
      if (!ctext) errors.push(`${clabel} missing text`);
      else checkCanon(`${clabel}`, npcId, speaker, ctext, errors, warnings, false);

      if (choice.action !== undefined && choice.action !== null) {
        validateAction(`${clabel}.action`, npcId, choice.action, choice.actionArg);
      }
      if (choice.actions !== undefined) {
        if (!Array.isArray(choice.actions)) {
          errors.push(`${clabel}.actions must be an array`);
        } else {
          for (let aidx = 0; aidx < choice.actions.length; aidx++) {
            const act = choice.actions[aidx];
            if (!act || typeof act !== "object") {
              errors.push(`${clabel}.actions[${aidx}] must be an object`);
              continue;
            }
            validateAction(`${clabel}.actions[${aidx}]`, npcId, act.type, act.arg);
          }
        }
      }

      if (choice.nextNodeId === null) {
        terminalNodes.add(nid);
      }
    }
  }

  // Pass 2: validate start_nodes against all 54 NPCs from npc_families_v5.json.
  const validStarts = [];
  const startKeys = Object.keys(startNodes);
  for (const npcId of npcById.keys()) {
    if (!Object.prototype.hasOwnProperty.call(startNodes, npcId)) {
      errors.push(`start_nodes is missing NPC '${npcId}'`);
    }
  }
  for (const npcId of startKeys) {
    if (!npcById.has(npcId)) {
      errors.push(`start_nodes contains unknown NPC '${npcId}'`);
    }
    const targetId = startNodes[npcId];
    if (!isNonEmptyStr(targetId)) {
      errors.push(`start_nodes['${npcId}'] must be a non-empty string`);
      continue;
    }
    const targetNode = nodesById.get(targetId);
    if (!targetNode) {
      errors.push(`start_nodes['${npcId}'] points to missing node '${targetId}'`);
      continue;
    }
    if (targetNode.npcId !== npcId) {
      errors.push(`start_nodes['${npcId}'] points to '${targetId}' whose npcId is '${targetNode.npcId}'`);
    }
    validStarts.push(targetId);
  }
  if (npcById.size !== EXPECTED_NPCS) {
    errors.push(`Expected ${EXPECTED_NPCS} NPCs in npc_families_v5.json, got ${npcById.size}`);
  }

  // Pass 3: validate nextNodeId links & build forward/reverse graphs.
  for (const [nid, node] of nodesById.entries()) {
    for (const choice of Array.isArray(node.choices) ? node.choices : []) {
      if (!choice || typeof choice !== "object" || choice.nextNodeId === null) continue;
      if (!isNonEmptyStr(choice.nextNodeId)) {
        brokenNextLinks++;
        errors.push(`node '${nid}' choice '${choice.id}' has invalid nextNodeId ${JSON.stringify(choice.nextNodeId)}`);
        continue;
      }
      const nextNode = nodesById.get(choice.nextNodeId);
      if (!nextNode) {
        brokenNextLinks++;
        errors.push(`node '${nid}' choice '${choice.id}' has broken nextNodeId '${choice.nextNodeId}'`);
        continue;
      }
      if (nextNode.npcId !== node.npcId) {
        crossNpcLinks++;
        errors.push(
          `node '${nid}' (${node.npcId}) choice '${choice.id}' crosses to '${choice.nextNodeId}' (${nextNode.npcId})`
        );
      }
      edges.get(nid).push(choice.nextNodeId);
      revEdges.get(choice.nextNodeId).push(nid);
    }
  }

  // Pass 4: forward BFS from start_nodes for orphans.
  const visited = new Set();
  const queue = [];
  for (const startId of validStarts) {
    if (!visited.has(startId)) {
      visited.add(startId);
      queue.push(startId);
    }
  }
  let head = 0;
  while (head < queue.length) {
    const cur = queue[head++];
    for (const nextId of edges.get(cur) || []) {
      if (!visited.has(nextId)) {
        visited.add(nextId);
        queue.push(nextId);
      }
    }
  }
  const orphans = [...nodesById.keys()].filter((nid) => !visited.has(nid));
  for (const orphanId of orphans) {
    errors.push(`Orphan unreachable dialog node '${orphanId}'`);
  }

  // Pass 5: reverse BFS from terminal nodes (nextNodeId === null) to catch inescapable loops.
  const canExit = new Set(terminalNodes);
  const revQueue = [...terminalNodes];
  let rHead = 0;
  while (rHead < revQueue.length) {
    const cur = revQueue[rHead++];
    for (const prevId of revEdges.get(cur) || []) {
      if (!canExit.has(prevId)) {
        canExit.add(prevId);
        revQueue.push(prevId);
      }
    }
  }
  const trappedNodes = [...visited].filter((nid) => !canExit.has(nid));
  for (const tid of trappedNodes) {
    errors.push(`Node '${tid}' has no path to a closing choice (nextNodeId: null)`);
  }

  // Verify all 9 dialog-triggerable secrets are wired in dialogs_v5.json.
  for (const sid of dialogTriggerableSecrets) {
    if (!triggeredSecrets.has(sid)) {
      errors.push(`Dialog-triggerable secret '${sid}' is never triggered by any dialog choice`);
    }
  }
  if (triggeredSecrets.size !== EXPECTED_DIALOG_SECRETS) {
    errors.push(`Expected ${EXPECTED_DIALOG_SECRETS} unique trigger_secret IDs, got ${triggeredSecrets.size}`);
  }

  // Verify all 4 clubs referenced.
  for (const cid of validClubs) {
    if (!referencedClubs.has(cid)) {
      warnings.push(`Club '${cid}' is not referenced by any club_info dialog choice`);
    }
  }

  // Verify all 54 NPCs reference required placeholders (and note family name coverage).
  let fullPlaceholderNpcs = 0;
  let familyNameRefNpcs = 0;
  for (const [npcId, npc] of npcById.entries()) {
    const npcNodes = nodesByNpc.get(npcId) || [];
    const combinedText = npcNodes.map((n) => n.text || "").join("\n");
    const missing = REQUIRED_PLACEHOLDERS.filter((ph) => !combinedText.includes(ph));
    const fam = familyById.get(npc.familyId);
    const hasFamilyRef =
      combinedText.includes("{keluarga}") || (fam && combinedText.includes(fam.surname));
    if (hasFamilyRef) familyNameRefNpcs++;
    if (missing.length === 0) {
      fullPlaceholderNpcs++;
    } else {
      errors.push(`NPC '${npcId}' missing dialog placeholders: ${missing.join(", ")}`);
    }
  }

  console.log(
    `Summary: schema=${dialogs.schema_version} startNpcs=${startKeys.length}/${npcById.size} ` +
      `nodes=${nodesById.size} (min=${MIN_NODES}) choices=${totalChoices} ` +
      `orphans=${orphans.length} brokenNext=${brokenNextLinks} crossNpc=${crossNpcLinks} ` +
      `deadEnds=${deadEnds} trapped=${trappedNodes.length} | ` +
      `secrets=${triggeredSecrets.size}/${dialogTriggerableSecrets.size} ` +
      `clubs=${referencedClubs.size}/${validClubs.size} trivia=${triviaArgs.size} ` +
      `placeholders=${fullPlaceholderNpcs}/${npcById.size} familyRefs=${familyNameRefNpcs}/${npcById.size} | ` +
      `errors=${errors.length} warnings=${warnings.length}`
  );
  console.log(`Triggered secrets (${triggeredSecrets.size}): ${[...triggeredSecrets].sort().join(", ")}`);
  console.log(`Club info refs (${referencedClubs.size}): ${[...referencedClubs].sort().join(", ")}`);
  console.log(
    `Action counts: ${[...actionCounts.entries()]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([k, v]) => `${k}=${v}`)
      .join(", ")}`
  );

  for (const w of warnings) console.log(`WARN: ${w}`);
  for (const e of errors) console.log(`ERROR: ${e}`);

  if (errors.length > 0) {
    console.log("FAIL: dialogs_v5 validation failed");
    process.exit(1);
  }
  console.log("PASS: dialogs_v5 validation succeeded");
}

main();
