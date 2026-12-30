--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

export type CommandResult = {
	ok: boolean,
	message: string,
}

type EmoteDef = {
	id: string,
	bubbleText: string,
	notice: string,
}

type CommandDef = {
	name: string,
	instanceName: string,
	secondaryAlias: string?,
}

local COMMAND_FOLDER_NAME = "SimulasiCimponCommands"
local COMMAND_COOLDOWN_SECONDS = 2.0

local COMMAND_DEFS: { CommandDef } = {
	{ name = "/jadwal", instanceName = "JadwalCommand" },
	{ name = "/misi", instanceName = "MisiCommand" },
	{ name = "/seragam", instanceName = "SeragamCommand" },
	{ name = "/salam", instanceName = "SalamCommand" },
	{ name = "/semangat", instanceName = "SemangatCommand" },
	{ name = "/angkat_tangan", instanceName = "AngkatTanganCommand" },
	{ name = "/emote", instanceName = "EmoteCommand" },
}

local VALID_COMMANDS: { [string]: boolean } = {}
for _, def in ipairs(COMMAND_DEFS) do
	VALID_COMMANDS[def.name] = true
end

local EMOTE_DEFS: { [string]: EmoteDef } = {
	salam = {
		id = "salam",
		bubbleText = "Halo teman-teman, salam hangat!",
		notice = "Kamu memberi salam ramah ke teman-teman.",
	},
	semangat = {
		id = "semangat",
		bubbleText = "Semangat belajar hari ini!",
		notice = "Kamu menyemangati teman-teman untuk rajin belajar!",
	},
	angkat_tangan = {
		id = "angkat_tangan",
		bubbleText = "Saya ingin menjawab, Bu/Pak Guru!",
		notice = "Kamu mengangkat tangan dengan sopan.",
	},
}

local FALLBACK_UNIFORM_LABELS: { [string]: string } = {
	merah_putih = "Seragam Merah Putih",
	olahraga = "Seragam Olahraga",
	batik_bantul = "Seragam Batik Bantul",
	pramuka = "Seragam Pramuka",
}

local started = false
local commandsRegistered = false
local remotesRef: any = nil
local removingConn: RBXScriptConnection? = nil
local commandConns: { RBXScriptConnection } = {}
local siblingCache: { [string]: any } = {}
local uniformLabels: { [string]: string }? = nil
local lastCommandAt: { [number]: number } = {}

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function getSiblingService(moduleName: string): any?
	local cached = siblingCache[moduleName]
	if cached ~= nil then
		return if cached == false then nil else cached
	end

	local parent = script.Parent
	if parent == nil then
		siblingCache[moduleName] = false
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		siblingCache[moduleName] = false
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if ok and type(loaded) == "table" then
		siblingCache[moduleName] = loaded
		return loaded
	end

	siblingCache[moduleName] = false
	warn(
		string.format("[TextChatCommandService] Gagal memuat %s: %s", moduleName, tostring(loaded))
	)
	return nil
end

local function getUniformLabel(uniformId: any): string
	if uniformLabels == nil then
		local map: { [string]: string } = {}
		for id, label in pairs(FALLBACK_UNIFORM_LABELS) do
			map[id] = label
		end

		local ok, cfg = pcall(function()
			local shared = ReplicatedStorage:FindFirstChild("Shared")
			if shared == nil then
				return nil
			end
			local configModule = shared:FindFirstChild("Config")
			if configModule == nil or not configModule:IsA("ModuleScript") then
				return nil
			end
			return require(configModule)
		end)
		if ok and type(cfg) == "table" and type((cfg :: any).UNIFORMS) == "table" then
			for _, item in ipairs((cfg :: any).UNIFORMS) do
				if
					type(item) == "table"
					and type(item.id) == "string"
					and type(item.label) == "string"
				then
					map[item.id] = item.label
				end
			end
		end

		uniformLabels = map
	end

	if type(uniformId) == "string" and uniformLabels ~= nil then
		local found = uniformLabels[uniformId]
		if found ~= nil then
			return found
		end
	end
	return "Seragam Sekolah"
