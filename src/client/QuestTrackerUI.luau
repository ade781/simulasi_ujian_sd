--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type QuestTab = "story" | "daily" | "weekly"

export type QuestTrackerOpts = {
	onSfx: ((sfxId: string) -> ())?,
}

type ChapterProgress = {
	chapter: number,
	title: string,
	focus: string,
	summary: string,
	completedQuests: number,
	totalQuests: number,
	unlocked: boolean,
	completed: boolean,
}

type StoryStatePayload = {
	arcTitle: string,
	currentChapter: number,
	totalChapters: number,
	completedQuests: number,
	totalQuests: number,
	allCompleted: boolean,
	chapters: { ChapterProgress },
}

local GUI_NAME = "QuestTrackerGui"
local WHITE = Color3.fromRGB(255, 255, 255)
local TRACK_BG = Color3.fromRGB(226, 232, 240)
local CLAIMED_BG = Color3.fromRGB(226, 232, 240)
local DISABLED_BG = Color3.fromRGB(203, 213, 225)
local SOFT_PURPLE = Color3.fromRGB(243, 232, 255)
local SOFT_BLUE = Color3.fromRGB(224, 242, 254)
local SOFT_AMBER = Color3.fromRGB(254, 243, 199)
local SOFT_GREEN = Color3.fromRGB(209, 250, 229)
local SOFT_RED = Color3.fromRGB(254, 226, 226)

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

local Colors = table.freeze({
	Indigo = v4Color("PrimaryIndigo", Color3.fromRGB(67, 56, 202)),
	IndigoDark = v4Color("PrimaryIndigoDark", Color3.fromRGB(49, 46, 129)),
	Gold = v4Color("GoldTrophy", Color3.fromRGB(234, 179, 8)),
	Emerald = v4Color("EmeraldSuccess", Color3.fromRGB(16, 185, 129)),
	EmeraldDark = v4Color("EmeraldSuccessDark", Color3.fromRGB(5, 150, 105)),
	Crimson = v4Color("CrimsonDanger", Color3.fromRGB(220, 38, 38)),
	Cream = v4Color("CreamCard", Color3.fromRGB(252, 249, 242)),
	CreamBorder = v4Color("CreamCardBorder", Color3.fromRGB(226, 218, 202)),
	SlateMuted = v4Color("SlateMuted", Color3.fromRGB(100, 116, 139)),
	SlateText = v4Color("SlateText", Color3.fromRGB(30, 41, 59)),
	DarkBackdrop = v4Color("DarkBackdrop", Color3.fromRGB(15, 23, 42)),
	DarkSurface = v4Color("DarkSurface", Color3.fromRGB(30, 41, 59)),
	QuestStory = v4Color("QuestStory", Color3.fromRGB(147, 51, 234)),
	QuestDaily = v4Color("QuestDaily", Color3.fromRGB(14, 165, 233)),
	QuestWeekly = v4Color("QuestWeekly", Color3.fromRGB(217, 119, 6)),
})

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

local SecretColors = table.freeze({
	Gold = v5Color("SecretGold", Color3.fromRGB(250, 204, 21)),
	Bg = v5Color("SecretBg", Color3.fromRGB(28, 22, 42)),
	Border = v5Color("SecretBorder", Color3.fromRGB(161, 98, 7)),
})

local TAB_META: { { id: QuestTab, label: string, accent: Color3, softBg: Color3 } } = {
	{ id = "story", label = "Cerita", accent = Colors.QuestStory, softBg = SOFT_PURPLE },
	{ id = "daily", label = "Harian", accent = Colors.QuestDaily, softBg = SOFT_BLUE },
	{ id = "weekly", label = "Mingguan", accent = Colors.QuestWeekly, softBg = SOFT_AMBER },
}

local QuestTrackerUI = {}

local initialized = false
local isExpanded = false
local isRefreshing = false
local activeTab: QuestTab = "story"
local remotesRef: any = nil
local onSfxRef: ((sfxId: string) -> ())? = nil
local statusToken = 0

local questDefs: { Types.QuestDef } = {}
local questStates: { [string]: Types.QuestState } = {}
local questDefById: { [string]: Types.QuestDef } = {}
local storyState: StoryStatePayload? = nil
local dayKey = ""
local weekKey = ""
local claimingById: { [string]: boolean } = {}
local secretDiscoveredCount = 0
local secretTotalCount = 0
local secretLoaded = false
local isFetchingSecret = false

