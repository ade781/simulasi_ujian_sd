--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type RoutineTab = "warga" | "rahasia"

export type NpcRoutineUIOpts = {
	playSfx: ((sfxId: string) -> ())?,
	onSfx: ((sfxId: string) -> ())?,
	onOpenMemory: ((npcId: string) -> ())?,
}

type SnapshotPayload = {
	npcs: { Types.NpcRuntimeSnapshot },
	families: { Types.NpcFamilyDef },
	activeRigs: number,
	totalNpcs: number,
}

type SecretEntry = {
	id: string,
	status: Types.SecretMissionStatus,
	progress: number,
	target: number,
	title: string?,
	description: string?,
	hint: string?,
}

type SecretPayload = {
	missions: { SecretEntry },
	undiscoveredCount: number?,
	totalCount: number?,
}

local GUI_NAME = "NpcRoutineGui"
local MAX_ACTIVE_RIGS = 18
local configData: any = Config
local NPC_TOTAL_TARGET = if type(configData.NPC_TOTAL_TARGET) == "number"
	then configData.NPC_TOTAL_TARGET
	else 54
local NPC_FAMILY_TARGET = if type(configData.NPC_FAMILY_TARGET) == "number"
	then configData.NPC_FAMILY_TARGET
	else 15
local SECRET_TOTAL_FALLBACK = if type(configData.SECRET_V7_CONFIG) == "table"
		and type(configData.SECRET_V7_CONFIG.totalMissions) == "number"
	then configData.SECRET_V7_CONFIG.totalMissions
	else 26
local TOAST_DURATION_SEC = 4.2
local FETCH_TIMEOUT_SEC = 8
local NPC_LIFE_REFRESH_INTERVAL_SEC = 2.0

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

local HColors = CompetitionUIHelpers.Colors
local SecretColors = table.freeze({
	Gold = v5Color("SecretGold", Color3.fromRGB(250, 204, 21)),
	Bg = v5Color("SecretBg", Color3.fromRGB(28, 22, 42)),
	Border = v5Color("SecretBorder", Color3.fromRGB(161, 98, 7)),
	Text = v5Color("SecretText", Color3.fromRGB(254, 243, 199)),
	Surface = Color3.fromRGB(40, 32, 58),
})

local SOFT_TEAL = Color3.fromRGB(204, 251, 241)
local SOFT_BLUE = Color3.fromRGB(219, 234, 254)
local BLUE_TEXT = Color3.fromRGB(30, 64, 175)
local SOFT_AMBER = Color3.fromRGB(254, 243, 199)
local AMBER_TEXT = Color3.fromRGB(146, 64, 14)
local SOFT_GREEN = Color3.fromRGB(209, 250, 229)
local SOFT_SLATE = Color3.fromRGB(226, 232, 240)
local RIG_ON = Color3.fromRGB(16, 185, 129)
local RIG_OFF = Color3.fromRGB(148, 163, 184)

local NpcRoutineUI = {}

local initialized = false
local panelOpen = false
local activeTab: RoutineTab = "warga"
local isFetchingWarga = false
local isFetchingSecret = false
local lastNpcLifeRefreshAt = 0
local remotesRef: any = nil
local playSfxRef: ((sfxId: string) -> ())? = nil
local onOpenMemoryRef: ((npcId: string) -> ())? = nil
local toastToken = 0
local activeFadeTween: Tween? = nil

local screenGui: ScreenGui? = nil
local backdropFrame: Frame? = nil
local tabWargaBtn: TextButton? = nil
local tabSecretBtn: TextButton? = nil
local summaryChip: Frame? = nil
local summaryLabel: TextLabel? = nil
local scrollFrame: ScrollingFrame? = nil
local toastFrame: Frame? = nil
local toastTitleLabel: TextLabel? = nil
local toastBodyLabel: TextLabel? = nil

local connections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function clearConnections(): ()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function fireSecretSfx(): ()
	if playSfxRef ~= nil then
		pcall(playSfxRef, "secret_found")
	end
end

local function normalizeTab(tab: string?): RoutineTab
	if tab == "rahasia" or tab == "secret" or tab == "secrets" then
		return "rahasia"
	end
	return "warga"
end

local function formatNodeLabel(nodeId: string): string
	if nodeId == "" then
		return "Dusun"
	end
	local spaced = string.gsub(nodeId, "_", " ")
	local titled = string.gsub(spaced, "(%a)([%w']*)", function(a: string, b: string)
		return string.upper(a) .. b
	end)
	return titled
