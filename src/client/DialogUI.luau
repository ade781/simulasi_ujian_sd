--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type NpcMetaPayload = {
	familyId: string?,
	surname: string?,
	relation: string?,
	role: string?,
	activity: string?,
	weatherId: string?,
	isRaining: boolean?,
	isSheltering: boolean?,
}

export type MemoryMetaPayload = {
	tier: string?,
	affinity: number?,
	favoriteGiftId: string?,
	isBirthdayToday: boolean?,
	lastTopicSummary: string?,
}

export type DialogUIOpts = {
	onUiHint: ((uiHint: string, arg: string?) -> ())?,
	onSfx: ((sfxId: string) -> ())?,
}

local GUI_NAME = "DialogGui"
local WHITE = Color3.fromRGB(255, 255, 255)
local SOFT_TEAL = Color3.fromRGB(204, 251, 241)
local SOFT_GOLD = Color3.fromRGB(254, 243, 199)
local GOLD_TEXT = Color3.fromRGB(146, 64, 14)
local SOFT_BLUE = Color3.fromRGB(219, 234, 254)
local BLUE_TEXT = Color3.fromRGB(30, 64, 175)
local SOFT_SLATE = Color3.fromRGB(226, 232, 240)
local CHOICE_BG = Color3.fromRGB(238, 242, 255)
local CHOICE_BORDER = Color3.fromRGB(165, 180, 252)

local VALID_UI_HINTS: { [string]: boolean } = {
	canteen = true,
	library = true,
	wardrobe = true,
	duel = true,
	tournament = true,
	club = true,
	npc_memory = true,
	village_mail = true,
	village_drama = true,
}

local function v4Color(key: string, fallback: Color3): Color3
	local palette: any = SchoolPalette
	if type(palette) == "table" and type(palette.UIv4) == "table" then
		local value = palette.UIv4[key]
		if typeof(value) == "Color3" then
			return value
		end
	end
	return fallback
end

local function v5Color(key: string, fallback: Color3): Color3
	local palette: any = SchoolPalette
	if type(palette) == "table" and type(palette.UIv5) == "table" then
		local value = palette.UIv5[key]
		if typeof(value) == "Color3" then
			return value
		end
	end
	return fallback
end

local function v7Color(key: string, fallback: Color3): Color3
	local palette: any = SchoolPalette
	if type(palette) == "table" and type(palette.UIv7) == "table" then
		local value = palette.UIv7[key]
		if typeof(value) == "Color3" then
			return value
		end
	end
	return fallback
end

local TIER_DISPLAY: { [string]: { label: string, color: Color3 } } = table.freeze({
	kenal = table.freeze({
		label = "Kenal",
		color = v7Color("TierKenal", Color3.fromRGB(148, 163, 184)),
	}),
	akrab = table.freeze({
		label = "Akrab",
		color = v7Color("TierAkrab", Color3.fromRGB(56, 189, 248)),
	}),
	sahabat = table.freeze({
		label = "Sahabat",
		color = v7Color("TierSahabat", Color3.fromRGB(34, 197, 94)),
	}),
	keluarga = table.freeze({
		label = "Keluarga",
		color = v7Color("TierKeluarga", Color3.fromRGB(245, 158, 11)),
	}),
})
local BIRTHDAY_PINK = v7Color("BirthdayPink", Color3.fromRGB(236, 72, 153))

local GIFT_NAME_BY_ID: { [string]: string } = {}

local function registerGiftNames(source: { any }): ()
	for _, item in ipairs(source) do
		if type(item) == "table" and type(item.id) == "string" and type(item.name) == "string" then
			GIFT_NAME_BY_ID[item.id] = item.name
		end
	end
end

registerGiftNames(Config.FARM_CONFIG.crops)
registerGiftNames(Config.KITCHEN_CONFIG.recipes)
registerGiftNames(Config.FISHING_CONFIG.species)

local function formatGiftName(giftId: string): string
	local mapped = GIFT_NAME_BY_ID[giftId]
	if mapped ~= nil then
		return mapped
	end
	local words: { string } = {}
	for part in string.gmatch(giftId, "[^_]+") do
		local first = string.upper(string.sub(part, 1, 1))
		local rest = string.sub(part, 2)
		table.insert(words, first .. rest)
	end
	if #words == 0 then
		return giftId
	end
	return table.concat(words, " ")