local screenGui: ScreenGui? = nil
local toggleBadge: TextLabel? = nil
local toggleSubtitle: TextLabel? = nil
local panelFrame: Frame? = nil
local chapterChip: Frame? = nil
local chapterChipLabel: TextLabel? = nil
local secretBadgeLabel: TextLabel? = nil
local statusBanner: TextLabel? = nil
local questScroll: ScrollingFrame? = nil
local tabButtons: { [QuestTab]: TextButton } = {}

local connections: { RBXScriptConnection } = {}
local itemConnections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function trackItemConn(conn: RBXScriptConnection): ()
	table.insert(itemConnections, conn)
end

local function clearItemConnections(): ()
	for _, conn in ipairs(itemConnections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(itemConnections)
end

local function clearAllConnections(): ()
	clearItemConnections()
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

local function countClaimable(): number
	local count = 0
	for _, def in ipairs(questDefs) do
		local st = questStates[def.id]
		if st ~= nil and st.completed and not st.claimed then
			count += 1
		end
	end
	return count
end

local function getAccentForKind(kind: QuestTab): Color3
	for _, meta in ipairs(TAB_META) do
		if meta.id == kind then
			return meta.accent
		end
	end
	return Colors.Indigo
end

local function getSoftBgForKind(kind: QuestTab): Color3
	for _, meta in ipairs(TAB_META) do
		if meta.id == kind then
			return meta.softBg
		end
	end
	return SOFT_BLUE
end

local function formatRewardText(reward: Types.QuestReward): string
	local parts: { string } = {}
	if reward.coins > 0 then
		table.insert(parts, string.format("+%d Koin", reward.coins))
	end
	if reward.stars > 0 then
		table.insert(parts, string.format("+%d Bintang", reward.stars))
	end
	if reward.xp > 0 then
		table.insert(parts, string.format("+%d XP", reward.xp))
	end
	if #parts == 0 then
		return "Hadiah Spesial"
	end
	return table.concat(parts, " • ")
end

local function getChapterSummaryText(): string
	local s = storyState
	if s ~= nil and type(s.currentChapter) == "number" and type(s.totalChapters) == "number" then
		local title = ""
		if type(s.chapters) == "table" then
			for _, ch in ipairs(s.chapters) do
				if type(ch) == "table" and ch.chapter == s.currentChapter then
					title = if type(ch.title) == "string" then ch.title else ""
					break
				end
			end
		end
		if s.allCompleted then
			return string.format("Bab %d/%d Selesai!", s.totalChapters, s.totalChapters)
		end
		if title ~= "" then
			return string.format("Bab %d/%d: %s", s.currentChapter, s.totalChapters, title)
		end
		return string.format("Bab %d/%d", s.currentChapter, s.totalChapters)
	end
	return "Cerita Dusun Cimpon"
end

local function updateCompactPill(): ()
	local claimable = countClaimable()
	if toggleBadge ~= nil then
		if claimable > 0 then
			toggleBadge.Visible = true
			toggleBadge.Text = tostring(claimable)
		else
			toggleBadge.Visible = false
		end
	end

	if toggleSubtitle ~= nil then
		if claimable > 0 then
			toggleSubtitle.Text = string.format("%d siap diklaim", claimable)
			toggleSubtitle.TextColor3 = Colors.Gold
		elseif storyState ~= nil and type(storyState.currentChapter) == "number" then
			local done = if type(storyState.completedQuests) == "number"
				then storyState.completedQuests
				else 0
			local total = if type(storyState.totalQuests) == "number"
				then storyState.totalQuests
				else 0
			toggleSubtitle.Text =
				string.format("Bab %d • %d/%d", storyState.currentChapter, done, total)
			toggleSubtitle.TextColor3 = Color3.fromRGB(203, 213, 225)
		else
			toggleSubtitle.Text = "Ketuk untuk buka"
			toggleSubtitle.TextColor3 = Color3.fromRGB(203, 213, 225)
		end
	end
end

local function updateSecretBadge(): ()
	local lbl = secretBadgeLabel
	if lbl == nil then
		return
	end
	if secretTotalCount > 0 then
		lbl.Text = string.format("★ %d/%d", secretDiscoveredCount, secretTotalCount)
	else
		lbl.Text = string.format("★ %d", secretDiscoveredCount)
	end
end

local function fetchSecretCount(): ()
	if isFetchingSecret or remotesRef == nil or remotesRef.GetSecretMissions == nil then
		return
	end
	isFetchingSecret = true
	local ok, payload = RemoteInvokeHelper.invokeWithTimeout(remotesRef.GetSecretMissions, 8)
	isFetchingSecret = false

	if screenGui == nil or screenGui.Parent == nil then
		return
	end
	if not ok or type(payload) ~= "table" then
		return
	end

	-- Spoiler-free: only count discovered/active/claimed entries; never read titles or hints.
	local count = 0
	if type(payload.missions) == "table" then
		for _, entry in ipairs(payload.missions) do
			if
				type(entry) == "table"
				and entry.status ~= nil
				and entry.status ~= "undiscovered"
			then
				count += 1
			end
		end
	end
	secretDiscoveredCount = count
	secretTotalCount = if type(payload.totalCount) == "number"
		then math.max(0, math.floor(payload.totalCount))
		else 0
	secretLoaded = true
	updateSecretBadge()
end

local function updateChapterBadge(): ()
	if chapterChipLabel ~= nil then
		if activeTab == "story" then
			chapterChipLabel.Text = getChapterSummaryText()
		elseif activeTab == "daily" then
			local suffix = if dayKey ~= "" then " • " .. dayKey else ""
			chapterChipLabel.Text = "Misi Harian" .. suffix
		else
			local suffix = if weekKey ~= "" then " • " .. weekKey else ""
			chapterChipLabel.Text = "Misi Mingguan" .. suffix
		end
	end
	if chapterChip ~= nil then
		chapterChip.BackgroundColor3 = getSoftBgForKind(activeTab)
		local stroke = chapterChip:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = getAccentForKind(activeTab)
		end
	end
	if chapterChipLabel ~= nil then
		chapterChipLabel.TextColor3 = getAccentForKind(activeTab)
	end
end

local function showStatus(message: string, kind: "ok" | "err" | "info"): ()
	local banner = statusBanner
	if banner == nil then
		return
	end
	statusToken += 1
	local myToken = statusToken

	banner.Text = message
	banner.Visible = true
	if kind == "ok" then
		banner.BackgroundColor3 = SOFT_GREEN
		banner.TextColor3 = Colors.EmeraldDark
	elseif kind == "err" then
		banner.BackgroundColor3 = SOFT_RED
		banner.TextColor3 = Colors.Crimson
	else
		banner.BackgroundColor3 = SOFT_BLUE
		banner.TextColor3 = Colors.IndigoDark
	end

	task.delay(3.0, function()
		if statusToken == myToken and banner.Parent ~= nil then
			banner.Visible = false
		end
	end)
end

local function updateTabStyles(): ()
	for _, meta in ipairs(TAB_META) do
		local btn = tabButtons[meta.id]
		if btn ~= nil then
			local active = activeTab == meta.id
			btn.BackgroundColor3 = if active then meta.accent else TRACK_BG
			btn.TextColor3 = if active then WHITE else Colors.SlateText
		end
	end
end

local function sanitizeQuestState(def: Types.QuestDef, raw: any): Types.QuestState
	local target = math.max(1, math.floor(def.target))
	if type(raw) ~= "table" then
		return {
			questId = def.id,
			progress = 0,
			target = target,
			completed = false,
			claimed = false,
		}
	end
	local progress = if type(raw.progress) == "number"
		then math.clamp(math.floor(raw.progress), 0, target)
		else 0
	local completed = raw.completed == true or progress >= target
	if completed then
		progress = target
	end
	return {
		questId = def.id,
		progress = progress,
		target = target,
		completed = completed,
		claimed = completed and raw.claimed == true,
	}
end

local renderQuestList: () -> ()

local function handleClaim(def: Types.QuestDef): ()
	if claimingById[def.id] then
		return
	end
	local st = questStates[def.id]
	if st == nil or not st.completed or st.claimed then
		return
	end
	if remotesRef == nil or remotesRef.ClaimQuestReward == nil then
		showStatus("Layanan klaim belum tersedia.", "err")
		return
	end

	claimingById[def.id] = true
	showStatus(string.format("Mengklaim %s...", def.title), "info")
	renderQuestList()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(remotesRef.ClaimQuestReward, nil, def.id)
	claimingById[def.id] = nil

	if screenGui == nil or screenGui.Parent == nil then
		return
	end

	if not ok or type(res) ~= "table" then
		showStatus("Gagal mengklaim hadiah. Coba lagi.", "err")
		renderQuestList()
		return
	end

	if type(res.state) == "table" then
		questStates[def.id] = sanitizeQuestState(def, res.state)
	elseif res.ok == true then
		local prev = questStates[def.id]
		if prev ~= nil then
			prev.completed = true
			prev.claimed = true
			prev.progress = prev.target
		end
	end

	updateCompactPill()
	renderQuestList()

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true then "Hadiah diklaim!" else "Gagal mengklaim hadiah.")
	showStatus(msg, if res.ok == true then "ok" else "err")

	if res.ok == true then
		fireSfx("quest_complete")
		if def.kind == "story" then
			task.spawn(QuestTrackerUI.refresh)
		end
	end
