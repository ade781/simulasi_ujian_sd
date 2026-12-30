--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type VillageMailDeps = {
	dataPersistenceService: any?,
	npcLifeService: any?,
	npcMemoryService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	reportService: any?,
}

export type InboxPayload = {
	presets: { Config.VillageMailPresetDef },
	inbox: { Types.MailMessage },
	unclaimedCount: number,
	sentCount: number,
}

export type SummaryPayload = {
	inboxCount: number,
	unclaimedCount: number,
	presetCount: number,
}

local MAIL_CONFIG = Config.VILLAGE_MAIL_CONFIG
local MAX_INBOX = math.max(1, math.floor(MAIL_CONFIG.maxInbox))
local SEND_COOLDOWN_SEC = math.max(1, MAIL_CONFIG.sendCooldownSec)
local REWARD_COINS = math.max(0, math.floor(MAIL_CONFIG.rewardCoins))
local REWARD_XP = math.max(0, math.floor(MAIL_CONFIG.rewardXp))

local MAX_ID_LENGTH = 64
local MAX_MAIL_STRING_LENGTH = 160
local NPC_AFFINITY_BONUS = 4
local BADGE_PENGIRIM_SURAT = "pengirim_surat"
local BADGE_SEND_TARGET = 3

local PRESETS_BY_ID: { [string]: Config.VillageMailPresetDef } = {}
local PRESET_LIST: { Config.VillageMailPresetDef } = {}
for _, preset in ipairs(MAIL_CONFIG.presets) do
	if type(preset.id) == "string" and #preset.id > 0 then
		PRESETS_BY_ID[preset.id] = preset
		table.insert(PRESET_LIST, preset)
	end
end

local NPC_REPLY_BY_PRESET: { [string]: string } = table.freeze({
	sapa_pagi = "Sugeng enjang uga, semangat sinau lan sehat terus ing Dusun Cimpon!",
	terima_kasih = "Sami-sami, matur nuwun wis ngirim salam hangat dina iki.",
	semangat_ujian = "Donga paling apik kanggo ujianmu, aja lali tetep tenang lan teliti.",
	ajak_main = "Wah asyik, mengko yen senggang ayo mampir menyang Balai Dusun!",
	salam_kangen = "Salam kangen balik saka warga SD Negeri Cimpon, sehat terus ya!",
	selamat_hari_ini = "Matur nuwun dongane, mugi tansah pinaringan rahayu lan bungah.",
})

local MBAK_SATI_REPLY =
	"Matur nuwun surate! Toko Mbak Sati isih dibangun, mampir maneh yen wis rampung."

local started = false
local removingConn: RBXScriptConnection? = nil
local depsRef: VillageMailDeps = {}
local serviceCache: { [string]: any } = {}
local inFlightUsers: { [number]: boolean } = {}
local lastSendAt: { [number]: number } = {}
local sentCounts: { [number]: number } = {}
local mailSeq = 0

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	local floored = math.floor(userId)
	if floored == 0 then
		return nil
	end
	return floored
end

local function validatePlayer(player: any): number?
	if player == nil then
		return nil
	end
	local kind = typeof(player)
	if kind ~= "Instance" and kind ~= "table" then
		return nil
	end
	return sanitizeUserId(player.UserId)
end

local function validateId(rawId: any): string?
	if type(rawId) ~= "string" or #rawId == 0 or #rawId > MAX_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(rawId, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function sanitizeBoundedString(raw: any, maxLen: number): string
	if type(raw) ~= "string" then
		return ""
	end
	local trimmed = string.gsub(raw, "^%s*(.-)%s*$", "%1")
	if #trimmed <= maxLen then
		return trimmed
	end
	local cut = maxLen
	while cut > 0 and bit32.band(string.byte(trimmed, cut + 1), 0xC0) == 0x80 do
		cut -= 1
	end
	return string.sub(trimmed, 1, cut)
end

local function resolveService(name: string, depOverride: any?): any?
	if type(depOverride) == "table" then
		return depOverride
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local moduleScript = parent:FindFirstChild(name)
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, moduleScript)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	return nil
end