end

local function fireNotice(player: Player, payload: { [string]: any }): ()
	if remotesRef == nil or remotesRef.ExamNotice == nil then
		return
	end
	pcall(function()
		remotesRef.ExamNotice:FireClient(player, payload)
	end)
end

local function normalizeCommandName(rawName: any): string?
	if type(rawName) ~= "string" then
		return nil
	end
	local cleaned = string.lower(trimString(rawName))
	if #cleaned == 0 then
		return nil
	end
	if string.sub(cleaned, 1, 1) ~= "/" then
		cleaned = "/" .. cleaned
	end
	return cleaned
end

local function normalizeEmoteKey(rawArg: any): string?
	if type(rawArg) ~= "string" then
		return nil
	end
	local cleaned = string.lower(trimString(rawArg))
	if string.sub(cleaned, 1, 1) == "/" then
		cleaned = string.sub(cleaned, 2)
	end
	cleaned = string.gsub(cleaned, "[%s%-]+", "_")
	if EMOTE_DEFS[cleaned] ~= nil then
		return cleaned
	end
	return nil
end

local function handleScheduleCommand(player: Player): CommandResult
	local scheduleService = getSiblingService("SchoolScheduleService")
	if scheduleService == nil or type(scheduleService.getState) ~= "function" then
		local message = "Jadwal sekolah belum tersedia saat ini."
		fireNotice(player, { kind = "chat_command", command = "/jadwal", message = message })
		return { ok = false, message = message }
	end

	local ok, state = pcall(scheduleService.getState)
	if not ok or type(state) ~= "table" then
		local message = "Jadwal sekolah belum dapat dibaca saat ini."
		fireNotice(player, { kind = "chat_command", command = "/jadwal", message = message })
		return { ok = false, message = message }
	end

	local slotLabel = if type(state.slotLabel) == "string" and #state.slotLabel > 0
		then state.slotLabel
		else "Kegiatan Sekolah"
	local clockText = if type(state.clockText) == "string" and #state.clockText > 0
		then state.clockText
		else "--:--"
	local dayNumber = if type(state.dayNumber) == "number" then math.floor(state.dayNumber) else 1

	local message =
		string.format("Jadwal sekarang: %s (%s), Hari ke-%d.", slotLabel, clockText, dayNumber)
	fireNotice(player, { kind = "chat_command", command = "/jadwal", message = message })
	return { ok = true, message = message }
end

local function handleQuestCommand(player: Player): CommandResult
	local questService = getSiblingService("QuestService")
	if questService == nil or type(questService.getQuestStates) ~= "function" then
		local message = "Data misi belum tersedia saat ini."
		fireNotice(player, { kind = "chat_command", command = "/misi", message = message })
		return { ok = false, message = message }
	end

	local ok, payload = pcall(questService.getQuestStates, player.UserId)
	if not ok or type(payload) ~= "table" then
		local message = "Data misi belum dapat dibaca saat ini."
		fireNotice(player, { kind = "chat_command", command = "/misi", message = message })
		return { ok = false, message = message }
	end

	local states = if type(payload.states) == "table" then payload.states else {}
	local defs = if type(payload.defs) == "table" then payload.defs else nil
	local activeCount = 0
	local completedCount = 0
	local unclaimedCount = 0

	if defs ~= nil then
		for _, def in ipairs(defs) do
			if type(def) == "table" and type(def.id) == "string" then
				local entry = states[def.id]
				if type(entry) == "table" and entry.completed == true then
					completedCount += 1
					if entry.claimed ~= true then
						unclaimedCount += 1
					end
				else
					activeCount += 1
				end
			end
		end
	else
		for _, entry in pairs(states) do
			if type(entry) == "table" and entry.completed == true then
				completedCount += 1
				if entry.claimed ~= true then
					unclaimedCount += 1
				end
			else
				activeCount += 1
			end
		end
	end

	local message = if unclaimedCount > 0
		then string.format(
			"Ringkasan misi: %d aktif, %d selesai (%d hadiah siap diklaim).",
			activeCount,
			completedCount,
			unclaimedCount
		)
		else string.format("Ringkasan misi: %d aktif, %d selesai.", activeCount, completedCount)

	fireNotice(player, { kind = "chat_command", command = "/misi", message = message })
	return { ok = true, message = message }