end

local function clearListChildren(): ()
	clearItemConnections()
	local scroll = questScroll
	if scroll == nil then
		return
	end
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function getFilteredDefs(): { Types.QuestDef }
	local list: { Types.QuestDef } = {}
	for _, def in ipairs(questDefs) do
		if def.kind == activeTab then
			table.insert(list, def)
		end
	end
	table.sort(list, function(a: Types.QuestDef, b: Types.QuestDef): boolean
		local stA = questStates[a.id]
		local stB = questStates[b.id]
		local scoreA = if stA ~= nil
				and stA.completed
				and not stA.claimed
			then 0
			elseif stA ~= nil and stA.claimed then 2
			else 1
		local scoreB = if stB ~= nil
				and stB.completed
				and not stB.claimed
			then 0
			elseif stB ~= nil and stB.claimed then 2
			else 1
		if scoreA ~= scoreB then
			return scoreA < scoreB
		end
		local chA = a.chapter or 0
		local chB = b.chapter or 0
		if chA ~= chB then
			return chA < chB
		end
		return a.title < b.title
	end)
	return list
end

local function createQuestCard(scroll: ScrollingFrame, def: Types.QuestDef, order: number): ()
	local st = sanitizeQuestState(def, questStates[def.id])
	local accent = getAccentForKind(def.kind :: QuestTab)
	local ratio = if st.target > 0 then math.clamp(st.progress / st.target, 0, 1) else 0
	local isClaiming = claimingById[def.id] == true
	local canClaim = st.completed and not st.claimed and not isClaiming

	local card = Instance.new("Frame")
	card.Name = "Quest_" .. def.id
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = WHITE
	card.BorderSizePixel = 0
	card.Parent = scroll
	addCorner(card, 10)
	addStroke(
		card,
		if canClaim then Colors.Emerald else Colors.CreamBorder,
		if canClaim then 1.8 else 1,
		0
	)
	addPadding(card, 9, 9, 10, 10)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = card

	local titleRow = Instance.new("Frame")
	titleRow.Name = "TitleRow"
	titleRow.LayoutOrder = 1
	titleRow.Size = UDim2.fromScale(1, 0)
	titleRow.AutomaticSize = Enum.AutomaticSize.Y
	titleRow.BackgroundTransparency = 1
	titleRow.Parent = card

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Size = UDim2.fromScale(0.76, 0)
	titleLabel.AutomaticSize = Enum.AutomaticSize.Y
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 13
	titleLabel.TextColor3 = Colors.SlateText
	titleLabel.TextWrapped = true
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = def.title
	titleLabel.Parent = titleRow

	local countLabel = Instance.new("TextLabel")
	countLabel.Name = "ProgressCount"
	countLabel.AnchorPoint = Vector2.new(1, 0)
	countLabel.Position = UDim2.fromScale(1, 0)
	countLabel.Size = UDim2.fromScale(0.22, 0)
	countLabel.AutomaticSize = Enum.AutomaticSize.Y
	countLabel.BackgroundTransparency = 1
	countLabel.Font = Enum.Font.GothamBold
	countLabel.TextSize = 12
	countLabel.TextColor3 = if st.completed then Colors.EmeraldDark else accent
	countLabel.TextXAlignment = Enum.TextXAlignment.Right
	countLabel.Text = string.format("%d/%d", st.progress, st.target)
	countLabel.Parent = titleRow

	local descLabel = Instance.new("TextLabel")
	descLabel.Name = "Description"
	descLabel.LayoutOrder = 2
	descLabel.Size = UDim2.fromScale(1, 0)
	descLabel.AutomaticSize = Enum.AutomaticSize.Y
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.TextSize = 11
	descLabel.TextColor3 = Colors.SlateMuted
	descLabel.TextWrapped = true
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.Text = def.description
	descLabel.Parent = card

	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.LayoutOrder = 3
	track.Size = UDim2.new(1, 0, 0, 7)
	track.BackgroundColor3 = TRACK_BG
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = card
	addCorner(track, 4)

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.Size = UDim2.fromScale(ratio, 1)
	fill.BackgroundColor3 = if st.completed then Colors.Emerald else accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	addCorner(fill, 4)

	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.LayoutOrder = 4
	footer.Size = UDim2.new(1, 0, 0, 44)
	footer.BackgroundTransparency = 1
	footer.Parent = card

	local rewardLabel = Instance.new("TextLabel")
	rewardLabel.Name = "RewardSummary"
	rewardLabel.AnchorPoint = Vector2.new(0, 0.5)
	rewardLabel.Position = UDim2.fromScale(0, 0.5)
	rewardLabel.Size = UDim2.fromScale(0.66, 1)
	rewardLabel.BackgroundTransparency = 1
	rewardLabel.Font = Enum.Font.GothamMedium
	rewardLabel.TextSize = 11
	rewardLabel.TextColor3 = Colors.IndigoDark
	rewardLabel.TextWrapped = true
	rewardLabel.TextXAlignment = Enum.TextXAlignment.Left
	rewardLabel.Text = formatRewardText(def.reward)
	rewardLabel.Parent = footer

	local claimBtn = Instance.new("TextButton")
	claimBtn.Name = "ClaimButton"
	claimBtn.AnchorPoint = Vector2.new(1, 0.5)
	claimBtn.Position = UDim2.fromScale(1, 0.5)
	claimBtn.Size = UDim2.new(0.32, 0, 0, 44)
	claimBtn.Font = Enum.Font.GothamBold
	claimBtn.TextSize = 12
	claimBtn.BorderSizePixel = 0
	claimBtn.AutoButtonColor = canClaim
	claimBtn.Active = canClaim
	claimBtn.Interactable = canClaim
	claimBtn.Parent = footer
	addCorner(claimBtn, 8)

	if st.claimed then
		claimBtn.BackgroundColor3 = CLAIMED_BG
		claimBtn.TextColor3 = Colors.SlateMuted
		claimBtn.Text = "Diklaim"
	elseif isClaiming then
		claimBtn.BackgroundColor3 = DISABLED_BG
		claimBtn.TextColor3 = Colors.SlateText
		claimBtn.Text = "..."
	elseif st.completed then
		claimBtn.BackgroundColor3 = Colors.Emerald
		claimBtn.TextColor3 = WHITE
		claimBtn.Text = "Klaim"
		trackItemConn(claimBtn.Activated:Connect(function()
			handleClaim(def)
		end))
	else
		claimBtn.BackgroundColor3 = DISABLED_BG
		claimBtn.TextColor3 = Colors.SlateMuted
		claimBtn.Text = "Proses"
	end