end

local SecretColors = table.freeze({
	Gold = v5Color("SecretGold", Color3.fromRGB(250, 204, 21)),
	Bg = v5Color("SecretBg", Color3.fromRGB(28, 22, 42)),
	Border = v5Color("SecretBorder", Color3.fromRGB(161, 98, 7)),
	Text = v5Color("SecretText", Color3.fromRGB(254, 243, 199)),
})

local Colors = table.freeze({
	Indigo = v4Color("PrimaryIndigo", Color3.fromRGB(67, 56, 202)),
	IndigoDark = v4Color("PrimaryIndigoDark", Color3.fromRGB(49, 46, 129)),
	Teal = v4Color("PrimaryTeal", Color3.fromRGB(13, 148, 136)),
	Gold = v4Color("GoldTrophy", Color3.fromRGB(234, 179, 8)),
	Emerald = v4Color("EmeraldSuccess", Color3.fromRGB(16, 185, 129)),
	EmeraldDark = v4Color("EmeraldSuccessDark", Color3.fromRGB(5, 150, 105)),
	Crimson = v4Color("CrimsonDanger", Color3.fromRGB(220, 38, 38)),
	Cream = v4Color("CreamCard", Color3.fromRGB(252, 249, 242)),
	CreamBorder = v4Color("CreamCardBorder", Color3.fromRGB(226, 218, 202)),
	SlateMuted = v4Color("SlateMuted", Color3.fromRGB(100, 116, 139)),
	SlateText = v4Color("SlateText", Color3.fromRGB(30, 41, 59)),
	DarkBackdrop = v4Color("DarkBackdrop", Color3.fromRGB(15, 23, 42)),
})

local DialogUI = {}

local initialized = false
local isOpen = false
local isBusy = false
local remotesRef: any = nil
local onUiHintRef: ((uiHint: string, arg: string?) -> ())? = nil
local onSfxRef: ((sfxId: string) -> ())? = nil
local currentNpcId: string? = nil
local currentNpcMeta: NpcMetaPayload? = nil
local currentMemoryMeta: MemoryMetaPayload? = nil
local currentSecretBanner: string? = nil
local toastToken = 0

local screenGui: ScreenGui? = nil
local dialogBox: Frame? = nil
local speakerLabel: TextLabel? = nil
local greetingBadge: Frame? = nil
local greetingLabel: TextLabel? = nil
local memoryRowFrame: Frame? = nil
local metaRowFrame: Frame? = nil
local secretBannerFrame: Frame? = nil
local secretBannerLabel: TextLabel? = nil
local bodyTextLabel: TextLabel? = nil
local choicesContainer: Frame? = nil
local dialogContentScroll: ScrollingFrame? = nil
local rewardToast: Frame? = nil
local rewardToastLabel: TextLabel? = nil

local connections: { RBXScriptConnection } = {}
local choiceConnections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function trackChoiceConn(conn: RBXScriptConnection): ()
	table.insert(choiceConnections, conn)
end

local function clearChoiceConnections(): ()
	for _, conn in ipairs(choiceConnections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(choiceConnections)
end

local function clearAllConnections(): ()
	clearChoiceConnections()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: Instance,
	top: number,
	bottom: number,
	left: number,
	right: number
): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingRight = UDim.new(0, right)
	padding.Parent = parent
	return padding
end

local function fireSfx(sfxId: string): ()
	if onSfxRef ~= nil then
		pcall(onSfxRef, sfxId)
	end
end

local function showRewardToast(message: string): ()
	local toast = rewardToast
	local label = rewardToastLabel
	if toast == nil or label == nil then
		return
	end
	toastToken += 1
	local myToken = toastToken
	label.Text = message
	toast.Visible = true

	task.delay(3.2, function()
		if toastToken == myToken and toast.Parent ~= nil then
			toast.Visible = false
		end
	end)
end

