--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type InitOptions = {
	playSfx: ((key: string) -> ())?,
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

local GUI_NAME = "NewspaperGui"
local DISPLAY_ORDER = 27
local MIN_TOUCH = 44
local HEADER_HEIGHT = 56
local STATUS_OFFSET = 46
local INVOKE_TIMEOUT = 10

local UIv7 = SchoolPalette.UIv7
local PAPER_BG = UIv7.NewsPaperBg
local PAPER_CARD_BG = Color3.fromRGB(252, 248, 238)
local CLUE_CARD_BG = Color3.fromRGB(255, 245, 228)
local INK = UIv7.NewsInk
local INK_MUTED = Color3.fromRGB(88, 76, 62)
local BORDER = UIv7.NewsBorder
local ACCENT = UIv7.NewsAccent
local HEADER_DARK = Color3.fromRGB(48, 40, 32)
local BADGE_READ_BG = Color3.fromRGB(209, 238, 214)
local BADGE_READ_FG = Color3.fromRGB(24, 92, 46)
local CHIP_BG = Color3.fromRGB(232, 222, 200)

local CATEGORY_LABELS: { [string]: string } = table.freeze({
	berita_sekolah = "Berita Sekolah",
	kabar_dusun = "Kabar Dusun",
	cuaca_pertanian = "Cuaca & Kebun",
	kuliner_pasar = "Kuliner & Pasar",
	rahasia_petunjuk = "Petunjuk Rahasia",
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(236, 228, 210), fg = INK },
	ok = { bg = Color3.fromRGB(209, 238, 214), fg = Color3.fromRGB(20, 88, 42) },
	err = { bg = Color3.fromRGB(248, 216, 212), fg = Color3.fromRGB(132, 28, 24) },
	warn = { bg = Color3.fromRGB(250, 234, 196), fg = Color3.fromRGB(124, 68, 14) },
})

local NewspaperUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local currentEdition: Types.NewspaperEdition? = nil

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
local metaSection: Frame? = nil
local articlesSection: Frame? = nil
local connections: { RBXScriptConnection } = {}

local addCorner = CompetitionUIHelpers.addCorner
local addPadding = CompetitionUIHelpers.addPadding
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createButton = CompetitionUIHelpers.createButton
local createCard = CompetitionUIHelpers.createCard
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell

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
	local card = createCard(parent, name, bgColor, borderColor, 10, strokeThick or 1.2)
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(card, 10, 12, 10, 12)
	return card
end

local function setStatus(msg: string, kind: "info" | "ok" | "err" | "warn"): ()
	local banner = statusBanner
	local scroller = scrollFrame
	if banner == nil then
		return
	end
	if msg == "" then
		banner.Visible = false
		if scroller ~= nil then
			scroller.Position = UDim2.fromOffset(0, 0)
			scroller.Size = UDim2.fromScale(1, 1)
		end
		return
	end
	local st = STATUS_STYLES[kind]
	banner.BackgroundColor3 = st.bg
	banner.TextColor3 = st.fg
	banner.Text = msg
	banner.Visible = true
	if scroller ~= nil then
		scroller.Position = UDim2.fromOffset(0, STATUS_OFFSET)
		scroller.Size = UDim2.new(1, 0, 1, -STATUS_OFFSET)
	end
end

local function formatCategory(category: string): string
	local mapped = CATEGORY_LABELS[category]
	if mapped ~= nil then
		return mapped
	end
	local spaced = string.gsub(category, "_", " ")
	return string.upper(string.sub(spaced, 1, 1)) .. string.sub(spaced, 2)
end

local function parseArticle(raw: any): Types.NewspaperArticle?
	if type(raw) ~= "table" then
		return nil
	end
	if
		type(raw.id) ~= "string"
		or raw.id == ""
		or type(raw.headline) ~= "string"
		or type(raw.body) ~= "string"
	then
		return nil
	end
	local secretClueId: string? = if type(raw.secretClueId) == "string"
			and raw.secretClueId ~= ""
		then raw.secretClueId
		else nil
	local relatedNpcId: string? = if type(raw.relatedNpcId) == "string"
			and raw.relatedNpcId ~= ""
		then raw.relatedNpcId
		else nil
	return {
		id = raw.id,
		category = if type(raw.category) == "string" and raw.category ~= ""
			then raw.category
			else "kabar_dusun",
		headline = raw.headline,
		body = raw.body,
		relatedNpcId = relatedNpcId,
		secretClueId = secretClueId,
	}
end