end

renderQuestList = function()
	local scroll = questScroll
	if scroll == nil then
		return
	end
	clearListChildren()
	updateTabStyles()
	updateChapterBadge()

	local list = getFilteredDefs()
	if #list == 0 then
		local empty = Instance.new("TextLabel")
		empty.Name = "EmptyLabel"
		empty.Size = UDim2.new(1, 0, 0, 56)
		empty.BackgroundTransparency = 1
		empty.Font = Enum.Font.GothamMedium
		empty.TextSize = 12
		empty.TextColor3 = Colors.SlateMuted
		empty.TextWrapped = true
		empty.Text = "Belum ada misi pada kategori ini."
		empty.Parent = scroll
		return
	end

	for i, def in ipairs(list) do
		createQuestCard(scroll, def, i)
	end
end

local function switchTab(tab: QuestTab): ()
	activeTab = tab
	renderQuestList()
	if questScroll ~= nil then
		questScroll.CanvasPosition = Vector2.zero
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
	gui.DisplayOrder = 14
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Compact expandable toggle pill (hidden by default; opened via bottom dock "Misi" button)
	local pillBtn = Instance.new("TextButton")
	pillBtn.Name = "TrackerPill"
	pillBtn.AnchorPoint = Vector2.new(1, 0)
	pillBtn.Position = UDim2.new(1, -12, 0, 62)
	pillBtn.Size = UDim2.fromScale(0.18, 0.08)
	pillBtn.BackgroundColor3 = Colors.DarkBackdrop
	pillBtn.BackgroundTransparency = 0.2
	pillBtn.BorderSizePixel = 0
	pillBtn.Text = ""
	pillBtn.AutoButtonColor = true
	pillBtn.Visible = false
	pillBtn.Parent = gui
	addCorner(pillBtn, 12)
	addStroke(pillBtn, Colors.Indigo, 1.5, 0.15)
	addPadding(pillBtn, 6, 6, 10, 10)

	local pillConstraint = Instance.new("UISizeConstraint")
	pillConstraint.MinSize = Vector2.new(148, 48)
	pillConstraint.MaxSize = Vector2.new(210, 56)
	pillConstraint.Parent = pillBtn

	local pillTitle = Instance.new("TextLabel")
	pillTitle.Name = "Title"
	pillTitle.Size = UDim2.fromScale(0.78, 0.52)
	pillTitle.BackgroundTransparency = 1
	pillTitle.Font = Enum.Font.GothamBold
	pillTitle.TextSize = 13
	pillTitle.TextColor3 = WHITE
	pillTitle.TextXAlignment = Enum.TextXAlignment.Left
	pillTitle.Text = "Misi Sekolah"
	pillTitle.Parent = pillBtn

	local pillSub = Instance.new("TextLabel")
	pillSub.Name = "Subtitle"
	pillSub.Position = UDim2.fromScale(0, 0.52)
	pillSub.Size = UDim2.fromScale(0.86, 0.48)
	pillSub.BackgroundTransparency = 1
	pillSub.Font = Enum.Font.GothamMedium
	pillSub.TextSize = 11
	pillSub.TextColor3 = Color3.fromRGB(203, 213, 225)
	pillSub.TextXAlignment = Enum.TextXAlignment.Left
	pillSub.TextTruncate = Enum.TextTruncate.AtEnd
	pillSub.Text = "Ketuk untuk buka"
	pillSub.Parent = pillBtn
	toggleSubtitle = pillSub

	local badge = Instance.new("TextLabel")
	badge.Name = "ClaimBadge"
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.fromScale(1, 0.5)
	badge.Size = UDim2.fromOffset(22, 22)
	badge.BackgroundColor3 = Colors.Gold
	badge.Font = Enum.Font.GothamBold
	badge.TextSize = 11
	badge.TextColor3 = Colors.DarkBackdrop
	badge.Text = "0"
	badge.Visible = false
	badge.Parent = pillBtn
	addCorner(badge, 11)
	toggleBadge = badge

	trackConn(pillBtn.Activated:Connect(function()
		QuestTrackerUI.toggle()
	end))

	-- Expanded compact tracker panel (cleanly below top-right controls & above bottom dock)
	local panel = Instance.new("Frame")
	panel.Name = "TrackerPanel"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 62)
	panel.Size = UDim2.new(0.32, 0, 1, -134)
	panel.BackgroundColor3 = Colors.Cream
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Visible = false
	panel.Active = true
	panel.Parent = gui
	addCorner(panel, 14)
	addStroke(panel, Colors.CreamBorder, 1.5, 0)
	panelFrame = panel

	local panelConstraint = Instance.new("UISizeConstraint")
	panelConstraint.MinSize = Vector2.new(286, 170)
	panelConstraint.MaxSize = Vector2.new(380, 480)
	panelConstraint.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 48)
	header.BackgroundColor3 = Colors.Indigo
	header.BorderSizePixel = 0
	header.Parent = panel
	addPadding(header, 6, 6, 12, 8)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.AnchorPoint = Vector2.new(0, 0.5)
	headerTitle.Position = UDim2.fromScale(0, 0.5)
	headerTitle.Size = UDim2.fromScale(0.7, 0.8)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.GothamBold
	headerTitle.TextSize = 15
	headerTitle.TextColor3 = WHITE
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = "Pelacak Misi"
	headerTitle.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.fromScale(1, 0.5)
	closeBtn.Size = UDim2.fromOffset(44, 44)
	closeBtn.BackgroundColor3 = Colors.IndigoDark
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 15
	closeBtn.TextColor3 = WHITE
	closeBtn.Text = "X"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = header
	addCorner(closeBtn, 9)

	trackConn(closeBtn.Activated:Connect(function()
		QuestTrackerUI.close()
	end))

	-- Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 48)
	body.Size = UDim2.new(1, 0, 1, -48)
	body.BackgroundTransparency = 1
	body.Parent = panel
	addPadding(body, 8, 8, 10, 10)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 7)
	bodyLayout.Parent = body

	-- Chapter header badge + compact secret mission count chip
	local chRow = Instance.new("Frame")
	chRow.Name = "ChapterRow"
	chRow.LayoutOrder = 1
	chRow.Size = UDim2.new(1, 0, 0, 28)
	chRow.BackgroundTransparency = 1
	chRow.Parent = body

	local chChip = Instance.new("Frame")
	chChip.Name = "ChapterBadge"
	chChip.Size = UDim2.new(1, -74, 1, 0)
	chChip.BackgroundColor3 = SOFT_PURPLE
	chChip.BorderSizePixel = 0
	chChip.Parent = chRow
	addCorner(chChip, 8)
	addStroke(chChip, Colors.QuestStory, 1, 0.35)
	addPadding(chChip, 2, 2, 10, 10)
	chapterChip = chChip

	local chLabel = Instance.new("TextLabel")
	chLabel.Name = "Label"
	chLabel.Size = UDim2.fromScale(1, 1)
	chLabel.BackgroundTransparency = 1
	chLabel.Font = Enum.Font.GothamBold
	chLabel.TextSize = 11
	chLabel.TextColor3 = Colors.QuestStory
	chLabel.TextXAlignment = Enum.TextXAlignment.Left
	chLabel.TextTruncate = Enum.TextTruncate.AtEnd
	chLabel.Text = "Cerita Dusun Cimpon"
	chLabel.Parent = chChip
	chapterChipLabel = chLabel

	local secretChip = Instance.new("Frame")
	secretChip.Name = "SecretBadgeChip"
	secretChip.AnchorPoint = Vector2.new(1, 0.5)
	secretChip.Position = UDim2.fromScale(1, 0.5)
	secretChip.Size = UDim2.fromOffset(68, 28)
	secretChip.BackgroundColor3 = SecretColors.Bg
	secretChip.BorderSizePixel = 0
	secretChip.Parent = chRow
	addCorner(secretChip, 8)
	addStroke(secretChip, SecretColors.Border, 1, 0)
	addPadding(secretChip, 2, 2, 6, 6)

	local secretLbl = Instance.new("TextLabel")
	secretLbl.Name = "CountLabel"
	secretLbl.Size = UDim2.fromScale(1, 1)
	secretLbl.BackgroundTransparency = 1
	secretLbl.Font = Enum.Font.GothamBold
	secretLbl.TextSize = 11
	secretLbl.TextColor3 = SecretColors.Gold
	secretLbl.TextXAlignment = Enum.TextXAlignment.Center
	secretLbl.Text = "★ 0"
	secretLbl.Parent = secretChip
	secretBadgeLabel = secretLbl

	-- Tabs row (Cerita, Harian, Mingguan)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.LayoutOrder = 2
	tabBar.Size = UDim2.new(1, 0, 0, 38)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = body

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	table.clear(tabButtons)
	for _, meta in ipairs(TAB_META) do
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. meta.id
		btn.Size = UDim2.fromScale(0.32, 1)
		btn.BackgroundColor3 = TRACK_BG
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = Colors.SlateText
		btn.Text = meta.label
		btn.AutoButtonColor = true
		btn.Parent = tabBar
		addCorner(btn, 8)

		tabButtons[meta.id] = btn
		trackConn(btn.Activated:Connect(function()
			switchTab(meta.id)
		end))
	end

	-- Optional status toast banner
	local banner = Instance.new("TextLabel")
	banner.Name = "StatusBanner"
	banner.LayoutOrder = 3
	banner.Size = UDim2.new(1, 0, 0, 30)
	banner.BackgroundColor3 = SOFT_BLUE
	banner.Font = Enum.Font.GothamMedium
	banner.TextSize = 11
	banner.TextColor3 = Colors.IndigoDark
	banner.TextWrapped = true
	banner.Visible = false
	banner.Parent = body
	addCorner(banner, 8)
	addPadding(banner, 2, 2, 8, 8)
	statusBanner = banner

	-- Scrollable list of quests
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "QuestList"
	scroll.LayoutOrder = 4
	scroll.Size = UDim2.new(1, 0, 1, -80)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.CreamBorder
	scroll.Parent = body
	addPadding(scroll, 2, 6, 2, 6)
	questScroll = scroll

	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = scroll

	trackConn(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and isExpanded and input.KeyCode == Enum.KeyCode.Escape then
			QuestTrackerUI.close()
		end
	end))

	gui.Destroying:Connect(function()
		clearAllConnections()
		screenGui = nil
		toggleBadge = nil
		toggleSubtitle = nil
		panelFrame = nil
		chapterChip = nil
		chapterChipLabel = nil
		secretBadgeLabel = nil
		statusBanner = nil
		questScroll = nil
		table.clear(tabButtons)
		initialized = false
		isExpanded = false
		secretLoaded = false
		isFetchingSecret = false
	end)

	return gui