end

local function handleUniformCommand(player: Player): CommandResult
	local economyService = getSiblingService("EconomyService")
	if economyService == nil or type(economyService.getProfile) ~= "function" then
		local message = "Data seragam belum tersedia saat ini."
		fireNotice(player, { kind = "chat_command", command = "/seragam", message = message })
		return { ok = false, message = message }
	end

	local ok, profile = pcall(economyService.getProfile, player.UserId)
	if not ok or type(profile) ~= "table" then
		local message = "Data seragam belum dapat dibaca saat ini."
		fireNotice(player, { kind = "chat_command", command = "/seragam", message = message })
		return { ok = false, message = message }
	end

	local label = getUniformLabel(profile.equippedUniform)
	local message = if type(profile.coins) == "number"
			and type(profile.disciplineStars) == "number"
		then string.format(
			"Seragam dipakai: %s (Koin: %d, Bintang: %d).",
			label,
			math.floor(profile.coins),
			math.floor(profile.disciplineStars)
		)
		else string.format("Seragam dipakai: %s.", label)

	fireNotice(player, { kind = "chat_command", command = "/seragam", message = message })
	return { ok = true, message = message }
end

local function handleEmoteCommand(
	player: Player,
	commandName: string,
	emoteKey: string
): CommandResult
	local emote = EMOTE_DEFS[emoteKey]
	if emote == nil then
		local message = "Pilihan emote: /salam, /semangat, atau /angkat_tangan."
		fireNotice(player, { kind = "chat_command", command = commandName, message = message })
		return { ok = false, message = message }
	end

	local character = player.Character
	if character ~= nil then
		pcall(function()
			character:SetAttribute("LastEmote", emote.id)
			character:SetAttribute("LastEmoteAt", os.time())
		end)

		-- DisplayBubble is client-only in Roblox; guard so server execution stays safe.
		if RunService:IsClient() then
			local target: Instance = character:FindFirstChild("Head") or character
			pcall(function()
				TextChatService:DisplayBubble(target, emote.bubbleText)
			end)
		end
	end

	fireNotice(player, {
		kind = "chat_emote",
		command = commandName,
		emote = emote.id,
		bubbleText = emote.bubbleText,
		message = emote.notice,
	})
	return { ok = true, message = emote.notice }
end

local function extractArgAfterAlias(unfilteredText: string): string?
	local trimmed = trimString(unfilteredText)
	local _, spaceEnd = string.find(trimmed, "%s+")
	if spaceEnd == nil then
		return nil
	end
	local rest = trimString(string.sub(trimmed, spaceEnd + 1))
	return if #rest > 0 then rest else nil
end

local TextChatCommandService = {}

