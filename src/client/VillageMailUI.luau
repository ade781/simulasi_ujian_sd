--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type InitOptions = {
	playSfx: ((key: string) -> ())?,
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

type MailTab = "masuk" | "kirim"
type TargetType = "npc" | "player"

type TargetEntry = {
	id: string,
	name: string,
	subtitle: string,
}

local GUI_NAME = "VillageMailGui"
local DISPLAY_ORDER = 28
local MIN_TOUCH = 44
local HEADER_HEIGHT = 56
local TAB_BAR_HEIGHT = 48
local INVOKE_TIMEOUT = 10

local Colors = CompetitionUIHelpers.Colors
local UIv7 = SchoolPalette.UIv7
local MAIL_TEAL = UIv7.MailTeal
local MAIL_TEAL_DARK = Color3.fromRGB(17, 94, 89)
local MAIL_TEAL_SOFT = Color3.fromRGB(204, 251, 241)
local MAIL_CREAM = UIv7.MailCream
local MAIL_BORDER = Color3.fromRGB(214, 200, 172)
local MAIL_GOLD = Color3.fromRGB(217, 155, 18)
local MAIL_STAMP_BG = Color3.fromRGB(240, 232, 210)

local DEFAULT_REWARD_COINS = math.max(0, math.floor(Config.VILLAGE_MAIL_CONFIG.rewardCoins))

local addCorner = CompetitionUIHelpers.addCorner
local addPadding = CompetitionUIHelpers.addPadding
local addStroke = CompetitionUIHelpers.addStroke
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createButton = CompetitionUIHelpers.createButton
local createCard = CompetitionUIHelpers.createCard
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell

local STATUS_STYLES = table.freeze({
	info = { bg = MAIL_TEAL_SOFT, fg = MAIL_TEAL_DARK },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local CANONICAL_NPCS: { TargetEntry } = table.freeze({
	table.freeze({ id = "kepala_sekolah", name = "Pak Darmawan", subtitle = "Kepala Sekolah" }),
	table.freeze({ id = "guru_kelas", name = "Bu Rini", subtitle = "Guru Kelas" }),
	table.freeze({ id = "petugas_perpus", name = "Bu Lestari", subtitle = "Pustakawan" }),
	table.freeze({ id = "ibu_kantin", name = "Bu Sari", subtitle = "Kantin Sekolah" }),
	table.freeze({ id = "penjaga_koperasi", name = "Bu Yanti", subtitle = "Koperasi" }),
	table.freeze({ id = "pembina_pramuka", name = "Kak Hendra", subtitle = "Pramuka" }),
	table.freeze({ id = "guru_olahraga", name = "Pak Yoga", subtitle = "Guru PJOK" }),
	table.freeze({ id = "penjaga_sekolah", name = "Pak Tono", subtitle = "Penjaga Sekolah" }),
	table.freeze({ id = "kades_gunawan", name = "Pak Gunawan", subtitle = "Kepala Dusun" }),
	table.freeze({ id = "bu_wulan", name = "Bu Wulan", subtitle = "Balai Dusun" }),
	table.freeze({ id = "wartawan_raka", name = "Mas Raka", subtitle = "Warta Cimpon" }),
	table.freeze({ id = "mbak_dewi", name = "Mbak Dewi", subtitle = "Editor Mading" }),
	table.freeze({ id = "pemilik_nana_pancing", name = "Pak Nana", subtitle = "Nana Pancing" }),
	table.freeze({ id = "pak_budi", name = "Pak Budi", subtitle = "Mie Ayam" }),
	table.freeze({ id = "penjaga_masjid", name = "H. Ahmad", subtitle = "Takmir Masjid" }),
	table.freeze({ id = "petani_senior", name = "Pak Kartono", subtitle = "Petani Senior" }),
	table.freeze({ id = "pelatih_voli", name = "Kak Danu", subtitle = "Taman Bermain" }),
	table.freeze({ id = "dimas_k6", name = "Dimas", subtitle = "Siswa K6" }),
})

local VillageMailUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local activeTab: MailTab = "masuk"
local targetType: TargetType = "npc"
local selectedNpcId: string? = CANONICAL_NPCS[1].id
local selectedPlayerId: string? = nil
local selectedPresetId: string? = nil
local unclaimedCount = 0

local presets: { Config.VillageMailPresetDef } = table.clone(Config.VILLAGE_MAIL_CONFIG.presets)
local mailInbox: { Types.MailMessage } = {}

if #presets > 0 then
	selectedPresetId = presets[1].id
end

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local tabMasukBtn: TextButton? = nil
local tabKirimBtn: TextButton? = nil
local statusBanner: TextLabel? = nil
local scrollFrame: ScrollingFrame? = nil
local contentFrame: Frame? = nil
local connections: { RBXScriptConnection } = {}

local function playSfx(key: string): ()
	if sfxHook ~= nil then
		pcall(sfxHook, key)
	end
end

local function addVList(parent: Instance, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

local function makeAutoCard(
	parent: Instance,
	name: string,
	order: number,
	bgColor: Color3,
	borderColor: Color3,
	strokeThick: number?
): Frame
	local card = createCard(parent, name, bgColor, borderColor, 12, strokeThick or 1.2)
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(card, 10, 12, 10, 12)
	return card
end

local function setStatus(msg: string, kind: "info" | "ok" | "err" | "warn"): ()
	local banner = statusBanner
	if banner == nil then
		return
	end
	if msg == "" then
		banner.Visible = false
		return
	end
	local st = STATUS_STYLES[kind]
	banner.BackgroundColor3 = st.bg
	banner.TextColor3 = st.fg
	banner.Text = msg
	banner.Visible = true
end

local function formatNpcFallbackName(npcId: string): string
	local words: { string } = {}
	for part in string.gmatch(npcId, "[^_]+") do
		local first = string.upper(string.sub(part, 1, 1))
		local rest = string.sub(part, 2)
		table.insert(words, first .. rest)
	end
	if #words == 0 then
		return npcId
	end
	return table.concat(words, " ")
end

local function formatTimestamp(sentAt: number): string
	if sentAt <= 0 then
		return "Baru saja"
	end
	local ok, formatted = pcall(function()
		return os.date("%d/%m %H:%M", sentAt)
	end)
	if ok and type(formatted) == "string" and formatted ~= "" then
		return formatted
	end
	return "Baru saja"
end

local function findPresetLabel(presetId: string): string?
	for _, preset in ipairs(presets) do
		if preset.id == presetId then
			return preset.label
		end
	end
	return nil
end

local function getNpcTargets(): { TargetEntry }
	local out: { TargetEntry } = {}
	local seen: { [string]: boolean } = {}
	for _, entry in ipairs(CANONICAL_NPCS) do
		seen[entry.id] = true
		table.insert(out, entry)
	end
	if selectedNpcId ~= nil and selectedNpcId ~= "" and not seen[selectedNpcId] then
		table.insert(out, 1, {
			id = selectedNpcId,
			name = formatNpcFallbackName(selectedNpcId),
			subtitle = "Warga Dusun",
		})
	end
	return out
end

local function getPlayerTargets(): { TargetEntry }
	local out: { TargetEntry } = {}
	local localPlayer = Players.LocalPlayer
	for _, plr in ipairs(Players:GetPlayers()) do
		if localPlayer == nil or plr ~= localPlayer then
			local displayName = if plr.DisplayName ~= "" then plr.DisplayName else plr.Name
			table.insert(out, {
				id = tostring(plr.UserId),
				name = displayName,
				subtitle = "@" .. plr.Name,
			})
		end
	end
	table.sort(out, function(a: TargetEntry, b: TargetEntry): boolean
		return string.lower(a.name) < string.lower(b.name)
	end)
	return out
end

local function findSelectedTarget(): TargetEntry?
	if targetType == "npc" then
		local npcList = getNpcTargets()
		if selectedNpcId == nil and #npcList > 0 then
			selectedNpcId = npcList[1].id
		end
		for _, entry in ipairs(npcList) do
			if entry.id == selectedNpcId then
				return entry
			end
		end
		return nil
	end
	local playerList = getPlayerTargets()
	for _, entry in ipairs(playerList) do
		if entry.id == selectedPlayerId then
			return entry
		end
	end
	if #playerList > 0 then
		selectedPlayerId = playerList[1].id
		return playerList[1]
	end
	selectedPlayerId = nil
	return nil
end

local function applyInboxData(raw: any): boolean
	if type(raw) ~= "table" then
		return false
	end
	if type(raw.presets) == "table" then
		local parsedPresets: { Config.VillageMailPresetDef } = {}
		for _, entry in ipairs(raw.presets) do
			if
				type(entry) == "table"
				and type(entry.id) == "string"
				and type(entry.label) == "string"
				and type(entry.body) == "string"
			then
				table.insert(parsedPresets, {
					id = entry.id,
					label = entry.label,
					body = entry.body,
				})
			end
		end
		if #parsedPresets > 0 then
			presets = parsedPresets
			local stillValid = false
			for _, p in ipairs(presets) do
				if p.id == selectedPresetId then
					stillValid = true
					break
				end
			end
			if not stillValid then
				selectedPresetId = presets[1].id
			end
		end
	end

	local parsedInbox: { Types.MailMessage } = {}
	local nextUnclaimed = 0
	if type(raw.inbox) == "table" then
		for _, entry in ipairs(raw.inbox) do
			if
				type(entry) == "table"
				and type(entry.id) == "string"
				and type(entry.body) == "string"
			then
				local claimed = entry.claimed == true
				if not claimed then
					nextUnclaimed += 1
				end
				table.insert(parsedInbox, {
					id = entry.id,
					fromName = if type(entry.fromName) == "string" and entry.fromName ~= ""
						then entry.fromName
						else "Warga Dusun",
					fromNpcId = if type(entry.fromNpcId) == "string"
							and entry.fromNpcId ~= ""
						then entry.fromNpcId
						else nil,
					presetId = if type(entry.presetId) == "string" then entry.presetId else "",
					body = entry.body,
					rewardCoins = if type(entry.rewardCoins) == "number"
						then math.max(0, math.floor(entry.rewardCoins))
						else DEFAULT_REWARD_COINS,
					rewardXp = if type(entry.rewardXp) == "number"
						then math.max(0, math.floor(entry.rewardXp))
						else 0,
					sentAt = if type(entry.sentAt) == "number"
						then math.max(0, math.floor(entry.sentAt))
						else 0,
					claimed = claimed,
				})
			end
		end
	end
	mailInbox = parsedInbox
	unclaimedCount = if type(raw.unclaimedCount) == "number"
		then math.max(0, math.floor(raw.unclaimedCount))
		else nextUnclaimed
	return true
end

local renderAll: () -> ()
local refreshInbox: () -> ()

local function updateTabStyles(): ()
	local mBtn = tabMasukBtn
	if mBtn ~= nil then
		local active = activeTab == "masuk"
		mBtn.BackgroundColor3 = if active then MAIL_TEAL else Colors.White
		mBtn.TextColor3 = if active then Colors.White else MAIL_TEAL_DARK
		mBtn.Text = if unclaimedCount > 0
			then string.format("Kotak Masuk (%d)", unclaimedCount)
			else "Kotak Masuk"
	end
	local kBtn = tabKirimBtn
	if kBtn ~= nil then
		local active = activeTab == "kirim"
		kBtn.BackgroundColor3 = if active then MAIL_TEAL else Colors.White
		kBtn.TextColor3 = if active then Colors.White else MAIL_TEAL_DARK
		kBtn.Text = "Kirim Surat"
	end
end

local function handleClaimReward(mail: Types.MailMessage): ()
	if isBusy or mail.claimed then
		return
	end
	playSfx("button_click")

	local rf = if remotesRef ~= nil then remotesRef.ClaimMailReward else nil
	if rf == nil then
		setStatus("Layanan surat dusun belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Mengambil hadiah surat...", "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, mail.id)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi kotak pos."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	if res.ok == true then
		for _, entry in ipairs(mailInbox) do
			if entry.id == mail.id and not entry.claimed then
				entry.claimed = true
				unclaimedCount = math.max(0, unclaimedCount - 1)
				break
			end
		end
		playSfx("mail_chime")
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Hadiah diambil! (+%d Koin)", DEFAULT_REWARD_COINS)
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Gagal mengambil hadiah surat."
		setStatus(msg, if res.reason == "already_claimed" then "warn" else "err")
	end

	renderAll()
	if res.ok == true or res.reason == "already_claimed" then
		task.spawn(refreshInbox)
	end
end

local function handleSendMail(): ()
	if isBusy then
		return
	end
	playSfx("button_click")

	local target = findSelectedTarget()
	if target == nil then
		setStatus("Pilih penerima surat terlebih dahulu.", "warn")
		return
	end
	local presetId = selectedPresetId
	if presetId == nil or presetId == "" then
		setStatus("Pilih kartu ucapan terlebih dahulu.", "warn")
		return
	end

	local rf = if remotesRef ~= nil then remotesRef.SendVillageMail else nil
	if rf == nil then
		setStatus("Layanan surat dusun belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus(string.format("Mengirim salam ke %s...", target.name), "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		rf,
		INVOKE_TIMEOUT,
		targetType,
		target.id,
		presetId
	)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal mengirim surat."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	if res.ok == true then
		playSfx("mail_chime")
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Salam terkirim ke %s!", target.name)
		setStatus(msg, "ok")
		renderAll()
		task.spawn(refreshInbox)
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Surat gagal dikirim. Coba lagi."
		setStatus(msg, if res.reason == "cooldown" then "warn" else "err")
		renderAll()
	end
end

local function renderInbox(container: Frame): ()
	local countText = if unclaimedCount > 0
		then string.format("%d hadiah surat belum diambil", unclaimedCount)
		else "Semua hadiah surat sudah diambil"
	local summaryLbl = createLabel(
		container,
		string.format("Kotak Masuk (%d) • %s", #mailInbox, countText),
		12,
		Colors.SlateMuted,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	summaryLbl.LayoutOrder = 1
	summaryLbl.Size = UDim2.fromScale(1, 0)
	summaryLbl.AutomaticSize = Enum.AutomaticSize.Y
	summaryLbl.TextWrapped = true

	if #mailInbox == 0 then
		local emptyCard = makeAutoCard(container, "EmptyInbox", 2, Colors.White, MAIL_BORDER, 1.2)
		addVList(emptyCard, 8)

		local emptyTitle = createLabel(
			emptyCard,
			"Kotak pos masih kosong",
			14,
			MAIL_TEAL_DARK,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		emptyTitle.LayoutOrder = 1
		emptyTitle.Size = UDim2.fromScale(1, 0)
		emptyTitle.AutomaticSize = Enum.AutomaticSize.Y
		emptyTitle.TextWrapped = true

		local emptyDesc = createLabel(
			emptyCard,
			"Kirim kartu ucapan ke warga Dusun Cimpon untuk mendapat balasan dan hadiah!",
			12,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		emptyDesc.LayoutOrder = 2
		emptyDesc.Size = UDim2.fromScale(1, 0)
		emptyDesc.AutomaticSize = Enum.AutomaticSize.Y
		emptyDesc.TextWrapped = true

		local goSendBtn = createButton(emptyCard, {
			name = "GoComposeBtn",
			layoutOrder = 3,
			size = UDim2.new(1, 0, 0, MIN_TOUCH),
			bgColor = MAIL_TEAL,
			text = "Tulis Salam Pertama",
			textColor = Colors.White,
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 10,
		})
		goSendBtn.Activated:Connect(function()
			playSfx("button_click")
			activeTab = "kirim"
			renderAll()
		end)
		return
	end

	-- Display newest mail first without mutating mailInbox.
	local orderIdx = 1
	for i = #mailInbox, 1, -1 do
		local mail = mailInbox[i]
		orderIdx += 1
		local border = if mail.claimed then MAIL_BORDER else MAIL_TEAL
		local bg = if mail.claimed then Colors.White else Color3.fromRGB(255, 253, 245)
		local strokeThick = if mail.claimed then 1.2 else 1.8
		local card = makeAutoCard(container, "Mail_" .. mail.id, orderIdx, bg, border, strokeThick)
		addVList(card, 6)

		local topRow = Instance.new("Frame")
		topRow.LayoutOrder = 1
		topRow.Size = UDim2.new(1, 0, 0, 22)
		topRow.BackgroundTransparency = 1
		topRow.Parent = card

		local senderLbl = createLabel(
			topRow,
			mail.fromName,
			14,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		senderLbl.Size = UDim2.new(0.62, 0, 1, 0)
		senderLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local stampText = if mail.claimed then "Diklaim" else formatTimestamp(mail.sentAt)
		local stampChip = Instance.new("Frame")
		stampChip.AnchorPoint = Vector2.new(1, 0.5)
		stampChip.Position = UDim2.fromScale(1, 0.5)
		stampChip.Size = UDim2.fromOffset(0, 20)
		stampChip.AutomaticSize = Enum.AutomaticSize.X
		stampChip.BackgroundColor3 = if mail.claimed then MAIL_STAMP_BG else MAIL_TEAL_SOFT
		stampChip.BorderSizePixel = 0
		stampChip.Parent = topRow
		addCorner(stampChip, 999)
		addPadding(stampChip, 0, 8, 0, 8)

		local stampLbl = createLabel(
			stampChip,
			stampText,
			11,
			if mail.claimed then Colors.SlateMuted else MAIL_TEAL_DARK,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		stampLbl.Size = UDim2.fromOffset(0, 20)
		stampLbl.AutomaticSize = Enum.AutomaticSize.X

		local presetLabel = findPresetLabel(mail.presetId)
		if presetLabel ~= nil then
			local tagLbl = createLabel(
				card,
				string.format("Kartu: %s • %s", presetLabel, formatTimestamp(mail.sentAt)),
				11,
				MAIL_TEAL_DARK,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Left
			)
			tagLbl.LayoutOrder = 2
			tagLbl.Size = UDim2.fromScale(1, 0)
			tagLbl.AutomaticSize = Enum.AutomaticSize.Y
			tagLbl.TextWrapped = true
		end

		local bodyLbl = createLabel(
			card,
			mail.body,
			13,
			Colors.SlateText,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		bodyLbl.LayoutOrder = 3
		bodyLbl.Size = UDim2.fromScale(1, 0)
		bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
		bodyLbl.TextWrapped = true

		if mail.claimed then
			local claimedLbl = createLabel(
				card,
				"Hadiah sudah diterima",
				12,
				Colors.SlateMuted,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Left
			)
			claimedLbl.LayoutOrder = 4
			claimedLbl.Size = UDim2.new(1, 0, 0, 22)
		else
			local coins = if mail.rewardCoins > 0 then mail.rewardCoins else DEFAULT_REWARD_COINS
			local claimBtn = createButton(card, {
				name = "ClaimBtn_" .. mail.id,
				layoutOrder = 4,
				size = UDim2.new(1, 0, 0, MIN_TOUCH),
				bgColor = MAIL_GOLD,
				text = string.format("Ambil Hadiah (+%d Koin)", coins),
				textColor = Colors.White,
				textSize = 13,
				font = Enum.Font.GothamBold,
				cornerRadius = 10,
			})
			claimBtn.Active = not isBusy
			claimBtn.AutoButtonColor = not isBusy
			local mailCopy = mail
			claimBtn.Activated:Connect(function()
				handleClaimReward(mailCopy)
			end)
		end
	end
end

local function renderCompose(container: Frame): ()
	local toggleRow = Instance.new("Frame")
	toggleRow.Name = "TargetToggleRow"
	toggleRow.LayoutOrder = 1
	toggleRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH)
	toggleRow.BackgroundTransparency = 1
	toggleRow.Parent = container

	local npcActive = targetType == "npc"
	local npcToggle = createButton(toggleRow, {
		name = "ToggleNpcBtn",
		position = UDim2.fromScale(0, 0),
		size = UDim2.new(0.49, 0, 0, MIN_TOUCH),
		bgColor = if npcActive then MAIL_TEAL else Colors.White,
		text = "Warga NPC",
		textColor = if npcActive then Colors.White else MAIL_TEAL_DARK,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
		strokeColor = MAIL_TEAL,
		strokeThickness = 1.2,
	})
	npcToggle.Activated:Connect(function()
		if targetType == "npc" then
			return
		end
		playSfx("button_click")
		targetType = "npc"
		renderAll()
	end)

	local plrToggle = createButton(toggleRow, {
		name = "TogglePlayerBtn",
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.fromScale(1, 0),
		size = UDim2.new(0.49, 0, 0, MIN_TOUCH),
		bgColor = if not npcActive then MAIL_TEAL else Colors.White,
		text = "Teman Server",
		textColor = if not npcActive then Colors.White else MAIL_TEAL_DARK,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
		strokeColor = MAIL_TEAL,
		strokeThickness = 1.2,
	})
	plrToggle.Activated:Connect(function()
		if targetType == "player" then
			return
		end
		playSfx("button_click")
		targetType = "player"
		renderAll()
	end)

	local targets = if targetType == "npc" then getNpcTargets() else getPlayerTargets()
	local currentTarget = findSelectedTarget()

	local targetHeader = createLabel(
		container,
		if currentTarget ~= nil
			then string.format("Penerima: %s", currentTarget.name)
			else "Pilih Penerima:",
		13,
		MAIL_TEAL_DARK,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	targetHeader.LayoutOrder = 2
	targetHeader.Size = UDim2.fromScale(1, 0)
	targetHeader.AutomaticSize = Enum.AutomaticSize.Y
	targetHeader.TextWrapped = true

	if #targets == 0 then
		local noTargetCard = makeAutoCard(container, "NoTargets", 3, Colors.White, MAIL_BORDER, 1.2)
		local noTargetLbl = createLabel(
			noTargetCard,
			"Belum ada teman lain di server saat ini. Coba kirim salam ke Warga NPC!",
			12,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		noTargetLbl.Size = UDim2.fromScale(1, 0)
		noTargetLbl.AutomaticSize = Enum.AutomaticSize.Y
		noTargetLbl.TextWrapped = true
	else
		local chipScroll = Instance.new("ScrollingFrame")
		chipScroll.Name = "TargetChipScroll"
		chipScroll.LayoutOrder = 3
		chipScroll.Size = UDim2.new(1, 0, 0, 58)
		chipScroll.BackgroundTransparency = 1
		chipScroll.BorderSizePixel = 0
		chipScroll.ScrollingDirection = Enum.ScrollingDirection.X
		chipScroll.ScrollBarThickness = 4
		chipScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		chipScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
		chipScroll.Parent = container
		addPadding(chipScroll, 2, 4, 8, 2)

		local chipLayout = Instance.new("UIListLayout")
		chipLayout.FillDirection = Enum.FillDirection.Horizontal
		chipLayout.SortOrder = Enum.SortOrder.LayoutOrder
		chipLayout.Padding = UDim.new(0, 8)
		chipLayout.Parent = chipScroll

		for idx, entry in ipairs(targets) do
			local isSelected = currentTarget ~= nil and currentTarget.id == entry.id
			local chip = createButton(chipScroll, {
				name = "Chip_" .. entry.id,
				layoutOrder = idx,
				size = UDim2.fromOffset(0, MIN_TOUCH),
				automaticSize = Enum.AutomaticSize.X,
				bgColor = if isSelected then MAIL_TEAL else Colors.White,
				text = entry.name,
				textColor = if isSelected then Colors.White else Colors.SlateText,
				textSize = 12,
				font = Enum.Font.GothamBold,
				cornerRadius = 10,
				strokeColor = if isSelected then MAIL_TEAL_DARK else MAIL_BORDER,
				strokeThickness = if isSelected then 1.8 else 1.2,
			})
			addPadding(chip, 0, 12, 0, 12)
			local entryCopy = entry
			chip.Activated:Connect(function()
				playSfx("button_click")
				if targetType == "npc" then
					selectedNpcId = entryCopy.id
				else
					selectedPlayerId = entryCopy.id
				end
				renderAll()
			end)
		end
	end

	local presetHeader = createLabel(
		container,
		"Pilih Kartu Ucapan Aman (Preset)",
		13,
		MAIL_TEAL_DARK,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	presetHeader.LayoutOrder = 4
	presetHeader.Size = UDim2.fromScale(1, 0)
	presetHeader.AutomaticSize = Enum.AutomaticSize.Y
	presetHeader.TextWrapped = true

	local orderCursor = 4
	for _, preset in ipairs(presets) do
		orderCursor += 1
		local isSelected = selectedPresetId == preset.id
		local cardBtn = Instance.new("TextButton")
		cardBtn.Name = "Preset_" .. preset.id
		cardBtn.LayoutOrder = orderCursor
		cardBtn.Size = UDim2.fromScale(1, 0)
		cardBtn.AutomaticSize = Enum.AutomaticSize.Y
		cardBtn.BackgroundColor3 = if isSelected then MAIL_TEAL_SOFT else Colors.White
		cardBtn.BorderSizePixel = 0
		cardBtn.Text = ""
		cardBtn.AutoButtonColor = true
		cardBtn.Parent = container
		addCorner(cardBtn, 12)
		addStroke(
			cardBtn,
			if isSelected then MAIL_TEAL else MAIL_BORDER,
			if isSelected then 2.0 else 1.2
		)
		addPadding(cardBtn, 10, 12, 10, 12)

		local minConstraint = Instance.new("UISizeConstraint")
		minConstraint.MinSize = Vector2.new(0, MIN_TOUCH)
		minConstraint.Parent = cardBtn

		addVList(cardBtn, 3)

		local pTitle = createLabel(
			cardBtn,
			preset.label,
			13,
			if isSelected then MAIL_TEAL_DARK else Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		pTitle.LayoutOrder = 1
		pTitle.Size = UDim2.fromScale(1, 0)
		pTitle.AutomaticSize = Enum.AutomaticSize.Y
		pTitle.TextWrapped = true

		local pBody = createLabel(
			cardBtn,
			preset.body,
			12,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		pBody.LayoutOrder = 2
		pBody.Size = UDim2.fromScale(1, 0)
		pBody.AutomaticSize = Enum.AutomaticSize.Y
		pBody.TextWrapped = true

		local presetIdCopy = preset.id
		cardBtn.Activated:Connect(function()
			playSfx("button_click")
			selectedPresetId = presetIdCopy
			renderAll()
		end)
	end

	orderCursor += 1
	local canSend = not isBusy and currentTarget ~= nil and selectedPresetId ~= nil
	local sendBtn = createButton(container, {
		name = "SendMailBtn",
		layoutOrder = orderCursor,
		size = UDim2.new(1, 0, 0, 48),
		bgColor = if canSend then MAIL_TEAL else Colors.SlateMuted,
		text = "Kirim Salam",
		textColor = Colors.White,
		textSize = 14,
		font = Enum.Font.GothamBold,
		cornerRadius = 12,
	})
	sendBtn.Active = canSend
	sendBtn.AutoButtonColor = canSend
	sendBtn.Activated:Connect(function()
		handleSendMail()
	end)

	orderCursor += 1
	local safeNote = createLabel(
		container,
		"Hanya memakai kartu ucapan preset resmi demi keamanan bersama.",
		11,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	safeNote.LayoutOrder = orderCursor
	safeNote.Size = UDim2.fromScale(1, 0)
	safeNote.AutomaticSize = Enum.AutomaticSize.Y
	safeNote.TextWrapped = true
end

renderAll = function(): ()
	updateTabStyles()
	local container = contentFrame
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 10)
	if activeTab == "masuk" then
		renderInbox(container)
	else
		renderCompose(container)
	end
end

refreshInbox = function(): ()
	if remotesRef == nil then
		return
	end
	local rf = remotesRef.GetVillageMail
	if rf == nil then
		return
	end
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT)
	if not ok then
		if panelOpen then
			setStatus("Gagal memuat kotak surat.", "err")
		end
		return
	end
	if type(res) == "table" and res.ok == true then
		applyInboxData(res.data)
	elseif type(res) == "table" and type(res.message) == "string" and panelOpen then
		setStatus(res.message, "warn")
	end
	if panelOpen then
		renderAll()
	end
end

local function buildGui(): ()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = DISPLAY_ORDER
	gui.Enabled = false
	gui.Parent = playerGui
	screenGui = gui

	local modalShell = createModalShell(gui, {
		title = "Kotak Pos Dusun Cimpon",
		backdropName = "VillageMailBackdrop",
		cardName = "VillageMailCard",
		headerColor1 = MAIL_TEAL,
		headerColor2 = MAIL_TEAL_DARK,
		cardColor = MAIL_CREAM,
		borderColor = MAIL_TEAL,
		cardSize = UDim2.fromScale(0.94, 0.88),
		maxSize = Vector2.new(580, 660),
		minSize = Vector2.new(300, 300),
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 10,
		bodyPadBottom = 10,
		bodyPadLeft = 10,
	})
	shell = modalShell

	modalShell.header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	modalShell.body.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	modalShell.body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT)
	modalShell.closeButton.Size = UDim2.fromOffset(78, MIN_TOUCH)
	modalShell.titleLabel.TextSize = 16

	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Size = UDim2.new(1, 0, 0, TAB_BAR_HEIGHT)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = modalShell.body

	local mBtn = createButton(tabBar, {
		name = "TabMasukBtn",
		position = UDim2.fromScale(0, 0),
		size = UDim2.new(0.49, 0, 0, MIN_TOUCH),
		bgColor = MAIL_TEAL,
		text = "Kotak Masuk",
		textColor = Colors.White,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
		strokeColor = MAIL_TEAL,
		strokeThickness = 1.2,
	})
	tabMasukBtn = mBtn

	local kBtn = createButton(tabBar, {
		name = "TabKirimBtn",
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.fromScale(1, 0),
		size = UDim2.new(0.49, 0, 0, MIN_TOUCH),
		bgColor = Colors.White,
		text = "Kirim Surat",
		textColor = MAIL_TEAL_DARK,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
		strokeColor = MAIL_TEAL,
		strokeThickness = 1.2,
	})
	tabKirimBtn = kBtn

	local banner = createLabel(
		modalShell.body,
		"",
		12,
		STATUS_STYLES.info.fg,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	banner.Name = "StatusBanner"
	banner.BackgroundTransparency = 0
	banner.BackgroundColor3 = STATUS_STYLES.info.bg
	banner.Position = UDim2.fromOffset(0, TAB_BAR_HEIGHT + 2)
	banner.Size = UDim2.new(1, 0, 0, 36)
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 4, 8, 4, 8)
	statusBanner = banner

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "VillageMailScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, TAB_BAR_HEIGHT + 44)
	scroller.Size = UDim2.new(1, 0, 1, -(TAB_BAR_HEIGHT + 44))
	scroller.ScrollBarThickness = 5
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addPadding(scroller, 2, 6, 12, 2)
	scrollFrame = scroller

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.Parent = scroller
	contentFrame = content

	table.insert(
		connections,
		mBtn.Activated:Connect(function()
			if activeTab == "masuk" then
				return
			end
			playSfx("button_click")
			activeTab = "masuk"
			scroller.CanvasPosition = Vector2.zero
			renderAll()
		end)
	)
	table.insert(
		connections,
		kBtn.Activated:Connect(function()
			if activeTab == "kirim" then
				return
			end
			playSfx("button_click")
			activeTab = "kirim"
			scroller.CanvasPosition = Vector2.zero
			renderAll()
		end)
	)
	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			playSfx("button_click")
			VillageMailUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				VillageMailUI.close()
			end
		end)
	)
	table.insert(
		connections,
		Players.PlayerAdded:Connect(function()
			if panelOpen and activeTab == "kirim" and targetType == "player" then
				renderAll()
			end
		end)
	)
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function()
			if panelOpen and activeTab == "kirim" and targetType == "player" then
				renderAll()
			end
		end)
	)

	gui.Destroying:Connect(function()
		for _, conn in ipairs(connections) do
			if conn.Connected then
				conn:Disconnect()
			end
		end
		table.clear(connections)
		screenGui = nil
		shell = nil
		tabMasukBtn = nil
		tabKirimBtn = nil
		statusBanner = nil
		scrollFrame = nil
		contentFrame = nil
		panelOpen = false
		initialized = false
	end)
end

function VillageMailUI.init(remotes: any, opts: InitOptions?): ()
	remotesRef = remotes
	if opts ~= nil then
		sfxHook = opts.playSfx or opts.onSfx
		onCloseHook = opts.onClose
	end
	if initialized then
		return
	end
	initialized = true
	buildGui()
	renderAll()
end

function VillageMailUI.open(targetNpcId: string?): ()
	if not initialized then
		return
	end
	if type(targetNpcId) == "string" and targetNpcId ~= "" then
		targetType = "npc"
		selectedNpcId = targetNpcId
		activeTab = "kirim"
	else
		activeTab = "masuk"
	end
	panelOpen = true
	setStatus("", "info")
	local gui = screenGui
	local modalShell = shell
	if gui ~= nil then
		gui.Enabled = true
	end
	if modalShell ~= nil then
		modalShell.backdrop.Visible = true
	end
	local scroller = scrollFrame
	if scroller ~= nil then
		scroller.CanvasPosition = Vector2.zero
	end
	playSfx("mail_chime")
	renderAll()
	task.spawn(refreshInbox)
end

function VillageMailUI.close(): ()
	if not panelOpen then
		return
	end
	panelOpen = false
	local gui = screenGui
	local modalShell = shell
	if modalShell ~= nil then
		modalShell.backdrop.Visible = false
	end
	if gui ~= nil then
		gui.Enabled = false
	end
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function VillageMailUI.isOpen(): boolean
	return panelOpen
end

return VillageMailUI