end

local function applyQuestPayload(payload: any): ()
	if type(payload) ~= "table" then
		return
	end
	if type(payload.dayKey) == "string" then
		dayKey = payload.dayKey
	end
	if type(payload.weekKey) == "string" then
		weekKey = payload.weekKey
	end
	if type(payload.defs) == "table" then
		local nextDefs: { Types.QuestDef } = {}
		local nextById: { [string]: Types.QuestDef } = {}
		for _, rawDef in ipairs(payload.defs) do
			if type(rawDef) == "table" and type(rawDef.id) == "string" then
				local def = rawDef :: Types.QuestDef
				table.insert(nextDefs, def)
				nextById[def.id] = def
			end
		end
		questDefs = nextDefs
		questDefById = nextById
	end
	if type(payload.states) == "table" then
		local nextStates: { [string]: Types.QuestState } = {}
		for _, def in ipairs(questDefs) do
			nextStates[def.id] = sanitizeQuestState(def, payload.states[def.id])
		end
		questStates = nextStates
	end
end

local function onQuestUpdated(payload: any): ()
	if type(payload) ~= "table" or type(payload.questId) ~= "string" then
		return
	end
	if type(payload.dayKey) == "string" then
		dayKey = payload.dayKey
	end
	if type(payload.weekKey) == "string" then
		weekKey = payload.weekKey
	end

	local def = questDefById[payload.questId]
	if def == nil then
		task.spawn(QuestTrackerUI.refresh)
		return
	end

	local prev = questStates[def.id]
	local nextState = sanitizeQuestState(def, payload.state)
	questStates[def.id] = nextState

	local justCompleted = nextState.completed and (prev == nil or not prev.completed)
	if justCompleted then
		fireSfx("quest_complete")
		showStatus(string.format('Misi selesai: "%s"!', def.title), "ok")
	end

	updateCompactPill()
	if isExpanded then
		renderQuestList()
	end