function TextChatCommandService.getCommandNames(): { string }
	local names: { string } = table.create(#COMMAND_DEFS)
	for i, def in ipairs(COMMAND_DEFS) do
		names[i] = def.name
	end
	return names
end

function TextChatCommandService.executeForPlayer(
	player: Player,
	commandName: string,
	arg: string?
): CommandResult
	if not isValidPlayer(player) then
		return { ok = false, message = "Pemain tidak valid." }
	end

	local normalized = normalizeCommandName(commandName)
	if normalized == nil or not VALID_COMMANDS[normalized] then
		return { ok = false, message = "Perintah tidak dikenali." }
	end

	local userId = player.UserId
	local now = os.clock()
	local lastAt = lastCommandAt[userId]
	if lastAt ~= nil then
		local elapsed = now - lastAt
		if elapsed < COMMAND_COOLDOWN_SECONDS then
			local remaining = math.max(1, math.ceil(COMMAND_COOLDOWN_SECONDS - elapsed))
			return {
				ok = false,
				message = string.format(
					"Tunggu %d detik sebelum memakai perintah lagi.",
					remaining
				),
			}
		end
	end

	lastCommandAt[userId] = now

	if normalized == "/jadwal" then
		return handleScheduleCommand(player)
	elseif normalized == "/misi" then
		return handleQuestCommand(player)
	elseif normalized == "/seragam" then
		return handleUniformCommand(player)
	elseif normalized == "/salam" then
		return handleEmoteCommand(player, "/salam", "salam")
	elseif normalized == "/semangat" then
		return handleEmoteCommand(player, "/semangat", "semangat")
	elseif normalized == "/angkat_tangan" then
		return handleEmoteCommand(player, "/angkat_tangan", "angkat_tangan")
	elseif normalized == "/emote" then
		local emoteKey = normalizeEmoteKey(arg)
		if emoteKey == nil then
			local message = "Pilihan emote: /salam, /semangat, atau /angkat_tangan."
			fireNotice(player, { kind = "chat_command", command = "/emote", message = message })
			return { ok = false, message = message }
		end
		return handleEmoteCommand(player, "/emote", emoteKey)
	end

	return { ok = false, message = "Perintah tidak dikenali." }
end

local function registerTextChatCommands(): ()
	if commandsRegistered then
		return
	end

	local ok, err = pcall(function()
		local chatVersionOk, chatVersion = pcall(function()
			return TextChatService.ChatVersion
		end)
		if chatVersionOk and chatVersion ~= Enum.ChatVersion.TextChatService then
			return
		end

		local existingFolder = TextChatService:FindFirstChild(COMMAND_FOLDER_NAME)
		local folder: Folder
		if existingFolder ~= nil and existingFolder:IsA("Folder") then
			folder = existingFolder
		else
			local created = Instance.new("Folder")
			created.Name = COMMAND_FOLDER_NAME
			created.Parent = TextChatService
			folder = created
		end

		for _, def in ipairs(COMMAND_DEFS) do
			local existingCmd = folder:FindFirstChild(def.instanceName)
			local cmd: TextChatCommand
			if existingCmd ~= nil and existingCmd:IsA("TextChatCommand") then
				cmd = existingCmd
			else
				local created = Instance.new("TextChatCommand")
				created.Name = def.instanceName
				created.PrimaryAlias = def.name
				if def.secondaryAlias ~= nil then
					created.SecondaryAlias = def.secondaryAlias
				end
				created.Enabled = true
				created.Parent = folder
				cmd = created
			end

			local conn = cmd.Triggered:Connect(
				function(textSource: TextSource, unfilteredText: string)
					if textSource == nil then
						return
					end
					local player = Players:GetPlayerByUserId(textSource.UserId)
					if player == nil then
						return
					end
					local arg: string? = if def.name == "/emote"
						then extractArgAfterAlias(unfilteredText)
						else nil
					TextChatCommandService.executeForPlayer(player, def.name, arg)
				end
			)
			table.insert(commandConns, conn)
		end

		commandsRegistered = true
	end)

	if not ok then
		warn(
			string.format(
				"[TextChatCommandService] TextChatService tidak aktif (%s).",
				tostring(err)
			)
		)
	end
end

function TextChatCommandService.start(remotes: any?): ()
	if remotes ~= nil then
		remotesRef = remotes
	end
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			lastCommandAt[player.UserId] = nil
		end)
	end

	registerTextChatCommands()
end

return TextChatCommandService