local function clearChoices(): ()
	clearChoiceConnections()
	local container = choicesContainer
	if container == nil then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function makeMetaChip(
	parent: Instance,
	name: string,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	strokeColor: Color3,
	order: number
): ()
	local chip = Instance.new("Frame")
	chip.Name = name
	chip.LayoutOrder = order
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, 22)
	chip.BackgroundColor3 = bgColor
	chip.BorderSizePixel = 0
	chip.Parent = parent
	addCorner(chip, 8)
	addStroke(chip, strokeColor, 1, 0.35)
	addPadding(chip, 0, 0, 8, 8)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Text"
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.fromOffset(0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = chip
end

local function shortenText(text: string, maxLen: number): string
	if #text <= maxLen then
		return text
	end
	return string.sub(text, 1, maxLen - 3) .. "..."
end

local function renderMemoryMeta(meta: MemoryMetaPayload?): ()
	local row = memoryRowFrame
	if row == nil then
		return
	end
	for _, child in ipairs(row:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if type(meta) ~= "table" then
		row.Visible = false
		return
	end

	local count = 0
	local tierInfo = if type(meta.tier) == "string" then TIER_DISPLAY[meta.tier] else nil
	if tierInfo ~= nil then
		count += 1
		makeMetaChip(
			row,
			"TierChip",
			tierInfo.label,
			tierInfo.color,
			Colors.SlateText,
			tierInfo.color,
			count
		)
	end
	if meta.isBirthdayToday == true then
		count += 1
		makeMetaChip(
			row,
			"BirthdayChip",
			"Ulang Tahun!",
			BIRTHDAY_PINK,
			Colors.SlateText,
			BIRTHDAY_PINK,
			count
		)
	end
	if type(meta.favoriteGiftId) == "string" and meta.favoriteGiftId ~= "" then
		count += 1
		local giftLabel = formatGiftName(meta.favoriteGiftId)
		makeMetaChip(
			row,
			"FavoriteGiftChip",
			"Suka: " .. shortenText(giftLabel, 16),
			SOFT_SLATE,
			Colors.SlateText,
			Colors.CreamBorder,
			count
		)
	elseif type(meta.lastTopicSummary) == "string" and meta.lastTopicSummary ~= "" then
		count += 1
		makeMetaChip(
			row,
			"LastTopicChip",
			"Topik: " .. shortenText(meta.lastTopicSummary, 18),
			SOFT_SLATE,
			Colors.SlateText,
			Colors.CreamBorder,
			count
		)
	end

	row.Visible = count > 0
end

local function renderMetaChips(meta: NpcMetaPayload?): ()
	local row = metaRowFrame
	if row == nil then
		return
	end
	for _, child in ipairs(row:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if type(meta) ~= "table" then
		row.Visible = false
		return
	end

	local count = 0
	if type(meta.surname) == "string" and meta.surname ~= "" then
		count += 1
		makeMetaChip(
			row,
			"FamilyChip",
			"Keluarga " .. meta.surname,
			SOFT_SLATE,
			Colors.SlateText,
			Colors.CreamBorder,
			count
		)
	end
	if type(meta.activity) == "string" and meta.activity ~= "" then
		count += 1
		makeMetaChip(
			row,
			"ActivityChip",
			meta.activity,
			CHOICE_BG,
			Colors.IndigoDark,
			CHOICE_BORDER,
			count
		)
	end
	if meta.isSheltering == true then
		count += 1
		makeMetaChip(
			row,
			"ShelterChip",
			"Berteduh",
			SOFT_GOLD,
			GOLD_TEXT,
			Colors.Gold,
			count
		)
	elseif meta.isRaining == true then
		count += 1
		makeMetaChip(
			row,
			"RainChip",
			"Hujan",
			SOFT_BLUE,
			BLUE_TEXT,
			v5Color("WeatherHujan", Color3.fromRGB(37, 99, 235)),
			count
		)
	end

	row.Visible = count > 0
end

local function renderSecretBanner(message: string?): ()
	local banner = secretBannerFrame
	local lbl = secretBannerLabel
	if banner == nil or lbl == nil then
		return
	end
	if type(message) == "string" and message ~= "" then
		lbl.Text = message
		banner.Visible = true
	else
		lbl.Text = ""
		banner.Visible = false
	end
end

local renderNode: (node: Types.DialogNode) -> ()

local function handleChoice(nodeId: string, choiceId: string): ()
	if isBusy then
		return
	end
	if remotesRef == nil or remotesRef.DialogChoose == nil then
		DialogUI.close()
		return
	end

	isBusy = true
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.DialogChoose,
		nil,
		nodeId,
		choiceId
	)
	isBusy = false

	if screenGui == nil or screenGui.Parent == nil then
		return
	end

	if not ok or type(res) ~= "table" then
		showRewardToast("Gagal memproses dialog. Coba lagi.")
		return
	end

	if type(res.npcMeta) == "table" then
		currentNpcMeta = res.npcMeta :: NpcMetaPayload
	end
	if type(res.memoryMeta) == "table" then
		currentMemoryMeta = res.memoryMeta :: MemoryMetaPayload
	end

	local secretMsg = if type(res.secretTriggered) == "string" and res.secretTriggered ~= ""
		then res.secretTriggered
		else nil
	if secretMsg ~= nil then
		currentSecretBanner = secretMsg
		fireSfx("secret_found")
	end

	if res.rewardGranted == true then
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Selamat! Hadiah kuis berhasil diterima."
		showRewardToast(msg)
	end

	local uiHint = res.uiHint
	local hasHint = type(uiHint) == "string" and VALID_UI_HINTS[uiHint] == true
	local clubHint = if type(res.clubHintId) == "string" and res.clubHintId ~= ""
		then res.clubHintId
		else nil
	local giftNpcId = if type(res.giftNpcId) == "string" and res.giftNpcId ~= ""
		then res.giftNpcId
		else currentNpcId
	local activeNpcId = currentNpcId

	if hasHint and onUiHintRef ~= nil then
		local hintStr = uiHint :: string
		if secretMsg ~= nil then
			showRewardToast(secretMsg)
		end
		DialogUI.close()
		if hintStr == "club" and clubHint ~= nil then
			pcall(onUiHintRef :: any, hintStr, clubHint)
		elseif hintStr == "npc_memory" and giftNpcId ~= nil then
			pcall(onUiHintRef :: any, hintStr, giftNpcId)
		elseif hintStr == "village_mail" and activeNpcId ~= nil then
			pcall(onUiHintRef :: any, hintStr, activeNpcId)
		else
			pcall(onUiHintRef :: any, hintStr)
		end
	elseif type(res.node) == "table" and type(res.node.id) == "string" then
		fireSfx("dialog_blip")
		renderNode(res.node :: Types.DialogNode)
	else
		if secretMsg ~= nil then
			showRewardToast(secretMsg)
		end
		DialogUI.close()
	end
end

renderNode = function(node: Types.DialogNode)
	isOpen = true

	if dialogBox ~= nil then
		dialogBox.Visible = true
	end

	if speakerLabel ~= nil then
		speakerLabel.Text = if type(node.speaker) == "string" and node.speaker ~= ""
			then node.speaker
			else "Warga Sekolah"
	end

	local hasGreeting = type(node.javaGreeting) == "string" and node.javaGreeting ~= ""
	if greetingBadge ~= nil then
		greetingBadge.Visible = hasGreeting
	end
	if greetingLabel ~= nil and hasGreeting then
		greetingLabel.Text = node.javaGreeting :: string
	end

	renderMemoryMeta(currentMemoryMeta)
	renderMetaChips(currentNpcMeta)
	renderSecretBanner(currentSecretBanner)

	if bodyTextLabel ~= nil then
		bodyTextLabel.Text = if type(node.text) == "string" then node.text else ""
	end

	if dialogContentScroll ~= nil then
		dialogContentScroll.CanvasPosition = Vector2.zero
	end

	clearChoices()
	local container = choicesContainer
	if container == nil then
		return
	end

	local choices = if type(node.choices) == "table" then node.choices else {}
	if #choices == 0 then
		local closeChoice = Instance.new("TextButton")
		closeChoice.Name = "Choice_Close"
		closeChoice.LayoutOrder = 1
		closeChoice.Size = UDim2.new(1, 0, 0, 44)
		closeChoice.BackgroundColor3 = Colors.Indigo
		closeChoice.Font = Enum.Font.GothamBold
		closeChoice.TextSize = 13
		closeChoice.TextColor3 = WHITE
		closeChoice.Text = "Tutup"
		closeChoice.AutoButtonColor = true
		closeChoice.Parent = container
		addCorner(closeChoice, 9)
		trackChoiceConn(closeChoice.Activated:Connect(function()
			DialogUI.close()
		end))
		return
	end

	for idx, choice in ipairs(choices) do
		if type(choice) == "table" and type(choice.id) == "string" then
			local btn = Instance.new("TextButton")
			btn.Name = "Choice_" .. choice.id
			btn.LayoutOrder = idx
			btn.Size = UDim2.new(1, 0, 0, 44)
			btn.BackgroundColor3 = CHOICE_BG
			btn.Font = Enum.Font.GothamMedium
			btn.TextSize = 13
			btn.TextColor3 = Colors.IndigoDark
			btn.TextWrapped = true
			btn.TextXAlignment = Enum.TextXAlignment.Left
			btn.Text = if type(choice.text) == "string" then choice.text else "Lanjutkan"
			btn.AutoButtonColor = true
			btn.Parent = container
			addCorner(btn, 9)
			addStroke(btn, CHOICE_BORDER, 1, 0.2)
			addPadding(btn, 4, 4, 12, 12)

			local capturedNodeId = node.id
			local capturedChoiceId = choice.id
			trackChoiceConn(btn.Activated:Connect(function()
				handleChoice(capturedNodeId, capturedChoiceId)
			end))
		end
	end
end

local function buildGui(): ScreenGui
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 22
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Reward toast floating above dialog box (remains visible briefly even after dialog closes)
	local toast = Instance.new("Frame")
	toast.Name = "RewardToast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 72)
	toast.Size = UDim2.fromScale(0.46, 0.065)
	toast.BackgroundColor3 = SOFT_GOLD
	toast.BorderSizePixel = 0
	toast.Visible = false
	toast.Parent = gui
	addCorner(toast, 10)
	addStroke(toast, Colors.Gold, 1.5, 0.1)
	addPadding(toast, 4, 4, 12, 12)
	rewardToast = toast

	local toastConstraint = Instance.new("UISizeConstraint")
	toastConstraint.MinSize = Vector2.new(240, 38)
	toastConstraint.MaxSize = Vector2.new(440, 56)
	toastConstraint.Parent = toast

	local toastLabel = Instance.new("TextLabel")
	toastLabel.Name = "Text"
	toastLabel.Size = UDim2.fromScale(1, 1)
	toastLabel.BackgroundTransparency = 1
	toastLabel.Font = Enum.Font.GothamBold
	toastLabel.TextSize = 13
	toastLabel.TextColor3 = GOLD_TEXT
	toastLabel.TextWrapped = true
	toastLabel.Text = ""
	toastLabel.Parent = toast
	rewardToastLabel = toastLabel

	-- Main bottom-center RPG dialog box
	local box = Instance.new("Frame")
	box.Name = "DialogBox"
	box.AnchorPoint = Vector2.new(0.5, 1)
	box.Position = UDim2.fromScale(0.5, 0.96)
	box.Size = UDim2.fromScale(0.72, 0.38)
	box.BackgroundColor3 = Colors.Cream
	box.BorderSizePixel = 0
	box.Visible = false
	box.ClipsDescendants = true
	box.Active = true
	box.Parent = gui
	addCorner(box, 16)
	addStroke(box, Colors.Indigo, 2, 0.1)
	addPadding(box, 12, 12, 16, 16)
	dialogBox = box

	local boxConstraint = Instance.new("UISizeConstraint")
	boxConstraint.MinSize = Vector2.new(300, 190)
	boxConstraint.MaxSize = Vector2.new(720, 340)
	boxConstraint.Parent = box

	local boxLayout = Instance.new("UIListLayout")
	boxLayout.FillDirection = Enum.FillDirection.Vertical
	boxLayout.SortOrder = Enum.SortOrder.LayoutOrder
	boxLayout.Padding = UDim.new(0, 8)
	boxLayout.Parent = box

	-- Top header row: Speaker chip + greeting + v7 memory pills + Close button
	local headerRow = Instance.new("Frame")
	headerRow.Name = "HeaderRow"
	headerRow.LayoutOrder = 1
	headerRow.Size = UDim2.new(1, 0, 0, 0)
	headerRow.AutomaticSize = Enum.AutomaticSize.Y
	headerRow.BackgroundTransparency = 1
	headerRow.Parent = box

	local headerConstraint = Instance.new("UISizeConstraint")
	headerConstraint.MinSize = Vector2.new(0, 44)
	headerConstraint.Parent = headerRow

	local chipsWrap = Instance.new("Frame")
	chipsWrap.Name = "Chips"
	chipsWrap.Size = UDim2.new(1, -52, 0, 0)
	chipsWrap.AutomaticSize = Enum.AutomaticSize.Y
	chipsWrap.BackgroundTransparency = 1
	chipsWrap.Parent = headerRow

	local chipsMinConstraint = Instance.new("UISizeConstraint")
	chipsMinConstraint.MinSize = Vector2.new(0, 44)
	chipsMinConstraint.Parent = chipsWrap

	local chipsLayout = Instance.new("UIListLayout")
	chipsLayout.FillDirection = Enum.FillDirection.Horizontal
	chipsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	chipsLayout.Wraps = true
	chipsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipsLayout.Padding = UDim.new(0, 6)
	chipsLayout.Parent = chipsWrap

	local speakerChip = Instance.new("Frame")
	speakerChip.Name = "SpeakerChip"
	speakerChip.LayoutOrder = 1
	speakerChip.AutomaticSize = Enum.AutomaticSize.X
	speakerChip.Size = UDim2.fromOffset(0, 30)
	speakerChip.BackgroundColor3 = Colors.Indigo
	speakerChip.BorderSizePixel = 0
	speakerChip.Parent = chipsWrap
	addCorner(speakerChip, 10)
	addPadding(speakerChip, 0, 0, 12, 12)

	local spLabel = Instance.new("TextLabel")
	spLabel.Name = "SpeakerName"
	spLabel.AutomaticSize = Enum.AutomaticSize.X
	spLabel.Size = UDim2.fromOffset(0, 30)
	spLabel.BackgroundTransparency = 1
	spLabel.Font = Enum.Font.GothamBold
	spLabel.TextSize = 13
	spLabel.TextColor3 = WHITE
	spLabel.Text = "Warga Sekolah"
	spLabel.Parent = speakerChip
	speakerLabel = spLabel

	local javaBadge = Instance.new("Frame")
	javaBadge.Name = "JavaGreetingBadge"
	javaBadge.LayoutOrder = 2
	javaBadge.AutomaticSize = Enum.AutomaticSize.X
	javaBadge.Size = UDim2.fromOffset(0, 26)
	javaBadge.BackgroundColor3 = SOFT_TEAL
	javaBadge.BorderSizePixel = 0
	javaBadge.Visible = false
	javaBadge.Parent = chipsWrap
	addCorner(javaBadge, 10)
	addStroke(javaBadge, Colors.Teal, 1, 0.3)
	addPadding(javaBadge, 0, 0, 10, 10)
	greetingBadge = javaBadge

	local jLabel = Instance.new("TextLabel")
	jLabel.Name = "GreetingText"
	jLabel.AutomaticSize = Enum.AutomaticSize.X
	jLabel.Size = UDim2.fromOffset(0, 26)
	jLabel.BackgroundTransparency = 1
	jLabel.Font = Enum.Font.GothamMedium
	jLabel.TextSize = 11
	jLabel.TextColor3 = Colors.Teal
	jLabel.Text = ""
	jLabel.Parent = javaBadge
	greetingLabel = jLabel

	local memoryRow = Instance.new("Frame")
	memoryRow.Name = "MemoryMetaRow"
	memoryRow.LayoutOrder = 3
	memoryRow.Size = UDim2.new(1, 0, 0, 0)
	memoryRow.AutomaticSize = Enum.AutomaticSize.Y
	memoryRow.BackgroundTransparency = 1
	memoryRow.Visible = false
	memoryRow.Parent = chipsWrap
	memoryRowFrame = memoryRow

	local memoryLayout = Instance.new("UIListLayout")
	memoryLayout.FillDirection = Enum.FillDirection.Horizontal
	memoryLayout.Wraps = true
	memoryLayout.SortOrder = Enum.SortOrder.LayoutOrder
	memoryLayout.Padding = UDim.new(0, 4)
	memoryLayout.Parent = memoryRow

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.Size = UDim2.fromOffset(44, 44)
	closeBtn.BackgroundColor3 = Colors.CreamBorder
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 15
	closeBtn.TextColor3 = Colors.Crimson
	closeBtn.Text = "X"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = headerRow
	addCorner(closeBtn, 9)

	trackConn(closeBtn.Activated:Connect(function()
		DialogUI.close()
	end))

	-- Scrollable content area (guarantees reachability on small mobile screens)
	local contentScroll = Instance.new("ScrollingFrame")
	contentScroll.Name = "ContentScroll"
	contentScroll.LayoutOrder = 2
	contentScroll.Size = UDim2.new(1, 0, 0, 0)
	contentScroll.BackgroundTransparency = 1
	contentScroll.BorderSizePixel = 0
	contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	contentScroll.ScrollBarThickness = 5
	contentScroll.ScrollBarImageColor3 = Colors.CreamBorder
	contentScroll.Parent = box
	dialogContentScroll = contentScroll

	local contentFlex = Instance.new("UIFlexItem")
	contentFlex.FlexMode = Enum.UIFlexMode.Fill
	contentFlex.Parent = contentScroll

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Vertical
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 8)
	contentLayout.Parent = contentScroll

	-- Optional NPC live metadata chips (family, activity, rain/shelter)
	local metaRow = Instance.new("Frame")
	metaRow.Name = "MetaChipsRow"
	metaRow.LayoutOrder = 0
	metaRow.Size = UDim2.new(1, 0, 0, 0)
	metaRow.AutomaticSize = Enum.AutomaticSize.Y
	metaRow.BackgroundTransparency = 1
	metaRow.Visible = false
	metaRow.Parent = contentScroll
	metaRowFrame = metaRow

	local metaLayout = Instance.new("UIListLayout")
	metaLayout.FillDirection = Enum.FillDirection.Horizontal
	metaLayout.Wraps = true
	metaLayout.SortOrder = Enum.SortOrder.LayoutOrder
	metaLayout.Padding = UDim.new(0, 6)
	metaLayout.Parent = metaRow

	-- Optional golden banner when a secret mission is triggered
	local sBanner = Instance.new("Frame")
	sBanner.Name = "SecretBanner"
	sBanner.LayoutOrder = 1
	sBanner.Size = UDim2.new(1, 0, 0, 0)
	sBanner.AutomaticSize = Enum.AutomaticSize.Y
	sBanner.BackgroundColor3 = SecretColors.Bg
	sBanner.BorderSizePixel = 0
	sBanner.Visible = false
	sBanner.Parent = contentScroll
	addCorner(sBanner, 9)
	addStroke(sBanner, SecretColors.Gold, 1.5, 0)
	addPadding(sBanner, 6, 6, 10, 10)
	secretBannerFrame = sBanner

	local sBannerLabel = Instance.new("TextLabel")
	sBannerLabel.Name = "Text"
	sBannerLabel.Size = UDim2.new(1, 0, 0, 0)
	sBannerLabel.AutomaticSize = Enum.AutomaticSize.Y
	sBannerLabel.BackgroundTransparency = 1
	sBannerLabel.Font = Enum.Font.GothamBold
	sBannerLabel.TextSize = 12
	sBannerLabel.TextColor3 = SecretColors.Gold
	sBannerLabel.TextWrapped = true
	sBannerLabel.TextXAlignment = Enum.TextXAlignment.Left
	sBannerLabel.Text = ""
	sBannerLabel.Parent = sBanner
	secretBannerLabel = sBannerLabel

	-- Wrapped Indonesian dialog text
	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "DialogText"
	textLabel.LayoutOrder = 2
	textLabel.Size = UDim2.new(1, 0, 0, 0)
	textLabel.AutomaticSize = Enum.AutomaticSize.Y
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.Gotham
	textLabel.TextSize = 14
	textLabel.LineHeight = 1.2
	textLabel.TextColor3 = Colors.SlateText
	textLabel.TextWrapped = true
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextYAlignment = Enum.TextYAlignment.Top
	textLabel.Text = ""
	textLabel.Parent = contentScroll
	bodyTextLabel = textLabel

	-- Dynamic choice buttons container
	local choices = Instance.new("Frame")
	choices.Name = "ChoicesContainer"
	choices.LayoutOrder = 3
	choices.Size = UDim2.new(1, 0, 0, 0)
	choices.AutomaticSize = Enum.AutomaticSize.Y
	choices.BackgroundTransparency = 1
	choices.Parent = contentScroll
	choicesContainer = choices

	local choicesLayout = Instance.new("UIListLayout")
	choicesLayout.FillDirection = Enum.FillDirection.Vertical
	choicesLayout.SortOrder = Enum.SortOrder.LayoutOrder
	choicesLayout.Padding = UDim.new(0, 6)
	choicesLayout.Parent = choices

	trackConn(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and isOpen and input.KeyCode == Enum.KeyCode.Escape then
			DialogUI.close()
		end
	end))

	gui.Destroying:Connect(function()
		clearAllConnections()
		screenGui = nil
		dialogBox = nil
		speakerLabel = nil
		greetingBadge = nil
		greetingLabel = nil
		memoryRowFrame = nil
		metaRowFrame = nil
		secretBannerFrame = nil
		secretBannerLabel = nil
		bodyTextLabel = nil
		choicesContainer = nil
		dialogContentScroll = nil
		rewardToast = nil
		rewardToastLabel = nil
		currentNpcId = nil
		currentNpcMeta = nil
		currentMemoryMeta = nil
		currentSecretBanner = nil
		initialized = false
		isOpen = false
		isBusy = false
	end)

	return gui