end

function QuestTrackerUI.refresh(): ()
	if remotesRef == nil or isRefreshing then
		return
	end
	isRefreshing = true

	if remotesRef.GetQuests ~= nil then
		local ok, payload = RemoteInvokeHelper.invokeWithTimeout(remotesRef.GetQuests, 10)
		if ok and screenGui ~= nil and screenGui.Parent ~= nil then
			applyQuestPayload(payload)
		end
	end

	if remotesRef.GetStoryState ~= nil then
		local ok, story = RemoteInvokeHelper.invokeWithTimeout(remotesRef.GetStoryState, 10)
		if ok and type(story) == "table" and screenGui ~= nil and screenGui.Parent ~= nil then
			storyState = story :: StoryStatePayload
		end
	end

	isRefreshing = false
	if screenGui == nil or screenGui.Parent == nil then
		return
	end

	updateCompactPill()
	if isExpanded then
		renderQuestList()
	end
end

local function onSecretMissionEvent(payload: any): ()
	if type(payload) == "table" then
		if
			type(payload.claimedCount) == "number"
			and payload.claimedCount > secretDiscoveredCount
		then
			secretDiscoveredCount = math.floor(payload.claimedCount)
		end
		if type(payload.totalCount) == "number" and payload.totalCount > 0 then
			secretTotalCount = math.floor(payload.totalCount)
		end
		updateSecretBadge()
	end
	if isExpanded then
		task.spawn(fetchSecretCount)
	else
		secretLoaded = false
	end