local function parseEdition(raw: any): Types.NewspaperEdition?
	if type(raw) ~= "table" then
		return nil
	end
	local dayNumber = if type(raw.dayNumber) == "number"
		then math.max(1, math.floor(raw.dayNumber))
		else 1
	local articles: { Types.NewspaperArticle } = {}
	if type(raw.articles) == "table" then
		for _, entry in ipairs(raw.articles) do
			local parsed = parseArticle(entry)
			if parsed ~= nil then
				table.insert(articles, parsed)
			end
		end
	end
	return {
		dayNumber = dayNumber,
		editionTitle = if type(raw.editionTitle) == "string" and raw.editionTitle ~= ""
			then raw.editionTitle
			else string.format("Koran Dusun Cimpon — Hari %d", dayNumber),
		weatherSummary = if type(raw.weatherSummary) == "string"
			then raw.weatherSummary
			else "",
		marketNote = if type(raw.marketNote) == "string" then raw.marketNote else "",
		articles = articles,
		readToday = raw.readToday == true,
		clueClaimedToday = raw.clueClaimedToday == true,
	}
end

local function applyEdition(edition: Types.NewspaperEdition, fromBroadcast: boolean): ()
	if
		fromBroadcast
		and currentEdition ~= nil
		and edition.dayNumber == currentEdition.dayNumber
	then
		edition.readToday = currentEdition.readToday or edition.readToday
		edition.clueClaimedToday = currentEdition.clueClaimedToday or edition.clueClaimedToday
	end
	currentEdition = edition
end

local function updateHeaderTitle(): ()
	local modalShell = shell
	if modalShell == nil then
		return
	end
	if currentEdition ~= nil then
		modalShell.titleLabel.Text = string.format(
			"Koran Dusun Cimpon — Hari %d",
			currentEdition.dayNumber
		)
	else
		modalShell.titleLabel.Text = "Koran Dusun Cimpon"
	end
end

local renderAll: () -> ()
local refreshEdition: () -> ()