end

local function showDiscoveryToast(title: string, subtitle: string): ()
	local frame = toastFrame
	local tLabel = toastTitleLabel
	local bLabel = toastBodyLabel
	if frame == nil or tLabel == nil or bLabel == nil then
		return
	end

	toastToken += 1
	local myToken = toastToken

	if activeFadeTween ~= nil then
		activeFadeTween:Cancel()
		activeFadeTween = nil
	end

	tLabel.Text = title
	bLabel.Text = subtitle
	frame.BackgroundTransparency = 0.05
	tLabel.TextTransparency = 0
	bLabel.TextTransparency = 0
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	if stroke ~= nil then
		stroke.Transparency = 0
	end
	frame.Visible = true

	task.delay(TOAST_DURATION_SEC, function()
		if toastToken ~= myToken or frame.Parent == nil then
			return
		end
		local fadeInfo = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local fade = TweenService:Create(frame, fadeInfo, {
			BackgroundTransparency = 1,
		})
		activeFadeTween = fade
		TweenService:Create(tLabel, fadeInfo, { TextTransparency = 1 }):Play()
		TweenService:Create(bLabel, fadeInfo, { TextTransparency = 1 }):Play()
		if stroke ~= nil then
			TweenService:Create(stroke, fadeInfo, { Transparency = 1 }):Play()
		end
		fade.Completed:Connect(function()
			if toastToken == myToken and frame.Parent ~= nil then
				frame.Visible = false
			end
		end)
		fade:Play()
	end)
end

