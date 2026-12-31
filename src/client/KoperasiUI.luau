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

local GUI_NAME = "KoperasiUIGui"
local DISPLAY_ORDER = 25
local MIN_TOUCH = 44
local HEADER_HEIGHT = 56
local INVOKE_TIMEOUT = 10

local Colors = CompetitionUIHelpers.Colors
local UIv6 = SchoolPalette.UIv6
local addCorner = CompetitionUIHelpers.addCorner
local addPadding = CompetitionUIHelpers.addPadding
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createCard = CompetitionUIHelpers.createCard
local createButton = CompetitionUIHelpers.createButton
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell

local CATEGORY_LABELS: { [string]: string } = table.freeze({
	tulis = "Alat Tulis",
	ukur = "Alat Ukur",
	buku = "Buku",
	wadah = "Wadah",
	koleksi = "Koleksi",
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(204, 251, 241), fg = Color3.fromRGB(17, 94, 89) },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local KoperasiUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local catalogItems: { Types.KoperasiItemDef } = table.clone(Config.KOPERASI_CONFIG.items)
local koperasiState: Types.KoperasiState = {
	ownedIds = {},
	equippedId = nil,
	xpBonus = 0,
	coinBonus = 0,
}
local currentCoins: number? = nil

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
local summarySection: Frame? = nil
local catalogSection: Frame? = nil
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

local function formatBonusText(xpBonus: number, coinBonus: number): string
	local parts: { string } = {}
	if xpBonus > 0 then
		table.insert(parts, string.format("+%d%% XP", math.floor(xpBonus * 100 + 0.5)))
	end
	if coinBonus > 0 then
		table.insert(parts, string.format("+%d%% Koin", math.floor(coinBonus * 100 + 0.5)))
	end
	if #parts == 0 then
		return "Tanpa bonus"
	end
	return table.concat(parts, " • ")
end

local function formatCategory(category: string): string
	return CATEGORY_LABELS[category] or category
end

local function buildOwnedSet(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	for _, id in ipairs(koperasiState.ownedIds) do
		set[id] = true
	end
	return set
end

local function findItemName(itemId: string?): string?
	if itemId == nil then
		return nil
	end
	for _, item in ipairs(catalogItems) do
		if item.id == itemId then
			return item.name
		end
	end
	return nil
end

local function applyState(raw: any): boolean
	if type(raw) ~= "table" then
		return false
	end
	local owned: { string } = {}
	if type(raw.ownedIds) == "table" then
		for _, id in ipairs(raw.ownedIds) do
			if type(id) == "string" and id ~= "" then
				table.insert(owned, id)
			end
		end
	end
	koperasiState = {
		ownedIds = owned,
		equippedId = if type(raw.equippedId) == "string" and raw.equippedId ~= ""
			then raw.equippedId
			else nil,
		xpBonus = if type(raw.xpBonus) == "number" then raw.xpBonus else 0,
		coinBonus = if type(raw.coinBonus) == "number" then raw.coinBonus else 0,
	}
	return true
end

local function applyEconomy(raw: any): ()
	if type(raw) == "table" and type(raw.coins) == "number" then
		currentCoins = math.max(0, math.floor(raw.coins))
	end
end

local function applyItems(raw: any): ()
	if type(raw) ~= "table" then
		return
	end
	local parsed: { Types.KoperasiItemDef } = {}
	for _, entry in ipairs(raw) do
		if
			type(entry) == "table"
			and type(entry.id) == "string"
			and type(entry.name) == "string"
			and type(entry.coinPrice) == "number"
		then
			table.insert(parsed, {
				id = entry.id,
				name = entry.name,
				coinPrice = math.max(0, math.floor(entry.coinPrice)),
				xpBonus = if type(entry.xpBonus) == "number" then entry.xpBonus else 0,
				coinBonus = if type(entry.coinBonus) == "number" then entry.coinBonus else 0,
				category = if type(entry.category) == "string" then entry.category else "tulis",
			})
		end
	end
	if #parsed > 0 then
		catalogItems = parsed
	end
end

local renderAll: () -> ()
local refreshData: () -> ()

local function handleBuy(item: Types.KoperasiItemDef): ()
	if isBusy then
		return
	end
	playSfx("click")

	local rf = if remotesRef ~= nil then remotesRef.KoperasiBuy else nil
	if rf == nil then
		setStatus("Layanan koperasi belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus(string.format("Membeli %s...", item.name), "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, item.id)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi koperasi."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	applyState(res.state)
	applyEconomy(res.economy)

	if res.ok == true then
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Berhasil membeli %s!", item.name)
		if res.badgeAwarded == true then
			msg = msg .. " Lencana Kolektor Koperasi terbuka!"
		end
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Pembelian gagal. Coba lagi."
		setStatus(msg, if res.reason == "insufficient_coins" then "warn" else "err")
	end
	renderAll()
end

local function handleEquip(itemId: string?): ()
	if isBusy then
		return
	end
	playSfx("click")

	local rf = if remotesRef ~= nil then remotesRef.KoperasiEquip else nil
	if rf == nil then
		setStatus("Layanan koperasi belum tersedia.", "err")
		return
	end

	isBusy = true
	local actionMsg = if itemId ~= nil then "Memakai alat tulis..." else "Melepas alat tulis..."
	setStatus(actionMsg, "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, itemId)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi koperasi."
		setStatus(msg, "err")
		renderAll()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderAll()
		return
	end

	applyState(res.state)

	if res.ok == true then
		local msg = if type(res.message) == "string"
			then res.message
			else "Status alat tulis diperbarui!"
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Gagal memperbarui alat tulis."
		setStatus(msg, "err")
	end
	renderAll()
end

local function renderSummary(): ()
	local container = summarySection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	local card = makeAutoCard(container, "SummaryCard", 1, Colors.White, UIv6.KoperasiTeal, 1.5)
	addVList(card, 6)

	local topRow = Instance.new("Frame")
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, 26)
	topRow.BackgroundTransparency = 1
	topRow.Parent = card

	local coinText = if currentCoins ~= nil
		then string.format("Koin: %d", currentCoins)
		else "Koin: -"
	local coinChip = Instance.new("Frame")
	coinChip.Size = UDim2.fromOffset(0, 24)
	coinChip.AutomaticSize = Enum.AutomaticSize.X
	coinChip.BackgroundColor3 = UIv6.KoperasiGold
	coinChip.BorderSizePixel = 0
	coinChip.Parent = topRow
	addCorner(coinChip, 999)
	addPadding(coinChip, 0, 10, 0, 10)

	local coinLbl = createLabel(
		coinChip,
		coinText,
		12,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	coinLbl.Size = UDim2.fromOffset(0, 24)
	coinLbl.AutomaticSize = Enum.AutomaticSize.X

	local ownedLbl = createLabel(
		topRow,
		string.format("Koleksi: %d/%d", #koperasiState.ownedIds, #catalogItems),
		12,
		UIv6.KoperasiTeal,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	ownedLbl.AnchorPoint = Vector2.new(1, 0)
	ownedLbl.Position = UDim2.fromScale(1, 0)
	ownedLbl.Size = UDim2.fromScale(0.45, 1)

	local equippedName = findItemName(koperasiState.equippedId) or "Belum ada"
	local equippedLbl = createLabel(
		card,
		"Dipakai: " .. equippedName,
		13,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	equippedLbl.LayoutOrder = 2
	equippedLbl.Size = UDim2.fromScale(1, 0)
	equippedLbl.AutomaticSize = Enum.AutomaticSize.Y
	equippedLbl.TextWrapped = true

	local bonusText = formatBonusText(koperasiState.xpBonus, koperasiState.coinBonus)
	local bonusLbl = createLabel(
		card,
		"Bonus belajar aktif: " .. bonusText,
		12,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	bonusLbl.LayoutOrder = 3
	bonusLbl.Size = UDim2.fromScale(1, 0)
	bonusLbl.AutomaticSize = Enum.AutomaticSize.Y
	bonusLbl.TextWrapped = true
end

local function renderCatalog(): ()
	local container = catalogSection
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 8)

	local header = createLabel(
		container,
		"Katalog Alat Tulis (Khusus Koin)",
		14,
		UIv6.KoperasiTeal,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	header.LayoutOrder = 1
	header.Size = UDim2.new(1, 0, 0, 22)

	local ownedSet = buildOwnedSet()

	for idx, item in ipairs(catalogItems) do
		local isOwned = ownedSet[item.id] == true
		local isEquipped = koperasiState.equippedId == item.id
		local border = if isEquipped
			then UIv6.KoperasiTeal
			elseif isOwned then UIv6.KoperasiGold
			else Colors.CreamCardBorder
		local bg = if isEquipped then UIv6.KoperasiBg else Colors.White
		local strokeW = if isEquipped then 2.0 else 1.2

		local card = makeAutoCard(container, "Item_" .. item.id, idx + 1, bg, border, strokeW)

		local infoCol = Instance.new("Frame")
		infoCol.Size = UDim2.new(1, -100, 0, 0)
		infoCol.AutomaticSize = Enum.AutomaticSize.Y
		infoCol.BackgroundTransparency = 1
		infoCol.Parent = card
		addVList(infoCol, 3)

		local nameRow = createLabel(
			infoCol,
			item.name,
			14,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameRow.LayoutOrder = 1
		nameRow.Size = UDim2.fromScale(1, 0)
		nameRow.AutomaticSize = Enum.AutomaticSize.Y
		nameRow.TextWrapped = true

		local statusTag = if isEquipped
			then "Dipakai"
			elseif isOwned then "Dimiliki"
			else string.format("%d Koin", item.coinPrice)
		local metaText = string.format("%s • %s", formatCategory(item.category), statusTag)
		local metaLbl = createLabel(
			infoCol,
			metaText,
			12,
			if isEquipped
				then UIv6.KoperasiTeal
				elseif isOwned then UIv6.KoperasiGold
				else Colors.SlateMuted,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		metaLbl.LayoutOrder = 2
		metaLbl.Size = UDim2.fromScale(1, 0)
		metaLbl.AutomaticSize = Enum.AutomaticSize.Y
		metaLbl.TextWrapped = true

		local bonusLbl = createLabel(
			infoCol,
			formatBonusText(item.xpBonus, item.coinBonus),
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		bonusLbl.LayoutOrder = 3
		bonusLbl.Size = UDim2.fromScale(1, 0)
		bonusLbl.AutomaticSize = Enum.AutomaticSize.Y
		bonusLbl.TextWrapped = true

		local btnText = if isEquipped then "Lepas" elseif isOwned then "Pakai" else "Beli"
		local btnBg = if isEquipped
			then Colors.SlateMuted
			elseif isOwned then UIv6.KoperasiTeal
			else UIv6.KoperasiGold

		local actionBtn = createButton(card, {
			name = "ActionBtn_" .. item.id,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.fromScale(1, 0.5),
			size = UDim2.fromOffset(90, MIN_TOUCH),
			bgColor = btnBg,
			text = btnText,
			textColor = Colors.White,
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 10,
		})
		actionBtn.AutoButtonColor = not isBusy
		actionBtn.Active = not isBusy
		local itemCopy = item
		actionBtn.Activated:Connect(function()
			if isEquipped then
				handleEquip(nil)
			elseif isOwned then
				handleEquip(itemCopy.id)
			else
				handleBuy(itemCopy)
			end
		end)
	end
end

renderAll = function(): ()
	renderSummary()
	renderCatalog()
end

refreshData = function(): ()
	if remotesRef == nil then
		return
	end
	local catRf = remotesRef.KoperasiGetCatalog
	if catRf ~= nil then
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(catRf, INVOKE_TIMEOUT)
		if ok and type(res) == "table" then
			applyItems(res.items)
			applyState(res.state)
		elseif not ok then
			setStatus("Gagal memuat katalog koperasi.", "err")
		end
	end

	local ecoRf = remotesRef.GetEconomyProfile
	if ecoRf ~= nil then
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(ecoRf, INVOKE_TIMEOUT)
		if ok then
			applyEconomy(res)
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
		title = "Koperasi Sekolah",
		backdropName = "KoperasiBackdrop",
		cardName = "KoperasiCard",
		headerColor1 = UIv6.KoperasiTeal,
		headerColor2 = Color3.fromRGB(17, 94, 89),
		cardColor = UIv6.KoperasiBg,
		borderColor = UIv6.KoperasiTeal,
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
	banner.Size = UDim2.new(1, 0, 0, 36)
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 4, 8, 4, 8)
	statusBanner = banner

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "KoperasiScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Position = UDim2.fromOffset(0, 44)
	scroller.Size = UDim2.new(1, 0, 1, -44)
	scroller.ScrollBarThickness = 5
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addPadding(scroller, 2, 6, 12, 2)
	addVList(scroller, 12)
	scrollFrame = scroller

	local summary = Instance.new("Frame")
	summary.Name = "SummarySection"
	summary.LayoutOrder = 1
	summary.Size = UDim2.fromScale(1, 0)
	summary.AutomaticSize = Enum.AutomaticSize.Y
	summary.BackgroundTransparency = 1
	summary.Parent = scroller
	summarySection = summary

	local catalog = Instance.new("Frame")
	catalog.Name = "CatalogSection"
	catalog.LayoutOrder = 2
	catalog.Size = UDim2.fromScale(1, 0)
	catalog.AutomaticSize = Enum.AutomaticSize.Y
	catalog.BackgroundTransparency = 1
	catalog.Parent = scroller
	catalogSection = catalog

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			KoperasiUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				KoperasiUI.close()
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
		summarySection = nil
		catalogSection = nil
		panelOpen = false
		initialized = false
	end)
end

function KoperasiUI.init(remotes: any, opts: InitOptions?): ()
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

function KoperasiUI.open(): ()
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
	playSfx("open")
	renderAll()
	task.spawn(refreshData)
end

function KoperasiUI.close(): ()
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
	playSfx("close")
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function KoperasiUI.toggle(): ()
	if panelOpen then
		KoperasiUI.close()
	else
		KoperasiUI.open()
	end
end

function KoperasiUI.isOpen(): boolean
	return panelOpen
end

return KoperasiUI