end

function QuestTrackerUI.open(): ()
	if screenGui == nil or screenGui.Parent == nil then
		return
	end
	isExpanded = true
	if panelFrame ~= nil then
		panelFrame.Visible = true
	end
	updateSecretBadge()
	renderQuestList()
	task.spawn(QuestTrackerUI.refresh)
	if not secretLoaded then
		task.spawn(fetchSecretCount)
	end
end

function QuestTrackerUI.close(): ()
	isExpanded = false
	if panelFrame ~= nil then
		panelFrame.Visible = false
	end
end

function QuestTrackerUI.toggle(): ()
	if isExpanded then
		QuestTrackerUI.close()
	else
		QuestTrackerUI.open()
	end
end

function QuestTrackerUI.init(remotes: any, opts: any?): ()
	if initialized and screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end
	remotesRef = remotes
	onSfxRef = if type(opts) == "table" and type(opts.onSfx) == "function" then opts.onSfx else nil

	initialized = true
	screenGui = buildGui()
	updateCompactPill()
	updateTabStyles()
	updateChapterBadge()
	updateSecretBadge()

	if type(remotes) == "table" then
		local questUpdated = remotes.QuestUpdated
		if questUpdated ~= nil and questUpdated.OnClientEvent ~= nil then
			trackConn(questUpdated.OnClientEvent:Connect(onQuestUpdated))
		end
		local secretEvt = remotes.SecretMissionEvent
		if secretEvt ~= nil and secretEvt.OnClientEvent ~= nil then
			trackConn(secretEvt.OnClientEvent:Connect(onSecretMissionEvent))
		end
		task.spawn(QuestTrackerUI.refresh)
	end
end

return QuestTrackerUI
