# Codebase Cleanliness Audit — Phase 10 (Final)

Read-only audit of `src/**/*.luau`, `tools/*`, `data/map/*.json`, and git tracking for **Simulasi Ujian SD** (`SD Negeri Cimpon`).

## Executive Summary

| Check | Scope | Result | Status |
|---|---|---|---|
| `--!strict` header on line 1 | `src/**/*.luau` (28 files) | 28 / 28 present (0 missing) | PASS |
| Other `.luau` files outside `src/` | Repository root | 0 files | PASS |
| Non-`.luau` files inside `src/` | `src/` | 0 files | PASS |
| `Enum.Material.Rubber` | `src/`, `tools/`, `data/map/` | 0 code usages (1 rule-text mention in `tools/run_vps_phase.sh:65`) | PASS |
| `Enum.Material.CorrugatedMetal` | `src/`, `tools/`, `data/map/` | 0 hits | PASS |
| `BlurEffect` | `src/`, `tools/`, `data/map/` | 0 code usages (2 comment/rule mentions) | PASS |
| `raw_photos_private/` tracked in git | `git ls-files` (225 files) | 0 tracked (listed in `.gitignore`) | PASS |
| `*.rbxl` / `*.rbxlx` tracked in git | `git ls-files` (225 files) | 0 tracked (`*.rbxl`, `*.rbxl.lock`, `*.rbxlx.lock` in `.gitignore`) | PASS |

## 1. `--!strict` Compliance

All **28** `.luau` files under `src/` begin with `--!strict` on line 1. **0 files** are missing `--!strict`.

## 2. Forbidden Material & Effect Check

Scanned all files under `src/`, `tools/`, and `data/map/`:

- **`Enum.Material.Rubber`**: 0 code usages.
  - Non-code mention: `tools/run_vps_phase.sh:65` (phase prompt reiterating the ban).
- **`Enum.Material.CorrugatedMetal`**: 0 hits.
- **`BlurEffect`**: 0 code usages.
  - Non-code mentions:
    - `src/client/init.client.luau:88` (`-- Lightweight auto-fading bottom toast for landmark/NPC inspection (no BlurEffect)`).
    - `tools/run_vps_phase.sh:65` (phase prompt reiterating the ban).

## 3. Git Tracking Hygiene

- Total tracked files (`git ls-files`): **225**
- `raw_photos_private/` tracked: **0** (ignored via `.gitignore`)
- `*.rbxl` / `*.rbxlx` tracked: **0** (`*.rbxl`, `*.rbxl.lock`, `*.rbxlx.lock` ignored via `.gitignore`)

> Note: `data/map/*.json` and `tools/denah_editor.py` contain string references to `raw_photos_private/sdn_cimpon/01_satelit_google_maps.jpg` as local source-image metadata; the private directory itself is not tracked in git.

## 4. Inventory of `src/` Modules (28 `.luau` files)

### Shared (`src/shared/` — 5 files)

| File | Lines | `--!strict` | Role |
|---|---:|:---:|---|
| `src/shared/AssetIds.luau` | 68 | Yes | Centralized asset ID registry (audio, images, meshes; `""` = unuploaded fallback). |
| `src/shared/Config.luau` | 145 | Yes | Shared game configuration and subject/exam definitions. |
| `src/shared/Remotes.luau` | 122 | Yes | RemoteEvent/RemoteFunction registry and `ensureAll()` setup helper. |
| `src/shared/SchoolPalette.luau` | 194 | Yes | Color palette and material helpers derived from SD Negeri Cimpon references. |
| `src/shared/Types.luau` | 171 | Yes | Shared Luau strict type definitions (`ExamMode`, `ExamType`, `ExamRequest`, etc.). |

### Client (`src/client/` — 4 files)

| File | Lines | `--!strict` | Role |
|---|---:|:---:|---|
| `src/client/AudioController.luau` | 243 | Yes | Client audio playback controller backed by `AssetIds` and `Config`. |
| `src/client/ExamUI.luau` | 3075 | Yes | Exam UI flow, question rendering, navigation, and submission interface. |
| `src/client/init.client.luau` | 383 | Yes | Client bootstrap, prompt handling, and lightweight inspection toast (no `BlurEffect`). |
| `src/client/ReportUI.luau` | 2207 | Yes | Student report card (rapor) and results display UI. |

### Server Entry & MapBuilder (`src/server/` & `src/server/MapBuilder/` — 12 files)