end

function DialogUI.open(npcId: string): ()
	if type(npcId) ~= "string" or npcId == "" then
		return
	end
	if screenGui == nil or screenGui.Parent == nil then
		return
	end
	if remotesRef == nil or remotesRef.DialogStart == nil then
		showRewardToast("Layanan dialog belum tersedia.")
		return
	end
	if isBusy then
		return
	end

	isBusy = true
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.DialogStart,
		nil,
		npcId
	)
	isBusy = false

	if screenGui == nil or screenGui.Parent == nil then
		return
	end

	if not ok or type(res) ~= "table" or res.ok ~= true or type(res.node) ~= "table" then
		local msg = if type(res) == "table" and type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Dialog NPC tidak tersedia saat ini."
		showRewardToast(msg)
		return
	end

	currentNpcId = npcId
	currentNpcMeta = if type(res.npcMeta) == "table"
		then res.npcMeta :: NpcMetaPayload
		else nil
	currentMemoryMeta = if type(res.memoryMeta) == "table"
		then res.memoryMeta :: MemoryMetaPayload
		else nil
	currentSecretBanner = nil
	fireSfx("dialog_blip")
	renderNode(res.node :: Types.DialogNode)
end

function DialogUI.close(): ()
	isOpen = false
	currentNpcId = nil
	currentNpcMeta = nil
	currentMemoryMeta = nil
	currentSecretBanner = nil
	renderMemoryMeta(nil)
	renderMetaChips(nil)
	renderSecretBanner(nil)
	if dialogContentScroll ~= nil then
		dialogContentScroll.CanvasPosition = Vector2.zero
	end

	clearChoices()
	if dialogBox ~= nil then
		dialogBox.Visible = false
	end
end

function DialogUI.init(remotes: any, opts: any?): ()
	if initialized and screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end
	remotesRef = remotes
	if type(opts) == "table" then
		onUiHintRef = if type(opts.onUiHint) == "function" then opts.onUiHint else nil
		onSfxRef = if type(opts.onSfx) == "function" then opts.onSfx else nil
	else
		onUiHintRef = nil
		onSfxRef = nil
	end

	initialized = true
	screenGui = buildGui()
end

return DialogUI