local function handleMarkRead(): ()
	if isBusy then
		return
	end
	local edition = currentEdition
	if edition ~= nil and edition.readToday then
		return
	end
	playSfx("button_click")

	local rf = if remotesRef ~= nil then remotesRef.GetNewspaper else nil
	if rf == nil then
		setStatus("Layanan koran dusun belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Menandai koran sebagai dibaca...", "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, true)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi koran dusun."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	local parsed = parseEdition(res.edition)
	if parsed ~= nil then
		applyEdition(parsed, false)
	end

	if res.ok == true then
		if currentEdition ~= nil then
			currentEdition.readToday = true
		end
		playSfx("paper_rustle")
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Koran hari ini sudah ditandai dibaca!"
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Gagal menandai koran. Coba lagi."
		setStatus(msg, "err")
	end
	renderAll()
end

local function handleClaimClue(article: Types.NewspaperArticle): ()
	if isBusy then
		return
	end
	local edition = currentEdition
	if edition ~= nil and edition.clueClaimedToday then
		return
	end
	playSfx("button_click")

	local rf = if remotesRef ~= nil then remotesRef.ClaimNewspaperClue else nil
	if rf == nil then
		setStatus("Layanan petunjuk koran belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Mengklaim petunjuk rahasia...", "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, article.id)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal mengklaim petunjuk koran."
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
		if currentEdition ~= nil then
			currentEdition.clueClaimedToday = true
		end
		playSfx("paper_rustle")
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Petunjuk rahasia berhasil diklaim!"
		setStatus(msg, "ok")
	else
		if res.reason == "already_claimed" and currentEdition ~= nil then
			currentEdition.clueClaimedToday = true
		end
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Petunjuk tidak dapat diklaim."
		setStatus(msg, if res.reason == "already_claimed" then "warn" else "err")
	end
	renderAll()
end

local function renderMetaStrip(): ()
	local container = metaSection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	local edition = currentEdition
	local strip = makeAutoCard(container, "MetaStrip", 1, PAPER_CARD_BG, BORDER, 1.4)
	addVList(strip, 8)

	if edition == nil then
		local loadingLbl = createLabel(
			strip,
			"Memuat edisi Koran Dusun Cimpon...",
			13,
			INK_MUTED,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		loadingLbl.LayoutOrder = 1
		loadingLbl.Size = UDim2.new(1, 0, 0, 28)
		loadingLbl.TextWrapped = true
		return
	end

	local masthead = createLabel(
		strip,
		edition.editionTitle,
		14,
		ACCENT,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	masthead.LayoutOrder = 1
	masthead.Size = UDim2.fromScale(1, 0)
	masthead.AutomaticSize = Enum.AutomaticSize.Y
	masthead.TextWrapped = true

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.LayoutOrder = 2
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = BORDER
	divider.BorderSizePixel = 0
	divider.Parent = strip

	local weatherText = if edition.weatherSummary ~= ""
		then "Cuaca: " .. edition.weatherSummary
		else "Cuaca: -"
	local weatherLbl = createLabel(
		strip,
		weatherText,
		12,
		INK,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	weatherLbl.LayoutOrder = 3
	weatherLbl.Size = UDim2.fromScale(1, 0)
	weatherLbl.AutomaticSize = Enum.AutomaticSize.Y
	weatherLbl.TextWrapped = true

	local marketText = if edition.marketNote ~= ""
		then "Pasar: " .. edition.marketNote
		else "Pasar: -"
	local marketLbl = createLabel(
		strip,
		marketText,
		12,
		INK_MUTED,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	marketLbl.LayoutOrder = 4
	marketLbl.Size = UDim2.fromScale(1, 0)
	marketLbl.AutomaticSize = Enum.AutomaticSize.Y
	marketLbl.TextWrapped = true

	if edition.readToday then
		local readBadge = Instance.new("Frame")
		readBadge.Name = "ReadBadge"
		readBadge.LayoutOrder = 5
		readBadge.Size = UDim2.new(1, 0, 0, 34)
		readBadge.BackgroundColor3 = BADGE_READ_BG
		readBadge.BorderSizePixel = 0
		readBadge.Parent = strip
		addCorner(readBadge, 8)

		local readLbl = createLabel(
			readBadge,
			"Sudah Dibaca",
			13,
			BADGE_READ_FG,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		readLbl.Size = UDim2.fromScale(1, 1)
	else
		local readBtn = createButton(strip, {
			name = "MarkReadButton",
			layoutOrder = 5,
			size = UDim2.new(1, 0, 0, MIN_TOUCH),
			bgColor = ACCENT,
			text = "Tandai Dibaca (+10 Koin)",
			textColor = PAPER_CARD_BG,
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 8,
		})
		readBtn.Active = not isBusy
		readBtn.AutoButtonColor = not isBusy
		readBtn.Activated:Connect(function()
			handleMarkRead()
		end)
	end
end

local function renderArticles(): ()
	local container = articlesSection
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 10)

	local edition = currentEdition
	if edition == nil then
		return
	end

	local heading = createLabel(
		container,
		string.format("Berita Edisi Ini (%d Artikel)", #edition.articles),
		13,
		INK,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	heading.LayoutOrder = 1
	heading.Size = UDim2.new(1, 0, 0, 20)

	if #edition.articles == 0 then
		local emptyCard = makeAutoCard(container, "EmptyCard", 2, PAPER_CARD_BG, BORDER, 1.0)
		local emptyLbl = createLabel(
			emptyCard,
			"Belum ada artikel untuk edisi hari ini.",
			13,
			INK_MUTED,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		emptyLbl.Size = UDim2.new(1, 0, 0, 32)
		emptyLbl.TextWrapped = true
		return
	end

	for idx, article in ipairs(edition.articles) do
		local hasClue = type(article.secretClueId) == "string" and article.secretClueId ~= ""
		local cardBg = if hasClue then CLUE_CARD_BG else PAPER_CARD_BG
		local cardBorder = if hasClue then ACCENT else BORDER
		local strokeW = if hasClue then 2.0 else 1.2

		local card = makeAutoCard(
			container,
			"Article_" .. article.id,
			idx + 1,
			cardBg,
			cardBorder,
			strokeW
		)
		addVList(card, 6)

		local chip = Instance.new("Frame")
		chip.Name = "CategoryChip"
		chip.LayoutOrder = 1
		chip.Size = UDim2.fromOffset(0, 22)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.BackgroundColor3 = if hasClue then ACCENT else CHIP_BG
		chip.BorderSizePixel = 0
		chip.Parent = card
		addCorner(chip, 999)
		addPadding(chip, 0, 10, 0, 10)

		local chipLbl = createLabel(
			chip,
			formatCategory(article.category),
			11,
			if hasClue then PAPER_CARD_BG else INK,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		chipLbl.Size = UDim2.fromOffset(0, 22)
		chipLbl.AutomaticSize = Enum.AutomaticSize.X

		local headlineLbl = createLabel(
			card,
			article.headline,
			15,
			INK,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		headlineLbl.LayoutOrder = 2
		headlineLbl.Size = UDim2.fromScale(1, 0)
		headlineLbl.AutomaticSize = Enum.AutomaticSize.Y
		headlineLbl.TextWrapped = true

		local bodyLbl = createLabel(
			card,
			article.body,
			13,
			INK_MUTED,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		bodyLbl.LayoutOrder = 3
		bodyLbl.Size = UDim2.fromScale(1, 0)
		bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
		bodyLbl.TextWrapped = true

		if hasClue then
			local claimed = edition.clueClaimedToday
			local btnText = if claimed
				then "Sudah Diklaim"
				else "Klaim Petunjuk (+20 Koin)"
			local btnBg = if claimed then BORDER else ACCENT
			local clueBtn = createButton(card, {
				name = "ClaimClueBtn_" .. article.id,
				layoutOrder = 4,
				size = UDim2.new(1, 0, 0, MIN_TOUCH),
				bgColor = btnBg,
				text = btnText,
				textColor = PAPER_CARD_BG,
				textSize = 13,
				font = Enum.Font.GothamBold,
				cornerRadius = 8,
			})
			local enabled = (not claimed) and (not isBusy)
			clueBtn.Active = enabled
			clueBtn.AutoButtonColor = enabled
			local articleCopy = article
			clueBtn.Activated:Connect(function()
				handleClaimClue(articleCopy)
			end)
		end
	end
end

renderAll = function(): ()
	updateHeaderTitle()
	renderMetaStrip()
	renderArticles()
end

refreshEdition = function(): ()
	if remotesRef == nil then
		return
	end
	local rf = remotesRef.GetNewspaper
	if rf == nil then
		setStatus("Layanan koran dusun belum tersedia.", "err")
		return
	end

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, false)
	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal memuat koran dusun."
		setStatus(msg, "err")
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		return
	end

	local parsed = parseEdition(res.edition)
	if parsed ~= nil then
		applyEdition(parsed, false)
	elseif res.ok == false and type(res.message) == "string" then
		setStatus(res.message, "err")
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
		title = "Koran Dusun Cimpon",
		backdropName = "NewspaperBackdrop",
		cardName = "NewspaperCard",
		headerColor1 = INK,
		headerColor2 = HEADER_DARK,
		cardColor = PAPER_BG,
		borderColor = BORDER,
		cardSize = UDim2.fromScale(0.94, 0.88),
		maxSize = Vector2.new(580, 680),
		minSize = Vector2.new(300, 280),
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 10,
		bodyPadBottom = 10,
		bodyPadLeft = 10,
	})
	shell = modalShell

	modalShell.header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	modalShell.titleLabel.Position = UDim2.fromOffset(12, 0)
	modalShell.titleLabel.Size = UDim2.new(1, -100, 1, 0)
	modalShell.titleLabel.TextSize = 15
	modalShell.titleLabel.TextColor3 = PAPER_BG
	modalShell.closeButton.Size = UDim2.fromOffset(78, MIN_TOUCH)
	modalShell.closeButton.Position = UDim2.new(1, -8, 0.5, 0)
	modalShell.closeButton.BackgroundColor3 = PAPER_BG
	modalShell.closeButton.TextColor3 = INK
	modalShell.body.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	modalShell.body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT)

	local banner = createLabel(
		modalShell.body,
		"",
		12,
		INK,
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
	scroller.Name = "NewspaperScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, 0)
	scroller.Size = UDim2.fromScale(1, 1)
	scroller.ScrollBarThickness = 5
	scroller.ScrollBarImageColor3 = BORDER
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addPadding(scroller, 2, 6, 12, 2)
	addVList(scroller, 12)
	scrollFrame = scroller

	local meta = Instance.new("Frame")
	meta.Name = "MetaSection"
	meta.LayoutOrder = 1
	meta.Size = UDim2.fromScale(1, 0)
	meta.AutomaticSize = Enum.AutomaticSize.Y
	meta.BackgroundTransparency = 1
	meta.Parent = scroller
	metaSection = meta

	local articles = Instance.new("Frame")
	articles.Name = "ArticlesSection"
	articles.LayoutOrder = 2
	articles.Size = UDim2.fromScale(1, 0)
	articles.AutomaticSize = Enum.AutomaticSize.Y
	articles.BackgroundTransparency = 1
	articles.Parent = scroller
	articlesSection = articles

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			NewspaperUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				NewspaperUI.close()
			end
		end)
	)

	if remotesRef ~= nil and remotesRef.NewspaperUpdated ~= nil then
		local ev = remotesRef.NewspaperUpdated
		if typeof(ev) == "Instance" and ev:IsA("RemoteEvent") then
			table.insert(
				connections,
				ev.OnClientEvent:Connect(function(payload: any)
					local parsed = parseEdition(payload)
					if parsed ~= nil then
						applyEdition(parsed, true)
						if panelOpen then
							renderAll()
						end
					end
				end)
			)
		end
	end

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
		metaSection = nil
		articlesSection = nil
		panelOpen = false
		initialized = false
	end)
end

function NewspaperUI.init(remotes: any, opts: InitOptions?): ()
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

function NewspaperUI.open(): ()
	if not initialized then
		return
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
	playSfx("paper_rustle")
	renderAll()
	task.spawn(refreshEdition)
end

function NewspaperUI.close(): ()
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
	playSfx("button_click")
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function NewspaperUI.isOpen(): boolean
	return panelOpen
end

return NewspaperUI