| File | Lines | `--!strict` | Role |
|---|---:|:---:|---|
| `src/server/init.server.luau` | 92 | Yes | Server bootstrap: ensures remotes, builds map, initializes core and optional services. |
| `src/server/MapBuilder/init.luau` | 68 | Yes | Top-level `MapBuilder.buildAll()` orchestrator for `SDNCimponMap`. |
| `src/server/MapBuilder/MapUtils.luau` | 500 | Yes | Shared geometry, coordinate conversion, and part-building helpers. |
| `src/server/MapBuilder/SchoolBuilder.luau` | 4969 | Yes | Core SD Negeri Cimpon school buildings and structure geometry. |
| `src/server/MapBuilder/ExteriorBuilder.luau` | 2851 | Yes | Courtyard, yard boundaries, gates, and school exterior features. |
| `src/server/MapBuilder/InteriorBuilder.luau` | 2667 | Yes | Classroom and office interiors, furniture, and indoor details. |
| `src/server/MapBuilder/NeighborhoodBuilder.luau` | 5277 | Yes | Surrounding Dusun Cimpon roads, context buildings, and environment. |
| `src/server/MapBuilder/PropBuilder.luau` | 1816 | Yes | School and courtyard props. |
| `src/server/MapBuilder/ExpansionBuilder.luau` | 444 | Yes | Coordinator for east/southeast Dusun Cimpon map expansion. |
| `src/server/MapBuilder/ExpansionLandmarks.luau` | 884 | Yes | Expansion area landmarks builder. |
| `src/server/MapBuilder/ExpansionShops.luau` | 484 | Yes | Expansion area shops/warung builder. |
| `src/server/MapBuilder/ExpansionVillage.luau` | 489 | Yes | Expansion area village houses and environment builder. |

### Server Services (`src/server/Services/` — 7 files)

| File | Lines | `--!strict` | Role |
|---|---:|:---:|---|
| `src/server/Services/AmbientNpcService.luau` | 502 | Yes | Ambient background NPC behavior and spawning. |
| `src/server/Services/AtmosphereService.luau` | 172 | Yes | Lighting and time-of-day atmosphere management (starts at 07:00 WIB). |
| `src/server/Services/EnvironmentMotionService.luau` | 321 | Yes | Lightweight animated environment motion (flags/foliage/etc.). |
| `src/server/Services/ExamService.luau` | 866 | Yes | Server-authoritative exam lifecycle, loading `QuestionsData` from `ServerStorage`. |
| `src/server/Services/LeaderboardService.luau` | 358 | Yes | Leaderboard persistence/ranking via `DataStoreService`. |
| `src/server/Services/NpcService.luau` | 1482 | Yes | Interactive school NPCs, dialogue/prompts, and exam entry hooks. |
| `src/server/Services/ReportService.luau` | 809 | Yes | Student report/score persistence via `DataStoreService`. |

## 5. Inventory of `tools/` Scripts (10 files)

| File | Lines | Type | Purpose |
|---|---:|---|---|
| `tools/check_question_balance.js` | 96 | Node.js | Checks answer/category balance across question packets. |
| `tools/check_question_dupes.js` | 128 | Node.js | Detects duplicate questions across question packets. |
| `tools/denah_editor.py` | 981 | Python | Interactive top-down floorplan editor saving metric blueprints to `data/map/sdn_cimpon_denah.json`. |
| `tools/generate_aksara_jawa.py` | 291 | Python | Generates transparent 512x512 PNG sprites for 20 Aksara Jawa nglegena glyphs. |
| `tools/generate_ipas_diagrams.py` | 533 | Python | Generates transparent 512x512 IPAS and school map PNG diagrams matching `AssetIds.luau`. |
| `tools/generate_math_diagrams.py` | 405 | Python | Generates transparent 512x512 math PNG diagrams with Pillow 2x supersampling. |
| `tools/qa_questions.js` | 291 | Node.js | Automated QA validation for question bank JSON packets. |
| `tools/report_question_bank.py` | 207 | Python | Stdlib-only catalog report generator for `data/questions` JSON packets. |
| `tools/run_vps_phase.sh` | 142 | Bash | Hourly VPS cronjob runner executing one project phase per run. |
| `tools/validate_data.py` | 683 | Python | Strict stdlib-only validator for map layout and question bank JSON data. |

## 6. Inventory of `data/map/` JSON Files (3 files)

| File | Lines | Role |
|---|---:|---|
| `data/map/dusun_cimpon_expanded.json` | 750 | Expanded Dusun Cimpon Timur & Tenggara layout data (schema v1). |
| `data/map/scale_config.json` | 15 | Locked 1:1 scale configuration (`7.0 px/m`, `3.57 studs/m`). |
| `data/map/sdn_cimpon_denah.json` | 692 | SD Negeri Cimpon metric floorplan blueprint (schema v1). |