local function getDataPersistence(): any?
	return resolveService("DataPersistenceService", depsRef.dataPersistenceService)
end

local function getNpcLife(): any?
	return resolveService("NpcLifeService", depsRef.npcLifeService)
end

local function getNpcMemory(): any?
	return resolveService("NpcMemoryService", depsRef.npcMemoryService)
end

local function getEconomy(): any?
	return resolveService("EconomyService", depsRef.economyService)
end

local function getProgression(): any?
	return resolveService("ProgressionService", depsRef.progressionService)
end

local function getQuest(): any?
	return resolveService("QuestService", depsRef.questService)
end

local function getReport(): any?
	return resolveService("ReportService", depsRef.reportService)
end

local function clonePresets(): { Config.VillageMailPresetDef }
	local out: { Config.VillageMailPresetDef } = {}
	for _, preset in ipairs(PRESET_LIST) do
		table.insert(out, {
			id = preset.id,
			label = preset.label,
			body = preset.body,
		})
	end
	return out
end

local function cloneMailMessage(raw: any): Types.MailMessage?
	if type(raw) ~= "table" then
		return nil
	end
	local id = raw.id
	if type(id) ~= "string" or #id == 0 or #id > MAX_ID_LENGTH then
		return nil
	end
	local presetId = raw.presetId
	if type(presetId) ~= "string" or PRESETS_BY_ID[presetId] == nil then
		return nil
	end
	local fromNpcId: string? = if type(raw.fromNpcId) == "string"
			and #raw.fromNpcId > 0
			and #raw.fromNpcId <= MAX_ID_LENGTH
		then raw.fromNpcId
		else nil
	local rawCoins = if isFiniteNumber(raw.rewardCoins) then math.floor(raw.rewardCoins) else 0
	local rawXp = if isFiniteNumber(raw.rewardXp) then math.floor(raw.rewardXp) else 0
	local sentAt = if isFiniteNumber(raw.sentAt) and raw.sentAt >= 0
		then math.floor(raw.sentAt)
		else 0
	return {
		id = id,
		fromName = sanitizeBoundedString(raw.fromName, MAX_MAIL_STRING_LENGTH),
		fromNpcId = fromNpcId,
		presetId = presetId,
		body = sanitizeBoundedString(raw.body, MAX_MAIL_STRING_LENGTH),
		rewardCoins = math.clamp(rawCoins, 0, REWARD_COINS),
		rewardXp = math.clamp(rawXp, 0, REWARD_XP),
		sentAt = sentAt,
		claimed = raw.claimed == true,
	}
end

local function readInboxSnapshot(userId: number): ({ Types.MailMessage }, number)
	local inbox: { Types.MailMessage } = {}
	local unclaimedCount = 0
	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return inbox, 0
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if not ok or type(profile) ~= "table" or type(profile.mailInbox) ~= "table" then
		return inbox, 0
	end
	for _, rawEntry in ipairs(profile.mailInbox) do
		if #inbox >= MAX_INBOX then
			break
		end
		local msg = cloneMailMessage(rawEntry)
		if msg ~= nil then
			table.insert(inbox, msg)
			if not msg.claimed then
				unclaimedCount += 1
			end
		end
	end
	return inbox, unclaimedCount
end

local function nextMailId(userId: number): string
	mailSeq += 1
	local rawId = string.format("mail_%d_%d_%d", math.floor(os.time()), math.abs(userId), mailSeq)
	return sanitizeBoundedString(rawId, MAX_ID_LENGTH)
end

local function appendMailToProfile(
	dataService: any,
	recipientUserId: number,
	message: Types.MailMessage
): boolean
	local callOk, savedOk = pcall(
		dataService.updateProfileV5,
		recipientUserId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			if type(profile.mailInbox) ~= "table" then
				profile.mailInbox = {}
			end
			local inbox = profile.mailInbox
			while #inbox >= MAX_INBOX do
				table.remove(inbox, 1)
			end
			table.insert(inbox, {
				id = message.id,
				fromName = message.fromName,
				fromNpcId = message.fromNpcId,
				presetId = message.presetId,
				body = message.body,
				rewardCoins = message.rewardCoins,
				rewardXp = message.rewardXp,
				sentAt = message.sentAt,
				claimed = false,
			})
			return profile
		end
	)
	return callOk and savedOk == true
