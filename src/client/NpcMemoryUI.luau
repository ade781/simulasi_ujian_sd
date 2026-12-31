--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type InitOptions = {
	playSfx: ((key: string) -> ())?,
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

type GiftCategory = "crop" | "dish" | "fish"

type GiftItemEntry = {
	id: string,
	name: string,
}

type NpcMemoryData = {
	affinity: number,
	tier: string,
	talkCount: number,
	lastTalkDay: number,
	lastTopic: string,
	lastGiftDay: number,
	giftsGiven: number,
	birthdayClaimedCycle: number,
	favoriteGiftId: string?,
	isBirthdayToday: boolean,
	birthdayClaimedToday: boolean,
}

local GUI_NAME = "NpcMemoryGui"
local DISPLAY_ORDER = 29
local MIN_TOUCH = 44
local HEADER_HEIGHT = 56
local INVOKE_TIMEOUT = 10
local MAX_AFFINITY = math.max(1, Config.NPC_MEMORY_CONFIG.maxAffinity)

local Colors = CompetitionUIHelpers.Colors
local UIv7 = SchoolPalette.UIv7
local addCorner = CompetitionUIHelpers.addCorner
local addPadding = CompetitionUIHelpers.addPadding
local addStroke = CompetitionUIHelpers.addStroke
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createButton = CompetitionUIHelpers.createButton
local createCard = CompetitionUIHelpers.createCard
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell
local createProgressBar = CompetitionUIHelpers.createProgressBar

local TIER_ORDER: { [string]: number } = table.freeze({
	kenal = 1,
	akrab = 2,
	sahabat = 3,
	keluarga = 4,
})

local TIER_META: { [string]: { label: string, color: Color3 } } = table.freeze({
	kenal = { label = "Kenal", color = UIv7.TierKenal },
	akrab = { label = "Akrab", color = UIv7.TierAkrab },
	sahabat = { label = "Sahabat", color = UIv7.TierSahabat },
	keluarga = { label = "Keluarga", color = UIv7.TierKeluarga },
})

local GIFT_CATEGORIES: { { id: GiftCategory, label: string } } = table.freeze({
	{ id = "crop", label = "Tanaman" },
	{ id = "dish", label = "Masakan" },
	{ id = "fish", label = "Ikan" },
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(224, 242, 254), fg = Color3.fromRGB(7, 89, 133) },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local GIFT_ITEMS_BY_CATEGORY: { [GiftCategory]: { GiftItemEntry } } = {
	crop = {},
	dish = {},
	fish = {},
}
local GIFT_NAME_BY_ID: { [string]: string } = {}

local function registerGiftList(cat: GiftCategory, source: { any }): ()
	local list = GIFT_ITEMS_BY_CATEGORY[cat]
	for _, item in ipairs(source) do
		if type(item) == "table" and type(item.id) == "string" and type(item.name) == "string" then
			table.insert(list, { id = item.id, name = item.name })
			GIFT_NAME_BY_ID[item.id] = item.name
		end
	end
end

registerGiftList("crop", Config.FARM_CONFIG.crops)
registerGiftList("dish", Config.KITCHEN_CONFIG.recipes)
registerGiftList("fish", Config.FISHING_CONFIG.species)

local NpcMemoryUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local isLoading = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local activeNpcId: string? = nil
local openedFromList = false
local memoriesByNpc: { [string]: NpcMemoryData } = {}
local selectedCategory: GiftCategory = "crop"
local selectedItemId: string? = nil
local claimedInSession: { [string]: boolean } = {}
local openToken = 0

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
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

local function formatNpcName(npcId: string): string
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

local function formatGiftName(giftId: string?): string
	if giftId == nil or giftId == "" then
		return "Belum diketahui"
	end
	return GIFT_NAME_BY_ID[giftId] or formatNpcName(giftId)
end

local function resolveTierMeta(tier: string): { label: string, color: Color3 }
	return TIER_META[tier] or TIER_META.kenal
end

local function createTierBadge(parent: Instance, tier: string, order: number?): Frame
	local meta = resolveTierMeta(tier)
	local pill = Instance.new("Frame")
	pill.Name = "TierBadge"
	if order ~= nil then
		pill.LayoutOrder = order
	end
	pill.Size = UDim2.fromOffset(0, 24)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = meta.color
	pill.BorderSizePixel = 0
	pill.Parent = parent
	addCorner(pill, 999)
	addPadding(pill, 0, 10, 0, 10)

	local lbl = createLabel(
		pill,
		meta.label,
		11,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	lbl.Size = UDim2.fromOffset(0, 24)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	return pill
end

local function ensureValidSelectedItem(): ()
	local list = GIFT_ITEMS_BY_CATEGORY[selectedCategory]
	if selectedItemId ~= nil then
		for _, item in ipairs(list) do
			if item.id == selectedItemId then
				return
			end
		end
	end
	selectedItemId = if #list > 0 then list[1].id else nil
end

local function parseMemory(raw: any): NpcMemoryData?
	if type(raw) ~= "table" then
		return nil
	end
	local affinity = if type(raw.affinity) == "number"
		then math.clamp(math.floor(raw.affinity), 0, MAX_AFFINITY)
		else 0
	local tier = if type(raw.tier) == "string" and TIER_META[raw.tier] ~= nil
		then raw.tier
		else "kenal"
	local talkCount = if type(raw.talkCount) == "number" and raw.talkCount >= 0
		then math.floor(raw.talkCount)
		else 0
	local lastTalkDay = if type(raw.lastTalkDay) == "number" and raw.lastTalkDay >= 0
		then math.floor(raw.lastTalkDay)
		else 0
	local lastTopic = if type(raw.lastTopic) == "string" then raw.lastTopic else ""
	local lastGiftDay = if type(raw.lastGiftDay) == "number" and raw.lastGiftDay >= 0
		then math.floor(raw.lastGiftDay)
		else 0
	local giftsGiven = if type(raw.giftsGiven) == "number" and raw.giftsGiven >= 0
		then math.floor(raw.giftsGiven)
		else 0
	local birthdayClaimedCycle = if type(raw.birthdayClaimedCycle) == "number"
			and raw.birthdayClaimedCycle >= 0
		then math.floor(raw.birthdayClaimedCycle)
		else 0
	local favoriteGiftId: string? = if type(raw.favoriteGiftId) == "string"
			and raw.favoriteGiftId ~= ""
		then raw.favoriteGiftId
		else nil
	return {
		affinity = affinity,
		tier = tier,
		talkCount = talkCount,
		lastTalkDay = lastTalkDay,
		lastTopic = lastTopic,
		lastGiftDay = lastGiftDay,
		giftsGiven = giftsGiven,
		birthdayClaimedCycle = birthdayClaimedCycle,
		favoriteGiftId = favoriteGiftId,
		isBirthdayToday = raw.isBirthdayToday == true,
		birthdayClaimedToday = raw.birthdayClaimedToday == true,
	}
end

local function makeFallbackMemory(): NpcMemoryData
	return {
		affinity = 0,
		tier = "kenal",
		talkCount = 0,
		lastTalkDay = 0,
		lastTopic = "",
		lastGiftDay = 0,
		giftsGiven = 0,
		birthdayClaimedCycle = 0,
		favoriteGiftId = nil,
		isBirthdayToday = false,
		birthdayClaimedToday = false,
	}
end

local renderAll: () -> ()
local refreshData: (targetNpcId: string?) -> ()

local function handleClaimBirthday(npcId: string): ()
	if isBusy then
		return
	end
	playSfx("button_click")

	local rf = if remotesRef ~= nil then remotesRef.NpcBirthdayClaim else nil
	if rf == nil then
		setStatus("Layanan kado ulang tahun belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Mengklaim kado ulang tahun...", "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, npcId)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi server."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	local updated = parseMemory(res.memory)
	if updated ~= nil then
		memoriesByNpc[npcId] = updated
	end

	if res.ok == true then
		claimedInSession[npcId] = true
		playSfx("birthday_tune")
		local msg = if type(res.message) == "string"
			then res.message
			else "Kado ulang tahun berhasil diklaim!"
		setStatus(msg, "ok")
	else
		if res.reason == "already_claimed" then
			claimedInSession[npcId] = true
		end
		local msg = if type(res.message) == "string"
			then res.message
			else "Gagal mengklaim kado ulang tahun."
		setStatus(msg, if res.reason == "already_claimed" then "warn" else "err")
	end
	renderAll()
end

local function handleGiveGift(npcId: string): ()
	if isBusy then
		return
	end
	playSfx("button_click")
	ensureValidSelectedItem()
	local itemId = selectedItemId
	if itemId == nil then
		setStatus("Pilih item hadiah terlebih dahulu.", "warn")
		return
	end

	local rf = if remotesRef ~= nil then remotesRef.GiftNpcItem else nil
	if rf == nil then
		setStatus("Layanan hadiah belum tersedia.", "err")
		return
	end

	local itemType = selectedCategory
	local itemLabel = formatGiftName(itemId)
	isBusy = true
	setStatus(string.format("Memberikan %s...", itemLabel), "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		rf,
		INVOKE_TIMEOUT,
		npcId,
		itemType,
		itemId
	)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi server."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	local updated = parseMemory(res.memory)
	if updated ~= nil then
		memoriesByNpc[npcId] = updated
	end

	if res.ok == true then
		playSfx("gift_sparkle")
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Berhasil memberi %s!", itemLabel)
		if res.badgeAwarded == true then
			msg = msg .. " Lencana Sahabat Cimpon terbuka!"
		end
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Hadiah gagal diberikan."
		local kind: "warn" | "err" = if res.reason == "gift_cooldown" then "warn" else "err"
		setStatus(msg, kind)
	end
	renderAll()
end

local function renderHeaderRow(
	parent: Instance,
	npcId: string,
	memory: NpcMemoryData,
	order: number
): ()
	local row = Instance.new("Frame")
	row.Name = "HeaderRow"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local nameLbl = createLabel(
		row,
		formatNpcName(npcId),
		15,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	nameLbl.Size = UDim2.new(1, -96, 1, 0)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local badge = createTierBadge(row, memory.tier)
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.fromScale(1, 0.5)
end

local function renderAffinityBlock(
	parent: Instance,
	memory: NpcMemoryData,
	order: number
): ()
	local block = Instance.new("Frame")
	block.Name = "AffinityBlock"
	block.LayoutOrder = order
	block.Size = UDim2.fromScale(1, 0)
	block.AutomaticSize = Enum.AutomaticSize.Y
	block.BackgroundTransparency = 1
	block.Parent = parent
	addVList(block, 4)

	local meta = resolveTierMeta(memory.tier)
	local ratio = math.clamp(memory.affinity / MAX_AFFINITY, 0, 1)

	local lbl = createLabel(
		block,
		string.format("Kedekatan: %d / %d (%s)", memory.affinity, MAX_AFFINITY, meta.label),
		12,
		Colors.SlateMuted,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	lbl.LayoutOrder = 1
	lbl.Size = UDim2.new(1, 0, 0, 18)

	local bar = createProgressBar(
		block,
		"AffinityBar",
		UDim2.new(1, 0, 0, 10),
		nil,
		Colors.SoftSurface,
		meta.color,
		5,
		ratio
	)
	bar.track.LayoutOrder = 2
end

local function renderGiftPicker(container: Frame, npcId: string, order: number): ()
	ensureValidSelectedItem()

	local picker = makeAutoCard(
		container,
		"GiftPickerCard",
		order,
		Colors.White,
		Colors.CreamCardBorder,
		1.2
	)
	addVList(picker, 8)

	local title = createLabel(
		picker,
		"Beri Hadiah Warga",
		14,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	title.LayoutOrder = 1
	title.Size = UDim2.new(1, 0, 0, 20)

	local catRow = Instance.new("Frame")
	catRow.Name = "CategoryRow"
	catRow.LayoutOrder = 2
	catRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH)
	catRow.BackgroundTransparency = 1
	catRow.Parent = picker

	local catLayout = Instance.new("UIGridLayout")
	catLayout.CellSize = UDim2.new(1 / 3, -4, 0, MIN_TOUCH)
	catLayout.CellPadding = UDim2.fromOffset(6, 0)
	catLayout.SortOrder = Enum.SortOrder.LayoutOrder
	catLayout.Parent = catRow

	for idx, cat in ipairs(GIFT_CATEGORIES) do
		local isSelected = selectedCategory == cat.id
		local catBtn = createButton(catRow, {
			name = "CatBtn_" .. cat.id,
			text = cat.label,
			bgColor = if isSelected then Colors.PrimaryIndigo else Colors.SoftSurface,
			textColor = if isSelected then Colors.White else Colors.SlateText,
			textSize = 12,
			font = Enum.Font.GothamBold,
			cornerRadius = 8,
			layoutOrder = idx,
			strokeColor = if isSelected then Colors.PrimaryIndigoDark else Colors.SoftBorder,
			strokeThickness = 1,
		})
		local catId = cat.id
		catBtn.Activated:Connect(function()
			if isBusy or selectedCategory == catId then
				return
			end
			playSfx("button_click")
			selectedCategory = catId
			selectedItemId = nil
			ensureValidSelectedItem()
			renderAll()
		end)
	end

	local chipGrid = Instance.new("Frame")
	chipGrid.Name = "ItemChips"
	chipGrid.LayoutOrder = 3
	chipGrid.Size = UDim2.fromScale(1, 0)
	chipGrid.AutomaticSize = Enum.AutomaticSize.Y
	chipGrid.BackgroundTransparency = 1
	chipGrid.Parent = picker

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -3, 0, MIN_TOUCH)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = chipGrid

	local items = GIFT_ITEMS_BY_CATEGORY[selectedCategory]
	for idx, item in ipairs(items) do
		local isPicked = selectedItemId == item.id
		local chip = createButton(chipGrid, {
			name = "Chip_" .. item.id,
			text = item.name,
			bgColor = if isPicked then Colors.SoftSelected else Colors.SoftSurface,
			textColor = if isPicked then Colors.PrimaryIndigoDark else Colors.SlateText,
			textSize = 12,
			font = Enum.Font.GothamBold,
			cornerRadius = 8,
			layoutOrder = idx,
			strokeColor = if isPicked then Colors.PrimaryIndigo else Colors.SoftBorder,
			strokeThickness = if isPicked then 1.6 else 1,
		})
		chip.TextWrapped = true
		chip.TextTruncate = Enum.TextTruncate.AtEnd
		addPadding(chip, 2, 6, 2, 6)
		local itemIdCopy = item.id
		chip.Activated:Connect(function()
			if isBusy then
				return
			end
			playSfx("button_click")
			selectedItemId = itemIdCopy
			renderAll()
		end)
	end

	local selectedLabel = if selectedItemId ~= nil
		then string.format("Beri Hadiah (%s)", formatGiftName(selectedItemId))
		else "Beri Hadiah"
	local canSend = not isBusy and selectedItemId ~= nil
	local sendBtn = createButton(picker, {
		name = "GiveGiftBtn",
		size = UDim2.new(1, 0, 0, MIN_TOUCH),
		bgColor = if canSend then Colors.EmeraldSuccess else Colors.SlateMuted,
		text = selectedLabel,
		textColor = Colors.White,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
		layoutOrder = 4,
	})
	sendBtn.Active = canSend
	sendBtn.AutoButtonColor = canSend
	sendBtn.Activated:Connect(function()
		handleGiveGift(npcId)
	end)
end

local function renderFocusedNpc(container: Frame, npcId: string): ()
	local memory = memoriesByNpc[npcId] or makeFallbackMemory()
	local meta = resolveTierMeta(memory.tier)
	local order = 1

	if openedFromList then
		local backBtn = createButton(container, {
			name = "BackToListBtn",
			size = UDim2.new(0, 148, 0, MIN_TOUCH),
			bgColor = Colors.SoftSurface,
			text = "< Daftar Warga",
			textColor = Colors.SlateText,
			textSize = 12,
			font = Enum.Font.GothamBold,
			cornerRadius = 8,
			layoutOrder = order,
			strokeColor = Colors.SoftBorder,
			strokeThickness = 1,
		})
		order += 1
		backBtn.Activated:Connect(function()
			if isBusy then
				return
			end
			playSfx("button_click")
			activeNpcId = nil
			setStatus("", "info")
			renderAll()
			task.spawn(refreshData, nil)
		end)
	end

	if memory.isBirthdayToday then
		local bdayCard = makeAutoCard(
			container,
			"BirthdayBanner",
			order,
			UIv7.BirthdayPink,
			Color3.fromRGB(190, 24, 93),
			1.5
		)
		order += 1
		addVList(bdayCard, 8)

		local bdayText = createLabel(
			bdayCard,
			string.format("Hari ini ulang tahun %s!", formatNpcName(npcId)),
			14,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		bdayText.LayoutOrder = 1
		bdayText.Size = UDim2.fromScale(1, 0)
		bdayText.AutomaticSize = Enum.AutomaticSize.Y
		bdayText.TextWrapped = true

		local claimed = claimedInSession[npcId] == true or memory.birthdayClaimedToday == true
		local claimBtn = createButton(bdayCard, {
			name = "ClaimBirthdayBtn",
			size = UDim2.new(1, 0, 0, MIN_TOUCH),
			bgColor = if claimed then Colors.SoftSurface else Colors.White,
			text = if claimed then "Kado Ultah Diklaim" else "Klaim Kado Ultah",
			textColor = if claimed then Colors.SlateMuted else Color3.fromRGB(190, 24, 93),
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 10,
			layoutOrder = 2,
		})
		claimBtn.Active = not isBusy and not claimed
		claimBtn.AutoButtonColor = not isBusy and not claimed
		claimBtn.Activated:Connect(function()
			handleClaimBirthday(npcId)
		end)
	end

	local card = makeAutoCard(container, "NpcMemoryCard", order, Colors.White, meta.color, 1.5)
	order += 1
	addVList(card, 8)

	renderHeaderRow(card, npcId, memory, 1)
	renderAffinityBlock(card, memory, 2)

	local talkText = string.format(
		"Ngobrol: %dx  •  Hadiah: %dx",
		memory.talkCount,
		memory.giftsGiven
	)
	local statsLbl = createLabel(
		card,
		talkText,
		12,
		Colors.SlateText,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	statsLbl.LayoutOrder = 3
	statsLbl.Size = UDim2.fromScale(1, 0)
	statsLbl.AutomaticSize = Enum.AutomaticSize.Y
	statsLbl.TextWrapped = true

	local topicValue = if memory.lastTopic ~= ""
		then memory.lastTopic
		else "Belum ada kenangan obrolan"
	local topicLbl = createLabel(
		card,
		"Kenangan terakhir: " .. topicValue,
		12,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	topicLbl.LayoutOrder = 4
	topicLbl.Size = UDim2.fromScale(1, 0)
	topicLbl.AutomaticSize = Enum.AutomaticSize.Y
	topicLbl.TextWrapped = true

	local favBox = Instance.new("Frame")
	favBox.Name = "FavoriteGiftHint"
	favBox.LayoutOrder = 5
	favBox.Size = UDim2.fromScale(1, 0)
	favBox.AutomaticSize = Enum.AutomaticSize.Y
	favBox.BackgroundColor3 = Colors.CreamCard
	favBox.BorderSizePixel = 0
	favBox.Parent = card
	addCorner(favBox, 8)
	addStroke(favBox, Colors.CreamCardBorder, 1)
	addPadding(favBox, 6, 10, 6, 10)

	local favLbl = createLabel(
		favBox,
		"Petunjuk hadiah favorit: " .. formatGiftName(memory.favoriteGiftId),
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	favLbl.Size = UDim2.fromScale(1, 0)
	favLbl.AutomaticSize = Enum.AutomaticSize.Y
	favLbl.TextWrapped = true

	renderGiftPicker(container, npcId, order)
end

local function renderMemoryList(container: Frame): ()
	local entries: { { id: string, data: NpcMemoryData } } = {}
	for npcId, data in pairs(memoriesByNpc) do
		table.insert(entries, { id = npcId, data = data })
	end
	table.sort(entries, function(a, b)
		if a.data.isBirthdayToday ~= b.data.isBirthdayToday then
			return a.data.isBirthdayToday
		end
		if a.data.affinity ~= b.data.affinity then
			return a.data.affinity > b.data.affinity
		end
		local orderA = TIER_ORDER[a.data.tier] or 0
		local orderB = TIER_ORDER[b.data.tier] or 0
		if orderA ~= orderB then
			return orderA > orderB
		end
		return a.id < b.id
	end)

	local subtitle = createLabel(
		container,
		if isLoading
			then "Memuat kenangan warga..."
			else string.format("Daftar Kenangan Warga (%d)", #entries),
		13,
		Colors.PrimaryIndigoDark,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	subtitle.LayoutOrder = 1
	subtitle.Size = UDim2.new(1, 0, 0, 22)

	if #entries == 0 and not isLoading then
		local empty = makeAutoCard(
			container,
			"EmptyCard",
			2,
			Colors.White,
			Colors.CreamCardBorder,
			1.2
		)
		local msg = createLabel(
			empty,
			"Belum ada kenangan warga. Sapa guru dan warga Dusun Cimpon untuk memulai!",
			13,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		msg.Size = UDim2.fromScale(1, 0)
		msg.AutomaticSize = Enum.AutomaticSize.Y
		msg.TextWrapped = true
		return
	end

	for idx, entry in ipairs(entries) do
		local memory = entry.data
		local meta = resolveTierMeta(memory.tier)
		local border = if memory.isBirthdayToday then UIv7.BirthdayPink else meta.color

		local card = makeAutoCard(
			container,
			"NpcRow_" .. entry.id,
			idx + 1,
			Colors.White,
			border,
			if memory.isBirthdayToday then 2 else 1.2
		)
		addVList(card, 6)

		renderHeaderRow(card, entry.id, memory, 1)
		renderAffinityBlock(card, memory, 2)

		local topicShort = if memory.lastTopic ~= ""
			then memory.lastTopic
			else "Belum ada kenangan obrolan"
		local detailLbl = createLabel(
			card,
			string.format("Ngobrol %dx  •  %s", memory.talkCount, topicShort),
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		detailLbl.LayoutOrder = 3
		detailLbl.Size = UDim2.fromScale(1, 0)
		detailLbl.AutomaticSize = Enum.AutomaticSize.Y
		detailLbl.TextWrapped = true

		local openBtn = createButton(card, {
			name = "OpenNpcBtn_" .. entry.id,
			size = UDim2.new(1, 0, 0, MIN_TOUCH),
			bgColor = if memory.isBirthdayToday then UIv7.BirthdayPink else Colors.PrimaryIndigo,
			text = if memory.isBirthdayToday
				then "Ulang Tahun! Buka & Klaim"
				else "Lihat Kenangan & Hadiah",
			textColor = Colors.White,
			textSize = 12,
			font = Enum.Font.GothamBold,
			cornerRadius = 8,
			layoutOrder = 4,
		})
		local idCopy = entry.id
		openBtn.Activated:Connect(function()
			playSfx("button_click")
			openedFromList = true
			activeNpcId = idCopy
			setStatus("", "info")
			renderAll()
			local scroller = scrollFrame
			if scroller ~= nil then
				scroller.CanvasPosition = Vector2.zero
			end
			task.spawn(refreshData, idCopy)
		end)
	end
end

renderAll = function(): ()
	local container = contentFrame
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 10)

	local modalShell = shell
	if modalShell ~= nil then
		modalShell.titleLabel.Text = if activeNpcId ~= nil
			then formatNpcName(activeNpcId)
			else "Kenangan Warga"
	end

	if activeNpcId ~= nil then
		renderFocusedNpc(container, activeNpcId)
	else
		renderMemoryList(container)
	end
end

refreshData = function(targetNpcId: string?): ()
	if remotesRef == nil then
		return
	end
	local rf = remotesRef.GetNpcMemory
	if rf == nil then
		setStatus("Layanan memori NPC belum tersedia.", "err")
		return
	end

	local token = openToken
	isLoading = true
	if panelOpen then
		renderAll()
	end

	local ok, res = if targetNpcId ~= nil
		then RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, targetNpcId)
		else RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT)
	if token ~= openToken then
		return
	end
	isLoading = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu."
			else "Gagal memuat kenangan warga."
		setStatus(msg, "err")
	elseif targetNpcId ~= nil then
		local parsed = parseMemory(res)
		if parsed ~= nil then
			memoriesByNpc[targetNpcId] = parsed
		end
	elseif type(res) == "table" then
		local fresh: { [string]: NpcMemoryData } = {}
		for npcId, raw in pairs(res) do
			if type(npcId) == "string" and npcId ~= "" then
				local parsed = parseMemory(raw)
				if parsed ~= nil then
					fresh[npcId] = parsed
				end
			end
		end
		memoriesByNpc = fresh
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
		title = "Kenangan Warga",
		backdropName = "NpcMemoryBackdrop",
		cardName = "NpcMemoryCard",
		headerColor1 = Colors.PrimaryIndigo,
		headerColor2 = Colors.PrimaryIndigoDark,
		cardColor = Colors.CreamCard,
		borderColor = Colors.PrimaryIndigo,
		cardSize = UDim2.fromScale(0.94, 0.88),
		maxSize = Vector2.new(580, 660),
		minSize = Vector2.new(300, 280),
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
	banner.Size = UDim2.new(1, 0, 0, 38)
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 4, 8, 4, 8)
	statusBanner = banner

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "NpcMemoryScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, 46)
	scroller.Size = UDim2.new(1, 0, 1, -46)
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
		modalShell.closeButton.Activated:Connect(function()
			playSfx("button_click")
			NpcMemoryUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				NpcMemoryUI.close()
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
		scrollFrame = nil
		statusBanner = nil
		contentFrame = nil
		panelOpen = false
		initialized = false
	end)
end

function NpcMemoryUI.init(remotes: any, opts: InitOptions?): ()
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

function NpcMemoryUI.open(npcId: string?): ()
	if not initialized then
		return
	end
	openToken += 1
	panelOpen = true
	local cleanId = if type(npcId) == "string" and npcId ~= "" then npcId else nil
	activeNpcId = cleanId
	openedFromList = false
	setStatus("", "info")
	ensureValidSelectedItem()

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
	renderAll()
	task.spawn(refreshData, cleanId)
end

function NpcMemoryUI.close(): ()
	if not panelOpen then
		return
	end
	openToken += 1
	panelOpen = false
	isLoading = false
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

function NpcMemoryUI.isOpen(): boolean
	return panelOpen
end

return NpcMemoryUI