local function makeBadge(
	parent: Instance,
	name: string,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	layoutOrder: number,
	strokeColor: Color3?
): Frame
	local chip = Instance.new("Frame")
	chip.Name = name
	chip.LayoutOrder = layoutOrder
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Size = UDim2.fromOffset(0, 22)
	chip.BackgroundColor3 = bgColor
	chip.BorderSizePixel = 0
	chip.Parent = parent
	CompetitionUIHelpers.addCorner(chip, 8)
	CompetitionUIHelpers.addPadding(chip, 0, 8, 0, 8)
	if strokeColor ~= nil then
		CompetitionUIHelpers.addStroke(chip, strokeColor, 1)
	end

	local lbl = CompetitionUIHelpers.createLabel(
		chip,
		text,
		10,
		textColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.fromOffset(0, 22)
	return chip
end

local function updateTabStyles(): ()
	local wBtn = tabWargaBtn
	local sBtn = tabSecretBtn
	if wBtn ~= nil then
		local active = activeTab == "warga"
		wBtn.BackgroundColor3 = if active then HColors.PrimaryTeal else SOFT_SLATE
		wBtn.TextColor3 = if active then HColors.White else HColors.SlateText
	end
	if sBtn ~= nil then
		local active = activeTab == "rahasia"
		sBtn.BackgroundColor3 = if active then SecretColors.Bg else SOFT_SLATE
		sBtn.TextColor3 = if active then SecretColors.Gold else HColors.SlateText
		local stroke = sBtn:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = if active then SecretColors.Gold else HColors.SoftBorder
			stroke.Thickness = if active then 1.5 else 1
		end
	end
end

local function defaultWargaSummary(): string
	return string.format(
		"0/%d Warga • Rig 0/%d • 0/%d Kel",
		NPC_TOTAL_TARGET,
		MAX_ACTIVE_RIGS,
		NPC_FAMILY_TARGET
	)
end

local function setSummary(text: string, isSecretStyle: boolean): ()
	local chip = summaryChip
	local lbl = summaryLabel
	if chip == nil or lbl == nil then
		return
	end
	lbl.Text = text
	if isSecretStyle then
		chip.BackgroundColor3 = SecretColors.Bg
		lbl.TextColor3 = SecretColors.Gold
		local stroke = chip:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = SecretColors.Border
		end
	else
		chip.BackgroundColor3 = SOFT_TEAL
		lbl.TextColor3 = HColors.PrimaryTeal
		local stroke = chip:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = HColors.PrimaryTeal
		end
	end
end

local function showEmptyMessage(
	scroll: ScrollingFrame,
	text: string,
	isSecretStyle: boolean
): ()
	local card = CompetitionUIHelpers.createCard(
		scroll,
		"EmptyCard",
		if isSecretStyle then SecretColors.Bg else HColors.White,
		if isSecretStyle then SecretColors.Border else HColors.CreamCardBorder,
		10,
		1.2
	)
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	CompetitionUIHelpers.addPadding(card, 14, 14, 14, 14)

	local lbl = CompetitionUIHelpers.createLabel(
		card,
		text,
		12,
		if isSecretStyle then SecretColors.Text else HColors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	lbl.Size = UDim2.new(1, 0, 0, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.TextWrapped = true
end

local function buildNpcRow(
	parent: Instance,
	npc: Types.NpcRuntimeSnapshot,
	npcNameById: { [string]: string },
	order: number
): ()
	local row = CompetitionUIHelpers.createCard(
		parent,
		"Npc_" .. npc.id,
		HColors.SoftSurface,
		HColors.SoftBorder,
		8,
		1
	)
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	CompetitionUIHelpers.addPadding(row, 7, 9, 7, 9)

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Vertical
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, 4)
	rowLayout.Parent = row

	local topLine = Instance.new("Frame")
	topLine.Name = "TopLine"
	topLine.LayoutOrder = 1
	topLine.Size = UDim2.new(1, 0, 0, 18)
	topLine.BackgroundTransparency = 1
	topLine.Parent = row

	local rigDot = Instance.new("Frame")
	rigDot.Name = "RigDot"
	rigDot.AnchorPoint = Vector2.new(0, 0.5)
	rigDot.Position = UDim2.fromScale(0, 0.5)
	rigDot.Size = UDim2.fromOffset(8, 8)
	rigDot.BackgroundColor3 = if npc.isRigActive then RIG_ON else RIG_OFF
	rigDot.BorderSizePixel = 0
	rigDot.Parent = topLine
	CompetitionUIHelpers.addCorner(rigDot, 4)

	local nameLbl = CompetitionUIHelpers.createLabel(
		topLine,
		npc.name,
		12,
		HColors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	nameLbl.Position = UDim2.fromOffset(14, 0)
	nameLbl.Size = UDim2.new(0.62, -14, 1, 0)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local roleText = if npc.relation ~= "" then npc.relation else npc.role
	local roleLbl = CompetitionUIHelpers.createLabel(
		topLine,
		roleText,
		10,
		HColors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Right
	)
	roleLbl.AnchorPoint = Vector2.new(1, 0)
	roleLbl.Position = UDim2.fromScale(1, 0)
	roleLbl.Size = UDim2.fromScale(0.38, 1)
	roleLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local actLbl = CompetitionUIHelpers.createLabel(
		row,
		if npc.activity ~= "" then npc.activity else "Beraktivitas di dusun",
		11,
		HColors.PrimaryIndigoDark,
		Enum.Font.Gotham,
		Enum.TextXAlignment.Left
	)
	actLbl.Name = "Activity"
	actLbl.LayoutOrder = 2
	actLbl.Size = UDim2.new(1, 0, 0, 0)
	actLbl.AutomaticSize = Enum.AutomaticSize.Y
	actLbl.TextWrapped = true

	local badges = Instance.new("Frame")
	badges.Name = "Badges"
	badges.LayoutOrder = 3
	badges.Size = UDim2.new(1, 0, 0, 0)
	badges.AutomaticSize = Enum.AutomaticSize.Y
	badges.BackgroundTransparency = 1
	badges.Parent = row

	local badgeLayout = Instance.new("UIListLayout")
	badgeLayout.FillDirection = Enum.FillDirection.Horizontal
	badgeLayout.Wraps = true
	badgeLayout.Padding = UDim.new(0, 5)
	badgeLayout.Parent = badges

	makeBadge(
		badges,
		"NodeBadge",
		formatNodeLabel(npc.currentNode),
		SOFT_BLUE,
		BLUE_TEXT,
		1
	)

	if npc.isSheltering then
		makeBadge(badges, "ShelterBadge", "Berteduh", SOFT_AMBER, AMBER_TEXT, 2)
	end

	if type(npc.escortTargetId) == "string" and npc.escortTargetId ~= "" then
		local targetName = npcNameById[npc.escortTargetId]
			or formatNodeLabel(npc.escortTargetId)
		makeBadge(
			badges,
			"EscortBadge",
			"Bersama " .. targetName,
			SOFT_GREEN,
			HColors.EmeraldSuccessDark,
			3
		)
	end

	if npc.isRigActive then
		makeBadge(badges, "RigBadge", "Aktif", SOFT_TEAL, HColors.PrimaryTeal, 4)
	end

	if onOpenMemoryRef ~= nil then
		local actionRow = Instance.new("Frame")
		actionRow.Name = "ActionRow"
		actionRow.LayoutOrder = 4
		actionRow.Size = UDim2.new(1, 0, 0, 44)
		actionRow.BackgroundTransparency = 1
		actionRow.Parent = row

		local memBtn = CompetitionUIHelpers.createButton(actionRow, {
			name = "MemoryButton",
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.fromScale(1, 0.5),
			size = UDim2.fromOffset(92, 44),
			bgColor = HColors.PrimaryIndigo,
			text = "Memori",
			textColor = HColors.White,
			textSize = 12,
			cornerRadius = 8,
		})
		local npcId = npc.id
		memBtn.Activated:Connect(function()
			local handler = onOpenMemoryRef
			if handler ~= nil then
				handler(npcId)
			end
		end)
	end
end

local function renderWargaList(payload: SnapshotPayload): ()
	local scroll = scrollFrame
	if scroll == nil then
		return
	end
	CompetitionUIHelpers.clearGuiChildren(scroll)

	local npcs = if type(payload.npcs) == "table" then payload.npcs else {}
	local families = if type(payload.families) == "table" then payload.families else {}
	local totalNpcs = if type(payload.totalNpcs) == "number" then payload.totalNpcs else #npcs
	local activeRigs = if type(payload.activeRigs) == "number" then payload.activeRigs else 0

	setSummary(
		string.format(
			"%d/%d Warga • Rig %d/%d • %d/%d Kel",
			math.max(0, math.floor(totalNpcs)),
			NPC_TOTAL_TARGET,
			math.max(0, math.floor(activeRigs)),
			MAX_ACTIVE_RIGS,
			#families,
			NPC_FAMILY_TARGET
		),
		false
	)

	if #npcs == 0 then
		showEmptyMessage(scroll, "Data warga dusun belum tersedia saat ini.", false)
		return
	end

	local npcNameById: { [string]: string } = {}
	local npcsByFamily: { [string]: { Types.NpcRuntimeSnapshot } } = {}
	for _, npc in ipairs(npcs) do
		if type(npc) == "table" and type(npc.id) == "string" then
			npcNameById[npc.id] = npc.name
			local famKey = if type(npc.familyId) == "string" and npc.familyId ~= ""
				then npc.familyId
				else "_lainnya"
			local bucket = npcsByFamily[famKey]
			if bucket == nil then
				bucket = {}
				npcsByFamily[famKey] = bucket
			end
			table.insert(bucket, npc)
		end
	end

	local renderedFamilyIds: { [string]: boolean } = {}
	local cardOrder = 0

	local function createFamilyCard(
		famId: string,
		surname: string,
		homeNode: string,
		summary: string,
		members: { Types.NpcRuntimeSnapshot }
	): ()
		cardOrder += 1
		local card = CompetitionUIHelpers.createCard(
			scroll,
			"Family_" .. famId,
			HColors.White,
			HColors.CreamCardBorder,
			12,
			1.2
		)
		card.LayoutOrder = cardOrder
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		CompetitionUIHelpers.addPadding(card, 10, 10, 10, 10)

		local cLayout = Instance.new("UIListLayout")
		cLayout.FillDirection = Enum.FillDirection.Vertical
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Padding = UDim.new(0, 6)
		cLayout.Parent = card

		local headRow = Instance.new("Frame")
		headRow.Name = "FamilyHeader"
		headRow.LayoutOrder = 1
		headRow.Size = UDim2.new(1, 0, 0, 20)
		headRow.BackgroundTransparency = 1
		headRow.Parent = card

		local famTitle = CompetitionUIHelpers.createLabel(
			headRow,
			"Keluarga " .. surname,
			13,
			HColors.PrimaryIndigo,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		famTitle.Size = UDim2.fromScale(0.72, 1)
		famTitle.TextTruncate = Enum.TextTruncate.AtEnd

		local countLbl = CompetitionUIHelpers.createLabel(
			headRow,
			string.format("%d anggota", #members),
			11,
			HColors.SlateMuted,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		countLbl.AnchorPoint = Vector2.new(1, 0)
		countLbl.Position = UDim2.fromScale(1, 0)
		countLbl.Size = UDim2.fromScale(0.28, 1)

		local metaText = if summary ~= ""
			then string.format("%s • %s", formatNodeLabel(homeNode), summary)
			else "Asal: " .. formatNodeLabel(homeNode)
		local metaLbl = CompetitionUIHelpers.createLabel(
			card,
			metaText,
			10,
			HColors.SlateMuted,
			Enum.Font.Gotham,
			Enum.TextXAlignment.Left
		)
		metaLbl.LayoutOrder = 2
		metaLbl.Size = UDim2.new(1, 0, 0, 0)
		metaLbl.AutomaticSize = Enum.AutomaticSize.Y
		metaLbl.TextWrapped = true

		for idx, member in ipairs(members) do
			buildNpcRow(card, member, npcNameById, idx + 2)
		end
	end

	for _, fam in ipairs(families) do
		if type(fam) == "table" and type(fam.id) == "string" then
			renderedFamilyIds[fam.id] = true
			local members = npcsByFamily[fam.id] or {}
			createFamilyCard(fam.id, fam.surname, fam.homeNode, fam.summary, members)
		end
	end

	for famId, members in pairs(npcsByFamily) do
		if not renderedFamilyIds[famId] and #members > 0 then
			local label = if famId == "_lainnya" then "Cimpon" else formatNodeLabel(famId)
			createFamilyCard(famId, label, "gerbang", "", members)
		end
	end
end

local function renderSecretList(payload: SecretPayload): ()
	local scroll = scrollFrame
	if scroll == nil then
		return
	end
	CompetitionUIHelpers.clearGuiChildren(scroll)

	local rawMissions = if type(payload.missions) == "table" then payload.missions else {}
	local visible: { SecretEntry } = {}
	for _, entry in ipairs(rawMissions) do
		if type(entry) == "table" and entry.status ~= nil and entry.status ~= "undiscovered" then
			table.insert(visible, entry)
		end
	end

	local rawTotal = payload.totalCount
	local totalCount = SECRET_TOTAL_FALLBACK
	local hasServerTotal = false
	if type(rawTotal) == "number" and rawTotal > 0 then
		hasServerTotal = true
		totalCount = math.floor(rawTotal)
	end
	totalCount = math.max(#visible, totalCount)
	local rawUndiscovered = payload.undiscoveredCount
	local undiscovered = if hasServerTotal and type(rawUndiscovered) == "number"
		then math.max(0, math.floor(rawUndiscovered))
		else math.max(0, totalCount - #visible)
	setSummary(
		string.format("%d/%d terungkap • %d belum", #visible, totalCount, undiscovered),
		true
	)

	if #visible == 0 then
		showEmptyMessage(
			scroll,
			string.format(
				"Belum ada misi rahasia yang terungkap.\n"
					.. "Ajak warga berbicara atau periksa petunjuk berkilau di Dusun Cimpon.\n"
					.. "(%d/%d misteri belum ditemukan)",
				undiscovered,
				totalCount
			),
			true
		)
		return
	end

	for idx, entry in ipairs(visible) do
		local card = CompetitionUIHelpers.createCard(
			scroll,
			"Secret_" .. entry.id,
			SecretColors.Bg,
			SecretColors.Border,
			12,
			1.5
		)
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		CompetitionUIHelpers.addPadding(card, 10, 12, 10, 12)

		local cLayout = Instance.new("UIListLayout")
		cLayout.FillDirection = Enum.FillDirection.Vertical
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Padding = UDim.new(0, 5)
		cLayout.Parent = card

		local head = Instance.new("Frame")
		head.Name = "Header"
		head.LayoutOrder = 1
		head.Size = UDim2.new(1, 0, 0, 22)
		head.BackgroundTransparency = 1
		head.Parent = card

		local titleText = if type(entry.title) == "string" and entry.title ~= ""
			then entry.title
			else "Misteri Terungkap"
		local titleLbl = CompetitionUIHelpers.createLabel(
			head,
			titleText,
			13,
			SecretColors.Gold,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLbl.Size = UDim2.fromScale(0.72, 1)
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local statusLabel = if entry.status == "claimed"
			then "Diklaim"
			elseif entry.status == "completed" then "Selesai"
			else "Aktif"
		local statusBg = if entry.status == "claimed"
			then SecretColors.Gold
			else SecretColors.Surface
		local statusTextCol = if entry.status == "claimed"
			then SecretColors.Bg
			else SecretColors.Gold

		local statusChip = makeBadge(
			head,
			"StatusChip",
			statusLabel,
			statusBg,
			statusTextCol,
			2,
			SecretColors.Border
		)
		statusChip.AnchorPoint = Vector2.new(1, 0.5)
		statusChip.Position = UDim2.fromScale(1, 0.5)

		if type(entry.description) == "string" and entry.description ~= "" then
			local descLbl = CompetitionUIHelpers.createLabel(
				card,
				entry.description,
				11,
				SecretColors.Text,
				Enum.Font.Gotham,
				Enum.TextXAlignment.Left
			)
			descLbl.LayoutOrder = 2
			descLbl.Size = UDim2.new(1, 0, 0, 0)
			descLbl.AutomaticSize = Enum.AutomaticSize.Y
			descLbl.TextWrapped = true
		end

		if type(entry.hint) == "string" and entry.hint ~= "" then
			local hintLbl = CompetitionUIHelpers.createLabel(
				card,
				"Catatan: " .. entry.hint,
				10,
				SecretColors.Gold,
				Enum.Font.GothamMedium,
				Enum.TextXAlignment.Left
			)
			hintLbl.LayoutOrder = 3
			hintLbl.Size = UDim2.new(1, 0, 0, 0)
			hintLbl.AutomaticSize = Enum.AutomaticSize.Y
			hintLbl.TextWrapped = true
		end
	end
end

local function fetchAndRenderWarga(): ()
	if isFetchingWarga or scrollFrame == nil then
		return
	end
	if remotesRef == nil or remotesRef.GetNpcLifeSnapshot == nil then
		CompetitionUIHelpers.clearGuiChildren(scrollFrame)
		setSummary(defaultWargaSummary(), false)
		showEmptyMessage(scrollFrame, "Layanan kehidupan NPC belum tersedia.", false)
		return
	end

	isFetchingWarga = true
	setSummary("Memuat data warga...", false)
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.GetNpcLifeSnapshot,
		FETCH_TIMEOUT_SEC
	)
	isFetchingWarga = false

	if screenGui == nil or screenGui.Parent == nil or activeTab ~= "warga" then
		return
	end
	if not ok or type(res) ~= "table" then
		if scrollFrame ~= nil then
			CompetitionUIHelpers.clearGuiChildren(scrollFrame)
			showEmptyMessage(scrollFrame, "Gagal memuat data warga. Ketuk Muat Ulang.", false)
		end
		setSummary(defaultWargaSummary(), false)
		return
	end

	renderWargaList(res :: SnapshotPayload)
end

local function fetchAndRenderSecret(): ()
	if isFetchingSecret or scrollFrame == nil then
		return
	end
	if remotesRef == nil or remotesRef.GetSecretMissions == nil then
		CompetitionUIHelpers.clearGuiChildren(scrollFrame)
		setSummary(
			string.format(
				"0/%d terungkap • %d belum",
				SECRET_TOTAL_FALLBACK,
				SECRET_TOTAL_FALLBACK
			),
			true
		)
		showEmptyMessage(scrollFrame, "Layanan misi rahasia belum tersedia.", true)
		return
	end

	isFetchingSecret = true
	setSummary("Memuat misi rahasia...", true)
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.GetSecretMissions,
		FETCH_TIMEOUT_SEC
	)
	isFetchingSecret = false

	if screenGui == nil or screenGui.Parent == nil or activeTab ~= "rahasia" then
		return
	end
	if not ok or type(res) ~= "table" then
		if scrollFrame ~= nil then
			CompetitionUIHelpers.clearGuiChildren(scrollFrame)
			showEmptyMessage(scrollFrame, "Gagal memuat misi rahasia. Ketuk Muat Ulang.", true)
		end
		setSummary("Misteri belum tersedia", true)
		return
	end

	renderSecretList(res :: SecretPayload)
end

local function switchTab(tab: RoutineTab): ()
	activeTab = tab
	updateTabStyles()
	if scrollFrame ~= nil then
		scrollFrame.CanvasPosition = Vector2.zero
	end
	if tab == "warga" then
		task.spawn(fetchAndRenderWarga)
	else
		task.spawn(fetchAndRenderSecret)
	end
end

local function onSecretMissionEvent(payload: any): ()
	local title = "Misteri Terungkap!"
	local subtitle = "Sebuah misi rahasia Dusun Cimpon telah ditemukan."
	if type(payload) == "table" then
		if type(payload.title) == "string" and payload.title ~= "" then
			title = payload.title
		end
		if type(payload.rewardCoins) == "number" and payload.rewardCoins > 0 then
			subtitle = string.format(
				"Hadiah: +%d Koin • +%d XP",
				payload.rewardCoins,
				if type(payload.rewardXp) == "number" then payload.rewardXp else 0
			)
		elseif type(payload.description) == "string" and payload.description ~= "" then
			subtitle = payload.description
		end
	end

	fireSecretSfx()
	showDiscoveryToast(title, subtitle)

	if panelOpen and activeTab == "rahasia" then
		task.spawn(fetchAndRenderSecret)
	end
end

local function onNpcLifeUpdated(payload: any): ()
	if not panelOpen or activeTab ~= "warga" or type(payload) ~= "table" then
		return
	end
	local now = os.clock()
	if (now - lastNpcLifeRefreshAt) < NPC_LIFE_REFRESH_INTERVAL_SEC then
		return
	end
	lastNpcLifeRefreshAt = now
	renderWargaList(payload :: SnapshotPayload)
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
	gui.DisplayOrder = 25
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Auto-fading golden discovery toast (visible even when modal is closed)
	local toast = CompetitionUIHelpers.createCard(
		gui,
		"SecretDiscoveryToast",
		SecretColors.Bg,
		SecretColors.Gold,
		14,
		2
	)
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 18)
	toast.Size = UDim2.fromScale(0.86, 0)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.Visible = false
	CompetitionUIHelpers.addPadding(toast, 10, 16, 10, 16)
	toastFrame = toast

	local toastConstraint = Instance.new("UISizeConstraint")
	toastConstraint.MinSize = Vector2.new(240, 48)
	toastConstraint.MaxSize = Vector2.new(420, 110)
	toastConstraint.Parent = toast

	local tLayout = Instance.new("UIListLayout")
	tLayout.FillDirection = Enum.FillDirection.Vertical
	tLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tLayout.Padding = UDim.new(0, 2)
	tLayout.Parent = toast

	local tTitle = CompetitionUIHelpers.createLabel(
		toast,
		"",
		14,
		SecretColors.Gold,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	tTitle.Name = "Title"
	tTitle.LayoutOrder = 1
	tTitle.Size = UDim2.new(1, 0, 0, 0)
	tTitle.AutomaticSize = Enum.AutomaticSize.Y
	tTitle.TextWrapped = true
	toastTitleLabel = tTitle

	local tBody = CompetitionUIHelpers.createLabel(
		toast,
		"",
		12,
		SecretColors.Text,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	tBody.Name = "Subtitle"
	tBody.LayoutOrder = 2
	tBody.Size = UDim2.new(1, 0, 0, 0)
	tBody.AutomaticSize = Enum.AutomaticSize.Y
	tBody.TextWrapped = true
	toastBodyLabel = tBody

	local shell = CompetitionUIHelpers.createModalShell(gui, {
		title = "Dusun Cimpon",
		backdropName = "NpcRoutineBackdrop",
		cardName = "NpcRoutineCard",
		headerColor1 = HColors.PrimaryTeal,
		headerColor2 = HColors.PrimaryIndigoDark,
		cardSize = UDim2.fromScale(0.92, 0.86),
		minSize = Vector2.new(300, 300),
		maxSize = Vector2.new(620, 620),
		headerHeightScale = 0.12,
		closeText = "Tutup",
	})
	backdropFrame = shell.backdrop
	shell.modal.Active = true

	-- Ensure >= 44px touch target on Close button across all screen sizes
	shell.closeButton.Size = UDim2.fromOffset(76, 44)
	shell.closeButton.Position = UDim2.new(1, -12, 0.5, 0)
	trackConn(shell.closeButton.Activated:Connect(function()
		NpcRoutineUI.close()
	end))

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = shell.body

	-- Tabs row (>= 44px height)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.LayoutOrder = 1
	tabBar.Size = UDim2.new(1, 0, 0, 44)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = shell.body

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local wargaBtn = CompetitionUIHelpers.createButton(tabBar, {
		name = "TabWarga",
		text = "Warga & Keluarga",
		bgColor = HColors.PrimaryTeal,
		textColor = HColors.White,
		textSize = 13,
		cornerRadius = 10,
		size = UDim2.new(0.49, 0, 0, 44),
		layoutOrder = 1,
		strokeColor = HColors.SoftBorder,
		strokeThickness = 1,
	})
	tabWargaBtn = wargaBtn
	trackConn(wargaBtn.Activated:Connect(function()
		switchTab("warga")
	end))

	local secretBtn = CompetitionUIHelpers.createButton(tabBar, {
		name = "TabRahasia",
		text = "Misi Rahasia",
		bgColor = SOFT_SLATE,
		textColor = HColors.SlateText,
		textSize = 13,
		cornerRadius = 10,
		size = UDim2.new(0.49, 0, 0, 44),
		layoutOrder = 2,
		strokeColor = HColors.SoftBorder,
		strokeThickness = 1,
	})
	tabSecretBtn = secretBtn
	trackConn(secretBtn.Activated:Connect(function()
		switchTab("rahasia")
	end))

	-- Summary bar + Refresh button (>= 44px)
	local infoRow = Instance.new("Frame")
	infoRow.Name = "InfoRow"
	infoRow.LayoutOrder = 2
	infoRow.Size = UDim2.new(1, 0, 0, 44)
	infoRow.BackgroundTransparency = 1
	infoRow.Parent = shell.body

	local sChip = CompetitionUIHelpers.createCard(
		infoRow,
		"SummaryChip",
		SOFT_TEAL,
		HColors.PrimaryTeal,
		10,
		1
	)
	sChip.Size = UDim2.new(1, -104, 1, 0)
	CompetitionUIHelpers.addPadding(sChip, 4, 10, 4, 10)
	summaryChip = sChip

	local sLbl = CompetitionUIHelpers.createLabel(
		sChip,
		defaultWargaSummary(),
		11,
		HColors.PrimaryTeal,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	sLbl.Size = UDim2.fromScale(1, 1)
	sLbl.TextTruncate = Enum.TextTruncate.AtEnd
	summaryLabel = sLbl

	local refreshBtn = CompetitionUIHelpers.createButton(infoRow, {
		name = "RefreshButton",
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.fromScale(1, 0.5),
		size = UDim2.fromOffset(96, 44),
		bgColor = HColors.PrimaryIndigo,
		text = "Muat Ulang",
		textColor = HColors.White,
		textSize = 12,
		cornerRadius = 10,
	})
	trackConn(refreshBtn.Activated:Connect(function()
		switchTab(activeTab)
	end))

	-- Scrollable content list
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 1, -104)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = HColors.CreamCardBorder
	scroll.Parent = shell.body
	CompetitionUIHelpers.addPadding(scroll, 2, 6, 8, 2)
	scrollFrame = scroll

	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = scroll

	trackConn(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and panelOpen and input.KeyCode == Enum.KeyCode.Escape then
			NpcRoutineUI.close()
		end
	end))

	gui.Destroying:Connect(function()
		clearConnections()
		if activeFadeTween ~= nil then
			activeFadeTween:Cancel()
			activeFadeTween = nil
		end
		screenGui = nil
		backdropFrame = nil
		tabWargaBtn = nil
		tabSecretBtn = nil
		summaryChip = nil
		summaryLabel = nil
		scrollFrame = nil
		toastFrame = nil
		toastTitleLabel = nil
		toastBodyLabel = nil
		initialized = false
		panelOpen = false
	end)

	return gui
end

function NpcRoutineUI.open(tab: string?): ()
	if screenGui == nil or screenGui.Parent == nil then
		return
	end
	panelOpen = true
	if backdropFrame ~= nil then
		backdropFrame.Visible = true
	end
	switchTab(normalizeTab(tab))
end

function NpcRoutineUI.close(): ()
	panelOpen = false
	if backdropFrame ~= nil then
		backdropFrame.Visible = false
	end
end

function NpcRoutineUI.toggle(): ()
	if panelOpen then
		NpcRoutineUI.close()
	else
		NpcRoutineUI.open(activeTab)
	end
end

function NpcRoutineUI.isOpen(): boolean
	return panelOpen
end

function NpcRoutineUI.init(remotes: any, opts: NpcRoutineUIOpts?): ()
	if initialized and screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end
	remotesRef = remotes
	if type(opts) == "table" then
		playSfxRef = if type(opts.playSfx) == "function"
			then opts.playSfx
			elseif type(opts.onSfx) == "function" then opts.onSfx
			else nil
		onOpenMemoryRef = if type(opts.onOpenMemory) == "function"
			then opts.onOpenMemory
			else nil
	else
		playSfxRef = nil
		onOpenMemoryRef = nil
	end

	initialized = true
	screenGui = buildGui()
	updateTabStyles()

	if type(remotes) == "table" then
		local secretEvt = remotes.SecretMissionEvent
		if secretEvt ~= nil and secretEvt.OnClientEvent ~= nil then
			trackConn(secretEvt.OnClientEvent:Connect(onSecretMissionEvent))
		end
		local lifeEvt = remotes.NpcLifeUpdated
		if lifeEvt ~= nil and lifeEvt.OnClientEvent ~= nil then
			trackConn(lifeEvt.OnClientEvent:Connect(onNpcLifeUpdated))
		end
	end
end

return NpcRoutineUI