end

local function recordSendSideEffects(userId: number, presetId: string): number
	local nextCount = (sentCounts[userId] or 0) + 1
	sentCounts[userId] = nextCount

	if nextCount >= BADGE_SEND_TARGET then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, err = pcall(report.recordSchoolActivityBadge, userId, BADGE_PENGIRIM_SURAT)
			if not ok then
				warn(
					string.format(
						"[VillageMailService] recordSchoolActivityBadge gagal: %s",
						tostring(err)
					)
				)
			end
		end
	end

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		pcall(quest.recordEvent, userId, "mail_sent", presetId, 1)
	end

	return nextCount
end

local function withUserLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Permintaan surat sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(action)
	inFlightUsers[userId] = nil
	if not callOk then
		warn(
			string.format(
				"[VillageMailService] Error userId=%d: %s",
				userId,
				tostring(okStatus)
			)
		)
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan pada layanan surat dusun. Coba lagi.",
			}
	end
	return okStatus, payload
end

local function findOnlinePlayerByUserId(targetUserId: number): Player?
	local ok, target = pcall(function()
		return Players:GetPlayerByUserId(targetUserId)
	end)
	if ok and target ~= nil then
		return target
	end
	return nil
end

local function getSenderDisplayName(player: any): string
	local rawName = player.DisplayName
	if type(rawName) ~= "string" or #rawName == 0 then
		rawName = player.Name
	end
	local clean = sanitizeBoundedString(rawName, MAX_MAIL_STRING_LENGTH)
	if #clean == 0 then
		return "Teman Cimpon"
	end
	return clean
end

local VillageMailService = {}

function VillageMailService.start(deps: VillageMailDeps?): ()
	if type(deps) == "table" then
		depsRef = deps
		table.clear(serviceCache)
	end
	if started then
		return
	end
	started = true
	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			inFlightUsers[player.UserId] = nil
			lastSendAt[player.UserId] = nil
			sentCounts[player.UserId] = nil
		end)
	end
end

function VillageMailService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(inFlightUsers)
	table.clear(lastSendAt)
	table.clear(sentCounts)
	table.clear(serviceCache)
	depsRef = {}
end

function VillageMailService.getInbox(userId: number): InboxPayload
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			presets = clonePresets(),
			inbox = {},
			unclaimedCount = 0,
			sentCount = 0,
		}
	end
	local inbox, unclaimedCount = readInboxSnapshot(safeUserId)
	return {
		presets = clonePresets(),
		inbox = inbox,
		unclaimedCount = unclaimedCount,
		sentCount = sentCounts[safeUserId] or 0,
	}
end

