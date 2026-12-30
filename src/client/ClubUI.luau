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

type LeaderboardSnapshot = {
	clubTotals: { [string]: number },
	entries: { Types.ClubRankEntry },
	weekId: string,
}

local GUI_NAME = "ClubUIGui"
local DISPLAY_ORDER = 25
local MIN_TOUCH = 44
local INVOKE_TIMEOUT = 10

local Colors = CompetitionUIHelpers.Colors
local UIv5 = SchoolPalette.UIv5
local addCorner = CompetitionUIHelpers.addCorner
local addStroke = CompetitionUIHelpers.addStroke
local addPadding = CompetitionUIHelpers.addPadding
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createCard = CompetitionUIHelpers.createCard
local createButton = CompetitionUIHelpers.createButton
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell
local createProgressBar = CompetitionUIHelpers.createProgressBar
local setProgressBar = CompetitionUIHelpers.setProgressBar

local CLUB_COLORS: { [string]: Color3 } = table.freeze({
	pramuka = UIv5.ClubPramuka,
	sains_mipa = UIv5.ClubSains,
	seni_karawitan = UIv5.ClubSeni,
	olahraga = UIv5.ClubOlahraga,
})

local RANK_LABELS: { [string]: string } = table.freeze({
	anggota = "Anggota",
	pengurus = "Pengurus",
	kapten = "Kapten",
})

