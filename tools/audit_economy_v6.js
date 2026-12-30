#!/usr/bin/env node
'use strict';

const fs = require('fs');
const path = require('path');

const ROOT_DIR = path.resolve(__dirname, '..');
const CONFIG_PATH = path.join(ROOT_DIR, 'src', 'shared', 'Config.luau');
const ECON_DATA_PATH = path.join(ROOT_DIR, 'data', 'economy', 'v6_economy_data.json');

const EXPECTED_CROP_COUNT = 8;
const EXPECTED_KOPERASI_COUNT = 14;
const EXPECTED_RECIPE_COUNT = 10;
const EXPECTED_DELIVERY_TEMPLATES = 20;

const MIN_CROP_GROW_SEC = 15;
const MAX_CROP_ROI_PER_MIN = 120;
const MAX_RAIN_WARM_BONUS_MULT = 1.5;
const MIN_DELIVERY_SPEED_MPS = 8.0;
const MIN_DELIVERY_COOLDOWN_SEC = 15;

const ROBUX_KEY_RE = /robux|gamepass|devproduct|productid|passid|monetization/i;

function stripLuauComments(src) {
  let out = '';
  let i = 0;
  const n = src.length;

  while (i < n) {
    const ch = src[i];
    if (ch === '"' || ch === "'") {
      const quote = ch;
      out += ch;
      i++;
      while (i < n) {
        out += src[i];
        if (src[i] === '\\' && i + 1 < n) {
          out += src[i + 1];
          i += 2;
          continue;
        }
        if (src[i] === quote) {
          i++;
          break;
        }
        i++;
      }
      continue;
    }

    if (ch === '-' && src[i + 1] === '-') {
      if (src[i + 2] === '[') {
        let j = i + 3;
        while (j < n && src[j] === '=') j++;
        if (src[j] === '[') {
          const close = ']' + '='.repeat(j - i - 3) + ']';
          const end = src.indexOf(close, j + 1);
          i = end === -1 ? n : end + close.length;
          out += ' ';
          continue;
        }
      }
      const nl = src.indexOf('\n', i);
      i = nl === -1 ? n : nl + 1;
      out += '\n';
      continue;
    }

    out += ch;
    i++;
  }

  return out;
}

function skipWs(src, i) {
  while (i < src.length && /\s/.test(src[i])) i++;
  return i;
}

function parseLuauString(src, i) {
  const quote = src[i++];
  let value = '';
  while (i < src.length) {
    const ch = src[i++];
    if (ch === '\\' && i < src.length) {
      const esc = src[i++];
      if (esc === 'n') value += '\n';
      else if (esc === 't') value += '\t';
      else if (esc === 'r') value += '\r';
      else value += esc;
      continue;
    }
    if (ch === quote) return { value, next: i };
    value += ch;
  }
  throw new Error('Unterminated string literal in Config.luau');
}

function skipLuauTypeCast(src, i) {
  let j = skipWs(src, i);
  if (!src.startsWith('::', j)) return i;
  j += 2;
  let depth = 0;
  while (j < src.length) {
    const ch = src[j];
    if (ch === '"' || ch === "'") {
      j = parseLuauString(src, j).next;
      continue;
    }
    if (ch === '{' || ch === '(' || ch === '<') depth++;
    else if (ch === '}' || ch === ')' || ch === '>') {
      if (depth === 0) return j;
      depth--;
    } else if (depth === 0 && (ch === ',' || ch === ';')) {
      return j;
    }
    j++;
  }
  return j;
}

function parseLuauValue(src, i) {
  const res = parseLuauAtom(src, i);
  return { value: res.value, next: skipLuauTypeCast(src, res.next) };
}