function VillageMailService.sendMail(
	player: Player,
	targetType: string,
	targetId: string,
	presetId: string
): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	-- Strict whitelist: 100% preset-only, zero free-text accepted or stored.
	local cleanPresetId = validateId(presetId)
	local preset = if cleanPresetId ~= nil then PRESETS_BY_ID[cleanPresetId] else nil
	if cleanPresetId == nil or preset == nil then
		return false,
			{
				ok = false,
				reason = "invalid_preset",
				message = "Pesan harus dipilih dari kartu ucapan preset yang aman.",
			}
	end

	if targetType ~= "npc" and targetType ~= "player" then
		return false,
			{
				ok = false,
				reason = "invalid_target_type",
				message = "Jenis penerima harus npc atau player.",
			}
	end

	local cleanTargetId = validateId(targetId)
	if cleanTargetId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_target",
				message = "Penerima surat tidak valid.",
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan surat dusun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local now = os.clock()
		local lastAt = lastSendAt[userId]
		if lastAt ~= nil and (now - lastAt) < SEND_COOLDOWN_SEC then
			local waitSec = math.max(1, math.ceil(SEND_COOLDOWN_SEC - (now - lastAt)))
			return false,
				{
					ok = false,
					reason = "cooldown",
					remainingSec = waitSec,
					message = string.format(
						"Tunggu %d detik sebelum mengirim surat lagi.",
						waitSec
					),
				}
		end

		local mailId = nextMailId(userId)

		if targetType == "npc" then
			local npcLife = getNpcLife()
			local npcName = cleanTargetId
			if npcLife ~= nil and type(npcLife.getNpcDef) == "function" then
				local ok, def = pcall(npcLife.getNpcDef, cleanTargetId)
				if not ok or type(def) ~= "table" then
					return false,
						{
							ok = false,
							reason = "unknown_npc",
							message = "Warga tujuan tidak ditemukan di Dusun Cimpon.",
						}
				end
				if type(def.name) == "string" and #def.name > 0 then
					npcName = def.name
				end
			elseif string.match(cleanTargetId, "^[a-z0-9_]+$") == nil then
				return false,
					{
						ok = false,
						reason = "unknown_npc",
						message = "ID warga tujuan tidak valid.",
					}
			end

			local replyBody = if cleanTargetId == "mbak_sati"
				then MBAK_SATI_REPLY
				else (NPC_REPLY_BY_PRESET[cleanPresetId] or preset.body)

			local replyMail: Types.MailMessage = {
				id = mailId,
				fromName = sanitizeBoundedString(npcName, MAX_MAIL_STRING_LENGTH),
				fromNpcId = cleanTargetId,
				presetId = cleanPresetId,
				body = sanitizeBoundedString(replyBody, MAX_MAIL_STRING_LENGTH),
				rewardCoins = REWARD_COINS,
				rewardXp = REWARD_XP,
				sentAt = os.time(),
				claimed = false,
			}

			local saved = appendMailToProfile(dataService, userId, replyMail)
			if not saved then
				return false,
					{
						ok = false,
						reason = "save_failed",
						message = "Gagal menyimpan balasan surat. Coba sebentar lagi.",
					}
			end

			lastSendAt[userId] = now
			local npcMemory = getNpcMemory()
			if npcMemory ~= nil and type(npcMemory.addAffinityBonus) == "function" then
				pcall(npcMemory.addAffinityBonus, userId, cleanTargetId, NPC_AFFINITY_BONUS)
			end
			local sentCount = recordSendSideEffects(userId, cleanPresetId)

			return true,
				{
					ok = true,
					mailId = mailId,
					targetType = "npc",
					targetId = cleanTargetId,
					presetId = cleanPresetId,
					sentCount = sentCount,
					message = string.format(
						"Kartu ucapan terkirim ke %s! Cek kotak masuk untuk balasan.",
						npcName
					),
				}
		end

		local parsedTarget = tonumber(cleanTargetId)
		local targetUserId = sanitizeUserId(parsedTarget)
		if targetUserId == nil then
			return false,
				{
					ok = false,
					reason = "invalid_player_target",
					message = "ID pemain tujuan tidak valid.",
				}
		end
		if targetUserId == userId then
			return false,
				{
					ok = false,
					reason = "self_send",
					message = "Tidak bisa mengirim surat ke diri sendiri.",
				}
		end

		local targetPlayer = findOnlinePlayerByUserId(targetUserId)
		if targetPlayer == nil then
			return false,
				{
					ok = false,
					reason = "target_offline",
					message = "Teman tujuan sedang tidak berada di server.",
				}
		end

		local outgoingMail: Types.MailMessage = {
			id = mailId,
			fromName = getSenderDisplayName(player),
			fromNpcId = nil,
			presetId = cleanPresetId,
			body = sanitizeBoundedString(preset.body, MAX_MAIL_STRING_LENGTH),
			rewardCoins = REWARD_COINS,
			rewardXp = REWARD_XP,
			sentAt = os.time(),
			claimed = false,
		}

		local saved = appendMailToProfile(dataService, targetUserId, outgoingMail)
		if not saved then
			return false,
				{
					ok = false,
					reason = "save_failed",
					message = "Gagal mengirim surat ke teman. Coba sebentar lagi.",
				}
		end

		lastSendAt[userId] = now
		local sentCount = recordSendSideEffects(userId, cleanPresetId)

		return true,
			{
				ok = true,
				mailId = mailId,
				targetType = "player",
				targetId = tostring(targetUserId),
				presetId = cleanPresetId,
				sentCount = sentCount,
				message = string.format(
					"Kartu ucapan terkirim ke %s!",
					getSenderDisplayName(targetPlayer)
				),
			}
	end)