local PIN_LABELS: { [string]: string } = table.freeze({
	pin_pramuka = "Pin Pramuka",
	pin_sains_mipa = "Pin Sains",
	pin_seni_karawitan = "Pin Karawitan",
	pin_olahraga = "Pin Olahraga",
	pin_kapten_pramuka = "Kapten Pramuka",
	pin_kapten_sains_mipa = "Kapten Sains",
	pin_kapten_seni_karawitan = "Kapten Karawitan",
	pin_kapten_olahraga = "Kapten Olahraga",
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(224, 231, 255), fg = Color3.fromRGB(49, 46, 129) },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local CLUB_DEFS: { Types.ClubDef } = Config.CLUB_CONFIG.clubs
local CLUB_BY_ID: { [string]: Types.ClubDef } = {}
for _, def in ipairs(CLUB_DEFS) do
	CLUB_BY_ID[def.id] = def
end

local ClubUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil
local highlightedClubId: string? = nil
local cooldownUntilClock = 0

local clubState: Types.ClubState = {
	clubId = nil,
	joinedAt = 0,
	lastSwitchAt = 0,
	totalPoints = 0,
	weeklyPoints = 0,
	rank = "anggota",
	unlockedPins = {},
}

local leaderboardData: LeaderboardSnapshot = {
	clubTotals = {},
	entries = {},
	weekId = "",
}

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
local profileSection: Frame? = nil
local clubsSection: Frame? = nil
local leaderboardSection: Frame? = nil
local connections: { RBXScriptConnection } = {}

local function playSfx(key: string): ()
	if sfxHook ~= nil then
		pcall(sfxHook, key)
	end
end

local function clubColor(clubId: string?): Color3
	if clubId ~= nil and CLUB_COLORS[clubId] ~= nil then
		return CLUB_COLORS[clubId]
	end
	return Colors.PrimaryIndigo
end

local function clubShortName(clubId: string?): string
	if clubId ~= nil and CLUB_BY_ID[clubId] ~= nil then
		return CLUB_BY_ID[clubId].shortLabel
	end
	return "Belum Ada"
end

local function clubFullName(clubId: string?): string
	if clubId ~= nil and CLUB_BY_ID[clubId] ~= nil then
		return CLUB_BY_ID[clubId].name
	end
	return "Belum bergabung klub"
end

local function formatPinLabel(pinId: string): string
	if PIN_LABELS[pinId] ~= nil then
		return PIN_LABELS[pinId]
	end
	local cleaned = string.gsub(pinId, "^pin_", "")
	cleaned = string.gsub(cleaned, "_", " ")
	return cleaned
end

local function formatRankLabel(rankId: string?): string
	if rankId ~= nil and RANK_LABELS[rankId] ~= nil then
		return RANK_LABELS[rankId]
	end
	return "Anggota"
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

local function normalizeState(raw: any): Types.ClubState?
	if type(raw) ~= "table" then
		return nil
	end
	local cid: Types.ClubId? = nil
	if type(raw.clubId) == "string" and CLUB_BY_ID[raw.clubId] ~= nil then
		cid = raw.clubId :: Types.ClubId
	end
	local rank: Types.ClubRankId = "anggota"
	if raw.rank == "pengurus" or raw.rank == "kapten" or raw.rank == "anggota" then
		rank = raw.rank
	end
	local pins: { string } = {}
	if type(raw.unlockedPins) == "table" then
		for _, p in ipairs(raw.unlockedPins) do
			if type(p) == "string" and p ~= "" then
				table.insert(pins, p)
			end
		end
	end
	return {
		clubId = cid,
		joinedAt = if type(raw.joinedAt) == "number" then raw.joinedAt else 0,
		lastSwitchAt = if type(raw.lastSwitchAt) == "number" then raw.lastSwitchAt else 0,
		totalPoints = if type(raw.totalPoints) == "number" then raw.totalPoints else 0,
		weeklyPoints = if type(raw.weeklyPoints) == "number" then raw.weeklyPoints else 0,
		rank = rank,
		unlockedPins = pins,
	}
end

local function normalizeLeaderboard(raw: any): LeaderboardSnapshot?
	if type(raw) ~= "table" then
		return nil
	end
	if type(raw.clubTotals) ~= "table" and type(raw.entries) ~= "table" then
		return nil
	end
	local totals: { [string]: number } = {}
	if type(raw.clubTotals) == "table" then
		for k, v in pairs(raw.clubTotals) do
			if type(k) == "string" and type(v) == "number" then
				totals[k] = math.max(0, math.floor(v))
			end
		end
	end
	local entries: { Types.ClubRankEntry } = {}
	if type(raw.entries) == "table" then
		for _, item in ipairs(raw.entries) do
			if type(item) == "table" and type(item.displayName) == "string" then
				local cid: Types.ClubId = "pramuka"
				if type(item.clubId) == "string" and CLUB_BY_ID[item.clubId] ~= nil then
					cid = item.clubId :: Types.ClubId
				end
				table.insert(entries, {
					rank = if type(item.rank) == "number" then item.rank else #entries + 1,
					userId = if type(item.userId) == "number" then item.userId else 0,
					displayName = item.displayName,
					clubId = cid,
					points = if type(item.points) == "number" then item.points else 0,
					weekId = if type(item.weekId) == "string" then item.weekId else "",
				})
			end
		end
	end
	return {
		clubTotals = totals,
		entries = entries,
		weekId = if type(raw.weekId) == "string" then raw.weekId else "",
	}
end

local renderAll: () -> ()
local refreshData: () -> ()

local function handleJoinClub(targetClubId: Types.ClubId): ()
	if isBusy then
		return
	end
	if clubState.clubId == targetClubId then
		return
	end
	playSfx("click")

	local nowClock = os.clock()
	if clubState.clubId ~= nil and nowClock < cooldownUntilClock then
		local remain = math.ceil(cooldownUntilClock - nowClock)
		setStatus(string.format("Tunggu %d detik sebelum pindah klub.", remain), "warn")
		return
	end

	local rf = if remotesRef ~= nil then remotesRef.ClubJoin else nil
	if rf == nil then
		setStatus("Layanan klub belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Menyimpan pilihan klub...", "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, targetClubId)
	isBusy = false

	if not ok then
		local errMsg = if res == "timeout"
			then "Koneksi ke server melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi server klub."
		setStatus(errMsg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	local updated = normalizeState(res.state)
	if updated ~= nil then
		clubState = updated
	end

	if res.ok == true then
		cooldownUntilClock = os.clock() + Config.CLUB_CONFIG.switchCooldownSec
		local msg = if type(res.message) == "string"
			then res.message
			else "Berhasil bergabung ke " .. clubFullName(targetClubId) .. "!"
		if type(res.unlockedPin) == "string" and res.unlockedPin ~= "" then
			msg = msg .. " Pin baru terbuka: " .. formatPinLabel(res.unlockedPin) .. "."
		end
		playSfx("correct")
		setStatus(msg, "ok")
		renderAll()
		task.spawn(refreshData)
		return
	end

	if res.reason == "cooldown" then
		local rem = if type(res.cooldownRemaining) == "number"
			then math.max(1, math.ceil(res.cooldownRemaining))
			else Config.CLUB_CONFIG.switchCooldownSec
		cooldownUntilClock = os.clock() + rem
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Tunggu %d detik sebelum pindah klub.", rem)
		playSfx("wrong")
		setStatus(msg, "warn")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Tidak dapat bergabung ke klub saat ini."
		playSfx("wrong")
		setStatus(msg, "err")
	end
	renderAll()
end

local function renderProfileSection(): ()
	local container = profileSection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	local accent = clubColor(clubState.clubId)
	local card = makeAutoCard(container, "ProfileCard", 1, Colors.White, accent, 1.8)
	addVList(card, 8)

	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, 26)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local clubTitle = createLabel(
		topRow,
		clubFullName(clubState.clubId),
		16,
		if clubState.clubId ~= nil then accent else Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	clubTitle.Size = UDim2.fromScale(0.68, 1)
	clubTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local rankBadge = Instance.new("Frame")
	rankBadge.AnchorPoint = Vector2.new(1, 0.5)
	rankBadge.Position = UDim2.fromScale(1, 0.5)
	rankBadge.Size = UDim2.new(0.30, 0, 0, 24)
	rankBadge.BackgroundColor3 = accent
	rankBadge.BorderSizePixel = 0
	rankBadge.Parent = topRow
	addCorner(rankBadge, 999)

	local rankLbl = createLabel(
		rankBadge,
		formatRankLabel(clubState.rank),
		12,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	rankLbl.Size = UDim2.fromScale(1, 1)

	local statsRow = Instance.new("Frame")
	statsRow.LayoutOrder = 2
	statsRow.Size = UDim2.new(1, 0, 0, 44)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = card

	local totalBox = createCard(
		statsRow,
		"TotalPointsBox",
		Colors.SoftSurface,
		Colors.SoftBorder,
		8,
		1
	)
	totalBox.Size = UDim2.new(0.485, 0, 1, 0)
	local totalLbl = createLabel(
		totalBox,
		string.format("Poin Total\n%d", clubState.totalPoints),
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	totalLbl.Size = UDim2.fromScale(1, 1)

	local weeklyBox = createCard(
		statsRow,
		"WeeklyPointsBox",
		Colors.SoftSurface,
		Colors.SoftBorder,
		8,
		1
	)
	weeklyBox.AnchorPoint = Vector2.new(1, 0)
	weeklyBox.Position = UDim2.fromScale(1, 0)
	weeklyBox.Size = UDim2.new(0.485, 0, 1, 0)
	local weeklyLbl = createLabel(
		weeklyBox,
		string.format("Poin Minggu Ini\n%d", clubState.weeklyPoints),
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	weeklyLbl.Size = UDim2.fromScale(1, 1)

	local ranksCfg = Config.CLUB_CONFIG.ranks
	local targetPts = if clubState.totalPoints < ranksCfg.pengurusPoints
		then ranksCfg.pengurusPoints
		else ranksCfg.kaptenPoints
	local nextTitle = if clubState.totalPoints < ranksCfg.pengurusPoints
		then "Menuju Pengurus"
		elseif clubState.totalPoints < ranksCfg.kaptenPoints then "Menuju Kapten"
		else "Pangkat Tertinggi: Kapten"

	local progLbl = createLabel(
		card,
		string.format("%s (%d / %d poin)", nextTitle, clubState.totalPoints, targetPts),
		11,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	progLbl.LayoutOrder = 3
	progLbl.Size = UDim2.new(1, 0, 0, 16)

	local bar = createProgressBar(
		card,
		"RankProgressBar",
		UDim2.new(1, 0, 0, 10),
		nil,
		Colors.SoftSurface,
		accent,
		6,
		if targetPts > 0 then clubState.totalPoints / targetPts else 1
	)
	bar.track.LayoutOrder = 4

	local pinHeader = createLabel(
		card,
		"Pin Terbuka",
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	pinHeader.LayoutOrder = 5
	pinHeader.Size = UDim2.new(1, 0, 0, 16)

	local pinWrap = Instance.new("Frame")
	pinWrap.LayoutOrder = 6
	pinWrap.Size = UDim2.fromScale(1, 0)
	pinWrap.AutomaticSize = Enum.AutomaticSize.Y
	pinWrap.BackgroundTransparency = 1
	pinWrap.Parent = card

	if #clubState.unlockedPins == 0 then
		local emptyPin = createLabel(
			pinWrap,
			"Belum ada pin. Gabung klub untuk membuka pin pertama!",
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		emptyPin.Size = UDim2.fromScale(1, 0)
		emptyPin.AutomaticSize = Enum.AutomaticSize.Y
		emptyPin.TextWrapped = true
	else
		local wrapLayout = Instance.new("UIListLayout")
		wrapLayout.FillDirection = Enum.FillDirection.Horizontal
		wrapLayout.Wraps = true
		wrapLayout.SortOrder = Enum.SortOrder.LayoutOrder
		wrapLayout.Padding = UDim.new(0, 6)
		wrapLayout.Parent = pinWrap

		for idx, pinId in ipairs(clubState.unlockedPins) do
			local chip = Instance.new("Frame")
			chip.LayoutOrder = idx
			chip.Size = UDim2.fromOffset(0, 24)
			chip.AutomaticSize = Enum.AutomaticSize.X
			chip.BackgroundColor3 = UIv5.SecretBg
			chip.BorderSizePixel = 0
			chip.Parent = pinWrap
			addCorner(chip, 999)
			addStroke(chip, UIv5.SecretBorder, 1)
			addPadding(chip, 2, 10, 2, 10)

			local lbl = createLabel(
				chip,
				formatPinLabel(pinId),
				11,
				UIv5.SecretText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			lbl.Size = UDim2.fromOffset(0, 20)
			lbl.AutomaticSize = Enum.AutomaticSize.X
		end
	end
end

local function renderClubsSection(): ()
	local container = clubsSection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	addVList(container, 8)

	local header = createLabel(
		container,
		"Pilih Klub & Ekskul",
		15,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	header.LayoutOrder = 1
	header.Size = UDim2.new(1, 0, 0, 22)

	for idx, def in ipairs(CLUB_DEFS) do
		local color = clubColor(def.id)
		local isMember = clubState.clubId == def.id
		local isHighlighted = highlightedClubId == def.id
		local strokeThick = if isMember or isHighlighted then 2.2 else 1.2
		local bgColor = if isHighlighted and not isMember
			then Color3.fromRGB(255, 251, 235)
			else Colors.White

		local card = makeAutoCard(
			container,
			"ClubCard_" .. def.id,
			idx + 1,
			bgColor,
			color,
			strokeThick
		)

		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(0, 6, 1, 20)
		strip.Position = UDim2.new(0, -12, 0, -10)
		strip.BackgroundColor3 = color
		strip.BorderSizePixel = 0
		strip.Parent = card
		addCorner(strip, 3)

		local infoCol = Instance.new("Frame")
		infoCol.Position = UDim2.fromOffset(2, 0)
		infoCol.Size = UDim2.new(1, -104, 0, 0)
		infoCol.AutomaticSize = Enum.AutomaticSize.Y
		infoCol.BackgroundTransparency = 1
		infoCol.Parent = card
		addVList(infoCol, 3)

		local nameLbl = createLabel(
			infoCol,
			def.name,
			14,
			color,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameLbl.LayoutOrder = 1
		nameLbl.Size = UDim2.new(1, 0, 0, 18)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local descLbl = createLabel(
			infoCol,
			def.description,
			12,
			Colors.SlateText,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		descLbl.LayoutOrder = 2
		descLbl.Size = UDim2.fromScale(1, 0)
		descLbl.AutomaticSize = Enum.AutomaticSize.Y
		descLbl.TextWrapped = true

		local tagText = if isMember
			then "Klub kamu saat ini"
			elseif isHighlighted then "Direkomendasikan"
			else "Pin: " .. formatPinLabel(def.pinId)
		local tagLbl = createLabel(
			infoCol,
			tagText,
			11,
			if isMember then color else Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		tagLbl.LayoutOrder = 3
		tagLbl.Size = UDim2.new(1, 0, 0, 16)

		local btnText = if isMember
			then "Aktif"
			elseif clubState.clubId == nil then "Gabung"
			else "Pindah"
		local btnBg = if isMember then Colors.SoftBorder else color
		local btnFg = if isMember then Colors.SlateMuted else Colors.White

		local actionBtn = createButton(card, {
			name = "JoinBtn_" .. def.id,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.fromScale(1, 0.5),
			size = UDim2.fromOffset(90, MIN_TOUCH),
			bgColor = btnBg,
			text = btnText,
			textColor = btnFg,
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 10,
		})
		actionBtn.AutoButtonColor = not isMember and not isBusy
		actionBtn.Active = not isMember and not isBusy
		if not isMember then
			local targetId = def.id
			actionBtn.Activated:Connect(function()
				handleJoinClub(targetId)
			end)
		end
	end
end

local function renderLeaderboardSection(): ()
	local container = leaderboardSection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	local card = makeAutoCard(
		container,
		"LeaderboardCard",
		1,
		Colors.White,
		Colors.CreamCardBorder,
		1.2
	)
	addVList(card, 8)

	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local titleStr = if leaderboardData.weekId ~= ""
		then "Peringkat Mingguan (" .. leaderboardData.weekId .. ")"
		else "Peringkat Mingguan"
	local titleLbl = createLabel(
		topRow,
		titleStr,
		14,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLbl.Size = UDim2.new(1, -92, 1, 0)
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local refreshBtn = createButton(topRow, {
		name = "RefreshLeaderboardBtn",
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.fromScale(1, 0.5),
		size = UDim2.fromOffset(84, MIN_TOUCH),
		bgColor = Colors.PrimaryTeal,
		text = "Muat Ulang",
		textColor = Colors.White,
		textSize = 12,
		cornerRadius = 8,
	})
	refreshBtn.Activated:Connect(function()
		if isBusy then
			return
		end
		playSfx("click")
		task.spawn(refreshData)
	end)

	local maxTotal = 1
	for _, def in ipairs(CLUB_DEFS) do
		local pts = leaderboardData.clubTotals[def.id] or 0
		if pts > maxTotal then
			maxTotal = pts
		end
	end

	local aggHeader = createLabel(
		card,
		"Total Poin Klub",
		12,
		Colors.SlateMuted,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	aggHeader.LayoutOrder = 2
	aggHeader.Size = UDim2.new(1, 0, 0, 16)

	for idx, def in ipairs(CLUB_DEFS) do
		local pts = leaderboardData.clubTotals[def.id] or 0
		local color = clubColor(def.id)

		local row = Instance.new("Frame")
		row.LayoutOrder = 2 + idx
		row.Size = UDim2.new(1, 0, 0, 24)
		row.BackgroundTransparency = 1
		row.Parent = card

		local nameLbl = createLabel(
			row,
			def.shortLabel,
			12,
			color,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameLbl.Size = UDim2.new(0, 88, 1, 0)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local bar = createProgressBar(
			row,
			"ClubTotalBar_" .. def.id,
			UDim2.new(1, -148, 0, 12),
			UDim2.new(0, 92, 0.5, -6),
			Colors.SoftSurface,
			color,
			6,
			pts / maxTotal
		)
		setProgressBar(bar, pts / maxTotal, color)

		local ptsLbl = createLabel(
			row,
			tostring(pts),
			12,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		ptsLbl.AnchorPoint = Vector2.new(1, 0)
		ptsLbl.Position = UDim2.fromScale(1, 0)
		ptsLbl.Size = UDim2.new(0, 50, 1, 0)
	end

	local listHeader = createLabel(
		card,
		"Top 10 Siswa Minggu Ini",
		12,
		Colors.SlateMuted,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	listHeader.LayoutOrder = 10
	listHeader.Size = UDim2.new(1, 0, 0, 18)

	if #leaderboardData.entries == 0 then
		local emptyLbl = createLabel(
			card,
			"Belum ada data peringkat minggu ini.",
			12,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		emptyLbl.LayoutOrder = 11
		emptyLbl.Size = UDim2.new(1, 0, 0, 32)
		return
	end

	local localPlayer = Players.LocalPlayer
	local localUserId = if localPlayer ~= nil then localPlayer.UserId else -1

	for idx, entry in ipairs(leaderboardData.entries) do
		if idx > 10 then
			break
		end
		local isSelf = entry.userId == localUserId
		local rowBg = if isSelf then Colors.SoftSelected else Colors.SoftSurface
		local row = createCard(card, "RankRow_" .. tostring(idx), rowBg, nil, 8)
		row.LayoutOrder = 10 + idx
		row.Size = UDim2.new(1, 0, 0, 32)

		local rankLbl = createLabel(
			row,
			"#" .. tostring(entry.rank),
			12,
			if entry.rank <= 3 then Colors.GoldTrophy else Colors.SlateMuted,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		rankLbl.Size = UDim2.new(0, 32, 1, 0)

		local nameLbl = createLabel(
			row,
			entry.displayName,
			12,
			Colors.SlateText,
			if isSelf then Enum.Font.GothamBold else Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		nameLbl.Position = UDim2.fromOffset(34, 0)
		nameLbl.Size = UDim2.new(1, -172, 1, 0)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -54, 0.5, 0)
		badge.Size = UDim2.fromOffset(78, 20)
		badge.BackgroundColor3 = clubColor(entry.clubId)
		badge.BorderSizePixel = 0
		badge.Parent = row
		addCorner(badge, 999)

		local badgeLbl = createLabel(
			badge,
			clubShortName(entry.clubId),
			10,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		badgeLbl.Size = UDim2.fromScale(1, 1)

		local ptsLbl = createLabel(
			row,
			tostring(entry.points),
			12,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		ptsLbl.AnchorPoint = Vector2.new(1, 0)
		ptsLbl.Position = UDim2.new(1, -8, 0, 0)
		ptsLbl.Size = UDim2.new(0, 42, 1, 0)
	end
end

renderAll = function(): ()
	renderProfileSection()
	renderClubsSection()
	renderLeaderboardSection()
end

refreshData = function(): ()
	if remotesRef == nil then
		return
	end
	local stateRf = remotesRef.ClubGetState
	local lbRf = remotesRef.ClubGetLeaderboard

	if stateRf ~= nil then
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(stateRf, INVOKE_TIMEOUT)
		if ok then
			local parsed = normalizeState(res)
			if parsed ~= nil then
				clubState = parsed
				if parsed.clubId ~= nil and parsed.lastSwitchAt > 0 then
					local rem = Config.CLUB_CONFIG.switchCooldownSec
						- (os.time() - parsed.lastSwitchAt)
					if rem > 0 then
						cooldownUntilClock = os.clock() + rem
					end
				end
			end
		end
	end

	if lbRf ~= nil then
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(lbRf, INVOKE_TIMEOUT)
		if ok then
			local parsed = normalizeLeaderboard(res)
			if parsed ~= nil then
				leaderboardData = parsed
			end
		end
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
		title = "Klub & Ekskul Sekolah",
		backdropName = "ClubBackdrop",
		cardName = "ClubCard",
		headerColor1 = UIv5.ClubPramuka,
		headerColor2 = Colors.PrimaryIndigoDark,
		cardSize = UDim2.fromScale(0.94, 0.88),
		maxSize = Vector2.new(580, 660),
		minSize = Vector2.new(300, 300),
		headerHeightScale = 0.10,
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 10,
		bodyPadBottom = 10,
		bodyPadLeft = 10,
	})
	shell = modalShell

	-- Enforce >= 44px touch target on close button across all viewports.
	modalShell.closeButton.Size = UDim2.fromOffset(78, MIN_TOUCH)
	local headerConstraint = Instance.new("UISizeConstraint")
	headerConstraint.MinSize = Vector2.new(0, 56)
	headerConstraint.Parent = modalShell.header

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
	banner.Size = UDim2.new(1, 0, 0, 34)
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 4, 8, 4, 8)
	statusBanner = banner

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "ClubScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Size = UDim2.new(1, 0, 1, -42)
	scroller.Position = UDim2.fromOffset(0, 42)
	scroller.ScrollBarThickness = 5
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addPadding(scroller, 2, 6, 12, 2)
	addVList(scroller, 12)
	scrollFrame = scroller

	local prof = Instance.new("Frame")
	prof.Name = "ProfileSection"
	prof.LayoutOrder = 1
	prof.Size = UDim2.fromScale(1, 0)
	prof.AutomaticSize = Enum.AutomaticSize.Y
	prof.BackgroundTransparency = 1
	prof.Parent = scroller
	profileSection = prof

	local clubs = Instance.new("Frame")
	clubs.Name = "ClubsSection"
	clubs.LayoutOrder = 2
	clubs.Size = UDim2.fromScale(1, 0)
	clubs.AutomaticSize = Enum.AutomaticSize.Y
	clubs.BackgroundTransparency = 1
	clubs.Parent = scroller
	clubsSection = clubs

	local lb = Instance.new("Frame")
	lb.Name = "LeaderboardSection"
	lb.LayoutOrder = 3
	lb.Size = UDim2.fromScale(1, 0)
	lb.AutomaticSize = Enum.AutomaticSize.Y
	lb.BackgroundTransparency = 1
	lb.Parent = scroller
	leaderboardSection = lb

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			ClubUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				ClubUI.close()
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
		panelOpen = false
		initialized = false
	end)
end

function ClubUI.init(remotes: any, opts: InitOptions?): ()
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

function ClubUI.open(highlightClubId: string?): ()
	if not initialized then
		return
	end
	highlightedClubId = if type(highlightClubId) == "string" and CLUB_BY_ID[highlightClubId] ~= nil
		then highlightClubId
		else nil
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
	playSfx("open")
	renderAll()
	task.spawn(refreshData)
end

function ClubUI.close(): ()
	if not panelOpen then
		return
	end
	panelOpen = false
	highlightedClubId = nil
	local gui = screenGui
	local modalShell = shell
	if modalShell ~= nil then
		modalShell.backdrop.Visible = false
	end
	if gui ~= nil then
		gui.Enabled = false
	end
	playSfx("close")
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function ClubUI.toggle(): ()
	if panelOpen then
		ClubUI.close()
	else
		ClubUI.open()
	end
end

function ClubUI.isOpen(): boolean
	return panelOpen
end

return ClubUI