function parseLuauAtom(src, i) {
  i = skipWs(src, i);

  if (src.startsWith('table.freeze', i)) {
    let j = skipWs(src, i + 'table.freeze'.length);
    if (src[j] === '(') {
      const inner = parseLuauValue(src, j + 1);
      j = skipWs(src, inner.next);
      if (src[j] !== ')') throw new Error(`Expected ')' after table.freeze at offset ${j}`);
      return { value: inner.value, next: j + 1 };
    }
  }

  const ch = src[i];
  if (ch === '{') return parseLuauTable(src, i);
  if (ch === '"' || ch === "'") return parseLuauString(src, i);

  if (src.startsWith('true', i) && !/\w/.test(src[i + 4] || '')) {
    return { value: true, next: i + 4 };
  }
  if (src.startsWith('false', i) && !/\w/.test(src[i + 5] || '')) {
    return { value: false, next: i + 5 };
  }
  if (src.startsWith('nil', i) && !/\w/.test(src[i + 3] || '')) {
    return { value: null, next: i + 3 };
  }

  const numMatch = src.slice(i).match(/^-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/);
  if (numMatch) {
    return { value: Number(numMatch[0]), next: i + numMatch[0].length };
  }

  const identMatch = src.slice(i).match(/^[A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*/);
  if (identMatch) {
    return { value: identMatch[0], next: i + identMatch[0].length };
  }

  throw new Error(`Unexpected token '${src.slice(i, i + 16)}' at offset ${i}`);
}

function parseLuauTable(src, i) {
  i++; // skip '{'
  const arrayEntries = [];
  const mapEntries = Object.create(null);
  let hasKeys = false;

  while (i < src.length) {
    i = skipWs(src, i);
    if (src[i] === '}') {
      i++;
      return { value: hasKeys ? mapEntries : arrayEntries, next: i };
    }

    // [expr] = val
    if (src[i] === '[') {
      const key = parseLuauValue(src, i + 1);
      i = skipWs(src, key.next);
      if (src[i] !== ']') throw new Error(`Expected ']' at offset ${i}`);
      i = skipWs(src, i + 1);
      if (src[i] !== '=') throw new Error(`Expected '=' after ']' at offset ${i}`);
      const val = parseLuauValue(src, i + 1);
      mapEntries[String(key.value)] = val.value;
      hasKeys = true;
      i = val.next;
    } else {
      const keyMatch = src.slice(i).match(/^([A-Za-z_]\w*)\s*=(?!=)/);
      if (keyMatch) {
        const val = parseLuauValue(src, i + keyMatch[0].length);
        mapEntries[keyMatch[1]] = val.value;
        hasKeys = true;
        i = val.next;
      } else {
        const val = parseLuauValue(src, i);
        arrayEntries.push(val.value);
        i = val.next;
      }
    }

    i = skipWs(src, i);
    if (src[i] === ',' || src[i] === ';') i++;
  }

  throw new Error('Unterminated table literal in Config.luau');
}

function extractConfigTable(code, name) {
  const re = new RegExp(`\\b${name}\\s*=\\s*(?:table\\.freeze\\s*\\(\\s*)?\\{`);
  const match = re.exec(code);
  if (!match) return null;
  const openBraceIdx = match.index + match[0].length - 1;
  return parseLuauTable(code, openBraceIdx).value;
}

function isFiniteNum(v) {
  return typeof v === 'number' && Number.isFinite(v);
}

function isNonEmptyStr(v) {
  return typeof v === 'string' && v.trim().length > 0;
}

function findRobuxKeys(obj, prefix, out = []) {
  if (!obj || typeof obj !== 'object') return out;
  if (Array.isArray(obj)) {
    obj.forEach((item, idx) => findRobuxKeys(item, `${prefix}[${idx}]`, out));
    return out;
  }
  for (const [k, v] of Object.entries(obj)) {
    const pathKey = prefix ? `${prefix}.${k}` : k;
    if (ROBUX_KEY_RE.test(k)) out.push(pathKey);
    if (v && typeof v === 'object') findRobuxKeys(v, pathKey, out);
  }
  return out;
}

function main() {
  const errors = [];
  const infos = [];

  if (!fs.existsSync(CONFIG_PATH)) {
    console.error(`FAIL: missing ${CONFIG_PATH}`);
    process.exit(1);
  }

  const rawConfig = fs.readFileSync(CONFIG_PATH, 'utf8');
  const code = stripLuauComments(rawConfig);

  let farm, koperasi, kitchen, delivery, playground, fishing;
  try {
    farm = extractConfigTable(code, 'FARM_CONFIG');
    koperasi = extractConfigTable(code, 'KOPERASI_CONFIG');
    kitchen = extractConfigTable(code, 'KITCHEN_CONFIG');
    delivery = extractConfigTable(code, 'DELIVERY_CONFIG');
    playground = extractConfigTable(code, 'PLAYGROUND_CONFIG');
    fishing = extractConfigTable(code, 'FISHING_CONFIG');
  } catch (err) {
    console.error(`FAIL: failed to parse Config.luau: ${err.message}`);
    process.exit(1);
  }

  for (const [name, tbl] of [
    ['FARM_CONFIG', farm],
    ['KOPERASI_CONFIG', koperasi],
    ['KITCHEN_CONFIG', kitchen],
    ['DELIVERY_CONFIG', delivery],
    ['PLAYGROUND_CONFIG', playground],
    ['FISHING_CONFIG', fishing],
  ]) {
    if (!tbl || typeof tbl !== 'object') errors.push(`Missing required table: ${name}`);
  }

  const cropSellMap = new Map();
  const fishValueMap = new Map();

  // 1. FARM_CONFIG
  if (farm) {
    const crops = Array.isArray(farm.crops) ? farm.crops : [];
    const waterMult = isFiniteNum(farm.waterSpeedMult) ? farm.waterSpeedMult : NaN;
    if (!isFiniteNum(farm.plotCount) || !Number.isInteger(farm.plotCount) || farm.plotCount <= 0) {
      errors.push(`FARM_CONFIG.plotCount must be a positive integer (got ${farm.plotCount})`);
    }
    if (!isFiniteNum(waterMult) || waterMult < 1) {
      errors.push(`FARM_CONFIG.waterSpeedMult must be finite >= 1 (got ${farm.waterSpeedMult})`);
    }
    if (crops.length !== EXPECTED_CROP_COUNT) {
      errors.push(`FARM_CONFIG.crops expected ${EXPECTED_CROP_COUNT} crops, got ${crops.length}`);
    }

    const seen = new Set();
    let maxRoi = 0;
    let maxWateredRoi = 0;
    for (const crop of crops) {
      const id = crop?.id;
      if (!isNonEmptyStr(id)) {
        errors.push(`FARM_CONFIG.crops entry missing valid id`);
        continue;
      }
      if (seen.has(id)) errors.push(`FARM_CONFIG duplicate crop id '${id}'`);
      seen.add(id);

      if (!isNonEmptyStr(crop.name)) errors.push(`Crop '${id}' missing valid name`);
      if (!isFiniteNum(crop.seedCost) || crop.seedCost <= 0) {
        errors.push(`Crop '${id}': seedCost must be finite > 0 (got ${crop.seedCost})`);
      }
      if (!isFiniteNum(crop.sellValue) || crop.sellValue <= crop.seedCost) {
        errors.push(
          `Crop '${id}': sellValue (${crop.sellValue}) must be > seedCost (${crop.seedCost})`
        );
      }
      if (!isFiniteNum(crop.growSec) || crop.growSec < MIN_CROP_GROW_SEC) {
        errors.push(
          `Crop '${id}': growSec (${crop.growSec}) must be finite >= ${MIN_CROP_GROW_SEC}`
        );
      }
      if (!isFiniteNum(crop.xpValue) || crop.xpValue < 0) {
        errors.push(`Crop '${id}': xpValue must be finite >= 0 (got ${crop.xpValue})`);
      }

      if (
        isFiniteNum(crop.seedCost) &&
        isFiniteNum(crop.sellValue) &&
        isFiniteNum(crop.growSec) &&
        crop.growSec > 0
      ) {
        const profit = crop.sellValue - crop.seedCost;
        const roiPerMin = (profit / crop.growSec) * 60;
        const wateredRoiPerMin = isFiniteNum(waterMult) && waterMult > 0 ? roiPerMin * waterMult : roiPerMin;
        maxRoi = Math.max(maxRoi, roiPerMin);
        maxWateredRoi = Math.max(maxWateredRoi, wateredRoiPerMin);
        if (roiPerMin > MAX_CROP_ROI_PER_MIN || wateredRoiPerMin > MAX_CROP_ROI_PER_MIN) {
          errors.push(
            `Crop '${id}': ROI/min exceeds ${MAX_CROP_ROI_PER_MIN} ` +
              `(base ${roiPerMin.toFixed(2)}, watered ${wateredRoiPerMin.toFixed(2)})`
          );
        }
        cropSellMap.set(id, crop.sellValue);
      }
    }
    infos.push(
      `FARM_CONFIG: ${crops.length} crops, max ROI/min base=${maxRoi.toFixed(2)}, ` +
        `watered=${maxWateredRoi.toFixed(2)} (limit ${MAX_CROP_ROI_PER_MIN})`
    );
  }

  // Fish reference map from FISHING_CONFIG.species
  if (fishing && Array.isArray(fishing.species)) {
    for (const sp of fishing.species) {
      if (isNonEmptyStr(sp?.id) && isFiniteNum(sp.coinValue) && sp.coinValue >= 0) {
        fishValueMap.set(sp.id, sp.coinValue);
      }
    }
  }

  // 2. KOPERASI_CONFIG
  if (koperasi) {
    const items = Array.isArray(koperasi.items) ? koperasi.items : [];
    const maxXpBonus = koperasi.maxStudyXpBonus;
    if (!isFiniteNum(maxXpBonus) || maxXpBonus <= 0) {
      errors.push(`KOPERASI_CONFIG.maxStudyXpBonus must be finite > 0 (got ${maxXpBonus})`);
    }
    if (items.length !== EXPECTED_KOPERASI_COUNT) {
      errors.push(
        `KOPERASI_CONFIG.items expected ${EXPECTED_KOPERASI_COUNT} items, got ${items.length}`
      );
    }

    const robuxKeys = findRobuxKeys(koperasi, 'KOPERASI_CONFIG');
    for (const rk of robuxKeys) {
      errors.push(`KOPERASI_CONFIG contains forbidden Robux/monetization field '${rk}'`);
    }

    const seen = new Set();
    let totalXpBonus = 0;
    for (const item of items) {
      const id = item?.id;
      if (!isNonEmptyStr(id)) {
        errors.push(`KOPERASI_CONFIG.items entry missing valid id`);
        continue;
      }
      if (seen.has(id)) errors.push(`KOPERASI_CONFIG duplicate item id '${id}'`);
      seen.add(id);

      if (!isNonEmptyStr(item.name)) errors.push(`Koperasi item '${id}' missing valid name`);
      if (!isFiniteNum(item.coinPrice) || item.coinPrice <= 0) {
        errors.push(`Koperasi item '${id}': coinPrice must be finite > 0 (got ${item.coinPrice})`);
      }
      if (!isFiniteNum(item.xpBonus) || item.xpBonus < 0) {
        errors.push(`Koperasi item '${id}': xpBonus must be finite >= 0 (got ${item.xpBonus})`);
      } else {
        totalXpBonus += item.xpBonus;
        if (isFiniteNum(maxXpBonus) && item.xpBonus > maxXpBonus) {
          errors.push(
            `Koperasi item '${id}': xpBonus (${item.xpBonus}) exceeds maxStudyXpBonus (${maxXpBonus})`
          );
        }
      }
      if (!isFiniteNum(item.coinBonus) || item.coinBonus < 0) {
        errors.push(`Koperasi item '${id}': coinBonus must be finite >= 0 (got ${item.coinBonus})`);
      }
    }
    infos.push(
      `KOPERASI_CONFIG: ${items.length} items, Koin-only, ${robuxKeys.length} Robux fields, ` +
        `sum(xpBonus)=${totalXpBonus.toFixed(2)} (server cap=${maxXpBonus})`
    );
  }

  // 3. KITCHEN_CONFIG
  if (kitchen) {
    const recipes = Array.isArray(kitchen.recipes) ? kitchen.recipes : [];
    const rainMult = kitchen.rainWarmBonusMult;
    if (!isFiniteNum(kitchen.buffDurationSec) || kitchen.buffDurationSec <= 0) {
      errors.push(
        `KITCHEN_CONFIG.buffDurationSec must be finite > 0 (got ${kitchen.buffDurationSec})`
      );
    }
    if (!isFiniteNum(rainMult) || rainMult < 1 || rainMult > MAX_RAIN_WARM_BONUS_MULT) {
      errors.push(
        `KITCHEN_CONFIG.rainWarmBonusMult (${rainMult}) must be in [1, ${MAX_RAIN_WARM_BONUS_MULT}]`
      );
    }
    if (recipes.length !== EXPECTED_RECIPE_COUNT) {
      errors.push(
        `KITCHEN_CONFIG.recipes expected ${EXPECTED_RECIPE_COUNT} recipes, got ${recipes.length}`
      );
    }

    const seen = new Set();
    let minProfit = Infinity;
    for (const recipe of recipes) {
      const id = recipe?.id;
      if (!isNonEmptyStr(id)) {
        errors.push(`KITCHEN_CONFIG.recipes entry missing valid id`);
        continue;
      }
      if (seen.has(id)) errors.push(`KITCHEN_CONFIG duplicate recipe id '${id}'`);
      seen.add(id);

      if (!isNonEmptyStr(recipe.name)) errors.push(`Recipe '${id}' missing valid name`);
      if (!isFiniteNum(recipe.baseCoinCost) || recipe.baseCoinCost < 0) {
        errors.push(
          `Recipe '${id}': baseCoinCost must be finite >= 0 (got ${recipe.baseCoinCost})`
        );
      }
      if (!isFiniteNum(recipe.sellValue) || recipe.sellValue <= 0) {
        errors.push(`Recipe '${id}': sellValue must be finite > 0 (got ${recipe.sellValue})`);
      }
      if (!isFiniteNum(recipe.xpValue) || recipe.xpValue < 0) {
        errors.push(`Recipe '${id}': xpValue must be finite >= 0 (got ${recipe.xpValue})`);
      }
      if (!isFiniteNum(recipe.speedBuff) || recipe.speedBuff < 0) {
        errors.push(`Recipe '${id}': speedBuff must be finite >= 0 (got ${recipe.speedBuff})`);
      }

      let ingredientValue = 0;
      let validIngredients = true;

      const crops = recipe.cropIngredients;
      if (crops && typeof crops === 'object' && !Array.isArray(crops)) {
        for (const [cropId, qty] of Object.entries(crops)) {
          if (!cropSellMap.has(cropId)) {
            errors.push(`Recipe '${id}': invalid crop ingredient '${cropId}'`);
            validIngredients = false;
            continue;
          }
          if (!isFiniteNum(qty) || !Number.isInteger(qty) || qty <= 0) {
            errors.push(`Recipe '${id}': crop '${cropId}' qty must be integer > 0 (got ${qty})`);
            validIngredients = false;
            continue;
          }
          ingredientValue += cropSellMap.get(cropId) * qty;
        }
      }

      const fish = recipe.fishIngredients;
      if (fish && typeof fish === 'object' && !Array.isArray(fish)) {
        for (const [fishId, qty] of Object.entries(fish)) {
          if (!fishValueMap.has(fishId)) {
            errors.push(`Recipe '${id}': invalid fish ingredient '${fishId}'`);
            validIngredients = false;
            continue;
          }
          if (!isFiniteNum(qty) || !Number.isInteger(qty) || qty <= 0) {
            errors.push(`Recipe '${id}': fish '${fishId}' qty must be integer > 0 (got ${qty})`);
            validIngredients = false;
            continue;
          }
          ingredientValue += fishValueMap.get(fishId) * qty;
        }
      }

      if (validIngredients && isFiniteNum(recipe.baseCoinCost) && isFiniteNum(recipe.sellValue)) {
        const totalCost = recipe.baseCoinCost + ingredientValue;
        const profit = recipe.sellValue - totalCost;
        minProfit = Math.min(minProfit, profit);
        if (profit <= 0) {
          errors.push(
            `Recipe '${id}': non-positive ROI (sellValue=${recipe.sellValue}, ` +
              `baseCoinCost=${recipe.baseCoinCost}, ingredientValue=${ingredientValue}, profit=${profit})`
          );
        }
      }
    }
    infos.push(
      `KITCHEN_CONFIG: ${recipes.length} recipes, min profit=${minProfit === Infinity ? 'n/a' : minProfit} ` +
        `koin, rainWarmBonusMult=${rainMult} (limit ${MAX_RAIN_WARM_BONUS_MULT})`
    );
  }

  // 4. DELIVERY_CONFIG & PLAYGROUND_CONFIG
  if (delivery) {
    if (!isFiniteNum(delivery.minTravelSpeedMps) || delivery.minTravelSpeedMps < MIN_DELIVERY_SPEED_MPS) {
      errors.push(
        `DELIVERY_CONFIG.minTravelSpeedMps (${delivery.minTravelSpeedMps}) must be finite >= ${MIN_DELIVERY_SPEED_MPS}`
      );
    }
    if (!isFiniteNum(delivery.jobCooldownSec) || delivery.jobCooldownSec < MIN_DELIVERY_COOLDOWN_SEC) {
      errors.push(
        `DELIVERY_CONFIG.jobCooldownSec (${delivery.jobCooldownSec}) must be finite >= ${MIN_DELIVERY_COOLDOWN_SEC}`
      );
    }
    if (!isFiniteNum(delivery.baseRewardCoins) || delivery.baseRewardCoins <= 0) {
      errors.push(
        `DELIVERY_CONFIG.baseRewardCoins (${delivery.baseRewardCoins}) must be finite > 0`
      );
    }
    if (!isFiniteNum(delivery.baseRewardXp) || delivery.baseRewardXp <= 0) {
      errors.push(`DELIVERY_CONFIG.baseRewardXp (${delivery.baseRewardXp}) must be finite > 0`);
    }
    if (!isFiniteNum(delivery.comboBonusCap) || delivery.comboBonusCap < 0) {
      errors.push(`DELIVERY_CONFIG.comboBonusCap (${delivery.comboBonusCap}) must be finite >= 0`);
    }
    if (!isFiniteNum(delivery.maxCombo) || !Number.isInteger(delivery.maxCombo) || delivery.maxCombo < 1) {
      errors.push(`DELIVERY_CONFIG.maxCombo (${delivery.maxCombo}) must be integer >= 1`);
    }
    infos.push(
      `DELIVERY_CONFIG: reward=${delivery.baseRewardCoins} koin/${delivery.baseRewardXp} xp, ` +
        `cooldown=${delivery.jobCooldownSec}s, minTravelSpeedMps=${delivery.minTravelSpeedMps}`
    );
  }

  if (playground) {
    if (!isFiniteNum(playground.cooldownSec) || playground.cooldownSec <= 0) {
      errors.push(`PLAYGROUND_CONFIG.cooldownSec (${playground.cooldownSec}) must be finite > 0`);
    }
    for (const field of ['rewardCoins', 'rewardXp', 'clubPoints']) {
      if (!isFiniteNum(playground[field]) || playground[field] < 0) {
        errors.push(`PLAYGROUND_CONFIG.${field} (${playground[field]}) must be finite >= 0`);
      }
    }
    infos.push(
      `PLAYGROUND_CONFIG: cooldown=${playground.cooldownSec}s, reward=${playground.rewardCoins} koin/` +
        `${playground.rewardXp} xp/${playground.clubPoints} club pts`
    );
  }

  // 5. Optional data/economy/v6_economy_data.json
  if (!fs.existsSync(ECON_DATA_PATH)) {
    infos.push('v6_economy_data.json: [SKIP] not present yet (will validate 20 delivery templates once created)');
  } else {
    let data;
    try {
      data = JSON.parse(fs.readFileSync(ECON_DATA_PATH, 'utf8'));
    } catch (err) {
      errors.push(`v6_economy_data.json: invalid JSON (${err.message})`);
    }
    if (data !== undefined) {
      const robuxKeys = findRobuxKeys(data, 'v6_economy_data.json');
      for (const rk of robuxKeys) {
        errors.push(`v6_economy_data.json contains forbidden Robux/monetization field '${rk}'`);
      }

      const templates = Array.isArray(data)
        ? data
        : data?.deliveryTemplates ?? data?.delivery_templates ?? data?.deliveries ?? data?.templates;

      if (!Array.isArray(templates)) {
        errors.push(
          'v6_economy_data.json: missing delivery templates array ' +
            '(expected deliveryTemplates / delivery_templates / deliveries / templates)'
        );
      } else {
        if (templates.length !== EXPECTED_DELIVERY_TEMPLATES) {
          errors.push(
            `v6_economy_data.json: expected ${EXPECTED_DELIVERY_TEMPLATES} delivery templates, got ${templates.length}`
          );
        }
        const seen = new Set();
        const descKeys = ['title', 'label', 'name', 'item', 'itemLabel', 'description', 'from', 'to', 'origin', 'destination'];
        templates.forEach((tpl, idx) => {
          if (!tpl || typeof tpl !== 'object' || Array.isArray(tpl)) {
            errors.push(`v6_economy_data.json templates[${idx}]: must be an object`);
            return;
          }
          if (!isNonEmptyStr(tpl.id)) {
            errors.push(`v6_economy_data.json templates[${idx}]: missing valid id`);
          } else if (seen.has(tpl.id)) {
            errors.push(`v6_economy_data.json: duplicate template id '${tpl.id}'`);
          } else {
            seen.add(tpl.id);
          }
          if (!descKeys.some((k) => isNonEmptyStr(tpl[k]))) {
            errors.push(
              `v6_economy_data.json templates[${idx}] (${tpl.id || 'no-id'}): missing descriptive field`
            );
          }
          if ('pickupNode' in tpl || 'dropoffNode' in tpl) {
            if (!isNonEmptyStr(tpl.pickupNode) || !isNonEmptyStr(tpl.dropoffNode)) {
              errors.push(
                `v6_economy_data.json templates[${idx}] (${tpl.id || 'no-id'}): invalid pickupNode/dropoffNode`
              );
            } else if (tpl.pickupNode === tpl.dropoffNode) {
              errors.push(
                `v6_economy_data.json templates[${idx}] (${tpl.id || 'no-id'}): pickupNode === dropoffNode ('${tpl.pickupNode}')`
              );
            }
          }
          for (const [k, v] of Object.entries(tpl)) {
            if (/bonus|coin|reward|xp|distance|pay/i.test(k) && typeof v === 'number') {
              if (!Number.isFinite(v) || v < 0) {
                errors.push(
                  `v6_economy_data.json templates[${idx}] (${tpl.id || 'no-id'}): '${k}' must be finite >= 0 (got ${v})`
                );
              }
            }
          }
        });
        infos.push(`v6_economy_data.json: ${templates.length} delivery templates checked`);
      }
    }
  }

  for (const line of infos) console.log(`INFO: ${line}`);
  if (errors.length > 0) {
    console.error(`FAIL: audit_economy_v6 found ${errors.length} error(s):`);
    for (const err of errors) console.error(`  - ${err}`);
    process.exit(1);
  }

  console.log('PASS: Batch v6 economy audit (0 errors)');
}

main();