end

function VillageMailService.claimMailReward(player: Player, mailId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local cleanMailId = validateId(mailId)
	if cleanMailId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_mail_id",
				message = "ID surat tidak valid.",
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan surat dusun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local found = false
		local alreadyClaimed = false
		local rewardCoins = 0
		local rewardXp = 0

		local callOk, savedOk = pcall(
			dataService.updateProfileV5,
			userId,
			function(profile: Types.ProfileV5): Types.ProfileV5
				-- Reset closure flags on every retry invocation.
				found = false
				alreadyClaimed = false
				rewardCoins = 0
				rewardXp = 0
				if type(profile.mailInbox) ~= "table" then
					return profile
				end
				for _, entry in ipairs(profile.mailInbox) do
					if type(entry) == "table" and entry.id == cleanMailId then
						found = true
						if entry.claimed == true then
							alreadyClaimed = true
							return profile
						end
						entry.claimed = true
						local rawCoins = if isFiniteNumber(entry.rewardCoins)
							then math.floor(entry.rewardCoins)
							else 0
						local rawXp = if isFiniteNumber(entry.rewardXp)
							then math.floor(entry.rewardXp)
							else 0
						rewardCoins = math.clamp(rawCoins, 0, REWARD_COINS)
						rewardXp = math.clamp(rawXp, 0, REWARD_XP)
						return profile
					end
				end
				return profile
			end
		)

		if not callOk or savedOk ~= true then
			return false,
				{
					ok = false,
					reason = "save_failed",
					message = "Gagal mengklaim hadiah surat. Coba sebentar lagi.",
				}
		end

		if not found then
			return false,
				{
					ok = false,
					reason = "not_found",
					message = "Surat tidak ditemukan di kotak masuk.",
				}
		end

		if alreadyClaimed then
			return false,
				{
					ok = false,
					reason = "already_claimed",
					message = "Hadiah surat ini sudah pernah diklaim.",
				}
		end

		-- Award rewards strictly outside updateProfileV5 to prevent double-claim retries.
		if rewardCoins > 0 then
			local economy = getEconomy()
			if economy ~= nil and type(economy.awardActivity) == "function" then
				local ok, err = pcall(
					economy.awardActivity,
					userId,
					"mail_claim_" .. cleanMailId,
					rewardCoins,
					0,
					0
				)
				if not ok then
					warn(
						string.format(
							"[VillageMailService] awardActivity gagal: %s",
							tostring(err)
						)
					)
				end
			end
		end

		if rewardXp > 0 then
			local progression = getProgression()
			if progression ~= nil and type(progression.addXp) == "function" then
				local ok, err = pcall(
					progression.addXp,
					userId,
					rewardXp,
					"village_mail_claim"
				)
				if not ok then
					warn(
						string.format(
							"[VillageMailService] addXp gagal: %s",
							tostring(err)
						)
					)
				end
			end
		end

		return true,
			{
				ok = true,
				mailId = cleanMailId,
				rewardCoins = rewardCoins,
				rewardXp = rewardXp,
				message = string.format(
					"Hadiah surat diklaim! (+%d Koin, +%d XP)",
					rewardCoins,
					rewardXp
				),
			}
	end)
end

function VillageMailService.getSummary(userId: number?): SummaryPayload
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			inboxCount = 0,
			unclaimedCount = 0,
			presetCount = #PRESET_LIST,
		}
	end
	local inbox, unclaimedCount = readInboxSnapshot(safeUserId)
	return {
		inboxCount = #inbox,
		unclaimedCount = unclaimedCount,
		presetCount = #PRESET_LIST,
	}
end

return VillageMailService
