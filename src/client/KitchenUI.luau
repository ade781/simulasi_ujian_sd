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

local GUI_NAME = "KitchenUIGui"
local DISPLAY_ORDER = 25
local MIN_TOUCH = 44
local HEADER_HEIGHT = 56
local INVOKE_TIMEOUT = 10
local RAIN_WARM_MULT = Config.KITCHEN_CONFIG.rainWarmBonusMult

local Colors = CompetitionUIHelpers.Colors
local UIv6 = SchoolPalette.UIv6
local addCorner = CompetitionUIHelpers.addCorner
local addStroke = CompetitionUIHelpers.addStroke
local addPadding = CompetitionUIHelpers.addPadding
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createCard = CompetitionUIHelpers.createCard
local createButton = CompetitionUIHelpers.createButton
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(255, 237, 213), fg = Color3.fromRGB(154, 52, 18) },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local CROP_NAMES: { [string]: string } = {}
for _, crop in ipairs(Config.FARM_CONFIG.crops) do
	CROP_NAMES[crop.id] = crop.name
end

local FISH_NAMES: { [string]: string } = {}
for _, sp in ipairs(Config.FISHING_CONFIG.species) do
	FISH_NAMES[sp.id] = sp.name
end

local KitchenUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local recipes: { Types.RecipeDef } = table.clone(Config.KITCHEN_CONFIG.recipes)
local kitchenState: Types.KitchenState = {
	dishBag = {},
	totalCooked = 0,
	activeBuffName = nil,
	buffRemainingSec = 0,
}
local cropBag: { [string]: number } = {}
local fishBag: { [string]: number } = {}
local rainWarmBonusActive = false
local currentCoins: number? = nil

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
local summarySection: Frame? = nil
local dishBagSection: Frame? = nil
local recipesSection: Frame? = nil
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

local function cloneNumMap(raw: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(raw) ~= "table" then
		return out
	end
	for k, v in pairs(raw) do
		if type(k) == "string" and k ~= "" and type(v) == "number" and v > 0 then
			out[k] = math.floor(v)
		end
	end
	return out
end

local function sortedKeys(map: { [string]: number }): { string }
	local keys: { string } = {}
	for k in pairs(map) do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

local function ingredientName(id: string, isFish: boolean): string
	if isFish then
		return FISH_NAMES[id] or id
	end
	return CROP_NAMES[id] or id
end

local function findRecipeById(recipeId: string): Types.RecipeDef?
	for _, r in ipairs(recipes) do
		if r.id == recipeId then
			return r
		end
	end
	return nil
end

local function effectiveSellValue(recipe: Types.RecipeDef): number
	if recipe.isWarm and rainWarmBonusActive then
		return math.floor(recipe.sellValue * RAIN_WARM_MULT + 0.5)
	end
	return recipe.sellValue
end

local function hasAllIngredients(recipe: Types.RecipeDef): boolean
	for cropId, need in pairs(recipe.cropIngredients) do
		if (cropBag[cropId] or 0) < need then
			return false
		end
	end
	for fishId, need in pairs(recipe.fishIngredients) do
		if (fishBag[fishId] or 0) < need then
			return false
		end
	end
	return true
end

local function applyState(raw: any): boolean
	if type(raw) ~= "table" then
		return false
	end
	kitchenState = {
		dishBag = cloneNumMap(raw.dishBag),
		totalCooked = if type(raw.totalCooked) == "number"
			then math.max(0, math.floor(raw.totalCooked))
			else 0,
		activeBuffName = if type(raw.activeBuffName) == "string"
				and raw.activeBuffName ~= ""
			then raw.activeBuffName
			else nil,
		buffRemainingSec = if type(raw.buffRemainingSec) == "number"
			then math.max(0, math.ceil(raw.buffRemainingSec))
			else 0,
	}
	return true
end

local function applyRecipes(raw: any): ()
	if type(raw) ~= "table" then
		return
	end
	local parsed: { Types.RecipeDef } = {}
	for _, entry in ipairs(raw) do
		if
			type(entry) == "table"
			and type(entry.id) == "string"
			and type(entry.name) == "string"
		then
			table.insert(parsed, {
				id = entry.id,
				name = entry.name,
				cropIngredients = cloneNumMap(entry.cropIngredients),
				fishIngredients = cloneNumMap(entry.fishIngredients),
				baseCoinCost = if type(entry.baseCoinCost) == "number"
					then math.max(0, math.floor(entry.baseCoinCost))
					else 0,
				sellValue = if type(entry.sellValue) == "number"
					then math.max(0, math.floor(entry.sellValue))
					else 0,
				xpValue = if type(entry.xpValue) == "number"
					then math.max(0, math.floor(entry.xpValue))
					else 0,
				isWarm = entry.isWarm == true,
				speedBuff = if type(entry.speedBuff) == "number" then entry.speedBuff else 0,
			})
		end
	end
	if #parsed > 0 then
		recipes = parsed
	end
end

local function applyEconomy(raw: any): ()
	if type(raw) ~= "table" then
		return
	end
	if type(raw.coins) == "number" then
		currentCoins = math.max(0, math.floor(raw.coins))
	end
end

local renderAll: () -> ()
local refreshData: () -> ()

local function handleCook(recipe: Types.RecipeDef): ()
	if isBusy then
		return
	end
	playSfx("click")

	local rf = if remotesRef ~= nil then remotesRef.KitchenCook else nil
	if rf == nil then
		setStatus("Layanan dapur belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus(string.format("Memasak %s...", recipe.name), "info")
	renderAll()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, recipe.id)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi dapur."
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
		playSfx("cook_sizzle")
		local msg = if type(res.message) == "string"
			then res.message
			else string.format("Berhasil memasak %s!", recipe.name)
		if res.badgeAwarded == true then
			msg = msg .. " Lencana Koki Bantul terbuka!"
		end
		setStatus(msg, "ok")
		renderAll()
		task.spawn(refreshData)
		return
	end

	local msg = if type(res.message) == "string" then res.message else "Gagal memasak hidangan."
	local kind: "warn" | "err" = if res.reason == "missing_crop"
			or res.reason == "missing_fish"
			or res.reason == "insufficient_coins"
		then "warn"
		else "err"
	setStatus(msg, kind)
	renderAll()
end

local function handleEatOrSell(recipe: Types.RecipeDef, mode: "eat" | "sell"): ()
	if isBusy then
		return
	end
	playSfx("click")

	local rf = if remotesRef ~= nil then remotesRef.KitchenEatOrSell else nil
	if rf == nil then
		setStatus("Layanan dapur belum tersedia.", "err")
		return
	end

	isBusy = true
	local actionMsg = if mode == "eat"
		then string.format("Memakan %s...", recipe.name)
		else string.format("Menjual %s...", recipe.name)
	setStatus(actionMsg, "info")
	renderAll()

	local ok: boolean, res: any
	if mode == "sell" then
		ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, recipe.id, mode, 1)
	else
		ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, recipe.id, mode)
	end
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi dapur."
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
	if type(res.totalCoins) == "number" then
		currentCoins = math.max(0, math.floor(res.totalCoins))
	end

	if res.ok == true then
		local msg = if type(res.message) == "string"
			then res.message
			else (if mode == "eat" then "Hidangan dimakan!" else "Hidangan terjual!")
		setStatus(msg, "ok")
	else
		local msg = if type(res.message) == "string"
			then res.message
			else "Gagal memproses hidangan."
		setStatus(msg, "err")
	end
	renderAll()
end

local function renderIngredientSummaryChips(parent: Frame, order: number): ()
	local wrap = Instance.new("Frame")
	wrap.LayoutOrder = order
	wrap.Size = UDim2.fromScale(1, 0)
	wrap.AutomaticSize = Enum.AutomaticSize.Y
	wrap.BackgroundTransparency = 1
	wrap.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Wraps = true
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = wrap

	local chipIdx = 0
	for _, cropId in ipairs(sortedKeys(cropBag)) do
		chipIdx += 1
		local chip = Instance.new("Frame")
		chip.LayoutOrder = chipIdx
		chip.Size = UDim2.fromOffset(0, 22)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.BackgroundColor3 = Color3.fromRGB(220, 252, 231)
		chip.BorderSizePixel = 0
		chip.Parent = wrap
		addCorner(chip, 999)
		addPadding(chip, 0, 8, 0, 8)

		local lbl = createLabel(
			chip,
			string.format("%s: %d", ingredientName(cropId, false), cropBag[cropId]),
			11,
			Color3.fromRGB(22, 101, 52),
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		lbl.Size = UDim2.fromOffset(0, 22)
		lbl.AutomaticSize = Enum.AutomaticSize.X
	end

	for _, fishId in ipairs(sortedKeys(fishBag)) do
		chipIdx += 1
		local chip = Instance.new("Frame")
		chip.LayoutOrder = chipIdx
		chip.Size = UDim2.fromOffset(0, 22)
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.BackgroundColor3 = Color3.fromRGB(219, 234, 254)
		chip.BorderSizePixel = 0
		chip.Parent = wrap
		addCorner(chip, 999)
		addPadding(chip, 0, 8, 0, 8)

		local lbl = createLabel(
			chip,
			string.format("%s: %d", ingredientName(fishId, true), fishBag[fishId]),
			11,
			Color3.fromRGB(30, 64, 175),
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		lbl.Size = UDim2.fromOffset(0, 22)
		lbl.AutomaticSize = Enum.AutomaticSize.X
	end

	if chipIdx == 0 then
		local emptyLbl = createLabel(
			wrap,
			"Stok bahan kosong. Panen di kebun atau memancing dulu!",
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		emptyLbl.Size = UDim2.fromScale(1, 0)
		emptyLbl.AutomaticSize = Enum.AutomaticSize.Y
		emptyLbl.TextWrapped = true
	end
end

local function renderSummary(): ()
	local container = summarySection
	if container == nil then
		return
	end
	clearGuiChildren(container)

	local card = makeAutoCard(container, "SummaryCard", 1, Colors.White, UIv6.KitchenWarm, 1.5)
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
	coinChip.BackgroundColor3 = UIv6.KitchenWarm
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

	local cookedLbl = createLabel(
		topRow,
		string.format("Dimasak: %d", kitchenState.totalCooked),
		12,
		UIv6.KitchenSpice,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	cookedLbl.AnchorPoint = Vector2.new(1, 0)
	cookedLbl.Position = UDim2.fromScale(1, 0)
	cookedLbl.Size = UDim2.fromScale(0.45, 1)

	if rainWarmBonusActive then
		local bonusBadge = Instance.new("Frame")
		bonusBadge.Name = "RainWarmBonusBadge"
		bonusBadge.LayoutOrder = 2
		bonusBadge.Size = UDim2.fromScale(1, 0)
		bonusBadge.AutomaticSize = Enum.AutomaticSize.Y
		bonusBadge.BackgroundColor3 = UIv6.RainBonusGold
		bonusBadge.BorderSizePixel = 0
		bonusBadge.Parent = card
		addCorner(bonusBadge, 8)
		addStroke(bonusBadge, Color3.fromRGB(180, 83, 9), 1.2)
		addPadding(bonusBadge, 6, 10, 6, 10)

		local pct = math.floor((RAIN_WARM_MULT - 1.0) * 100 + 0.5)
		local badgeLbl = createLabel(
			bonusBadge,
			string.format("Bonus Hujan Aktif! Masakan hangat +%d%% harga jual", pct),
			12,
			Color3.fromRGB(69, 26, 3),
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		badgeLbl.Size = UDim2.fromScale(1, 0)
		badgeLbl.AutomaticSize = Enum.AutomaticSize.Y
		badgeLbl.TextWrapped = true
	end

	if kitchenState.activeBuffName ~= nil and kitchenState.buffRemainingSec > 0 then
		local buffLbl = createLabel(
			card,
			string.format(
				"Buff aktif: %s (%dd tersisa)",
				kitchenState.activeBuffName,
				kitchenState.buffRemainingSec
			),
			12,
			Color3.fromRGB(6, 95, 70),
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		buffLbl.LayoutOrder = 3
		buffLbl.Size = UDim2.fromScale(1, 0)
		buffLbl.AutomaticSize = Enum.AutomaticSize.Y
		buffLbl.TextWrapped = true
	end

	local bagTitle = createLabel(
		card,
		"Bahan di Tas (Kebun & Ikan)",
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	bagTitle.LayoutOrder = 4
	bagTitle.Size = UDim2.new(1, 0, 0, 18)

	renderIngredientSummaryChips(card, 5)
end

local function renderDishBag(): ()
	local container = dishBagSection
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 8)

	local header = createLabel(
		container,
		"Tas Hidangan",
		14,
		UIv6.KitchenSpice,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	header.LayoutOrder = 1
	header.Size = UDim2.new(1, 0, 0, 22)

	local dishKeys = sortedKeys(kitchenState.dishBag)
	if #dishKeys == 0 then
		local emptyCard =
			makeAutoCard(container, "EmptyDishCard", 2, Colors.White, Colors.CreamCardBorder, 1.2)
		local emptyLbl = createLabel(
			emptyCard,
			"Belum ada masakan di tas. Masak resep di bawah!",
			12,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		emptyLbl.Size = UDim2.fromScale(1, 0)
		emptyLbl.AutomaticSize = Enum.AutomaticSize.Y
		emptyLbl.TextWrapped = true
		return
	end

	for idx, recipeId in ipairs(dishKeys) do
		local qty = kitchenState.dishBag[recipeId]
		local recipe = findRecipeById(recipeId)
		if recipe ~= nil and qty > 0 then
			local sellPrice = effectiveSellValue(recipe)
			local isBoosted = recipe.isWarm and rainWarmBonusActive
			local card = makeAutoCard(
				container,
				"Dish_" .. recipeId,
				idx + 1,
				Colors.White,
				if isBoosted then UIv6.RainBonusGold else Colors.CreamCardBorder,
				if isBoosted then 1.8 else 1.2
			)
			addVList(card, 8)

			local infoLbl = createLabel(
				card,
				string.format("%s  x%d", recipe.name, qty),
				14,
				Colors.SlateText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Left
			)
			infoLbl.LayoutOrder = 1
			infoLbl.Size = UDim2.fromScale(1, 0)
			infoLbl.AutomaticSize = Enum.AutomaticSize.Y
			infoLbl.TextWrapped = true

			local speedPct = math.floor(recipe.speedBuff * 100 + 0.5)
			local subText = string.format(
				"Jual: %d Koin/porsi%s • Buff: +%d%% cepat",
				sellPrice,
				if isBoosted then " (Hujan)" else "",
				speedPct
			)
			local subLbl = createLabel(
				card,
				subText,
				12,
				if isBoosted then Color3.fromRGB(161, 98, 7) else Colors.SlateMuted,
				Enum.Font.GothamMedium,
				Enum.TextXAlignment.Left
			)
			subLbl.LayoutOrder = 2
			subLbl.Size = UDim2.fromScale(1, 0)
			subLbl.AutomaticSize = Enum.AutomaticSize.Y
			subLbl.TextWrapped = true

			local btnRow = Instance.new("Frame")
			btnRow.LayoutOrder = 3
			btnRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH)
			btnRow.BackgroundTransparency = 1
			btnRow.Parent = card

			local eatBtn = createButton(btnRow, {
				name = "EatBtn_" .. recipeId,
				size = UDim2.fromScale(0.485, 1),
				bgColor = UIv6.KitchenWarm,
				text = "Makan",
				textColor = Colors.White,
				textSize = 13,
				font = Enum.Font.GothamBold,
				cornerRadius = 10,
			})
			eatBtn.AutoButtonColor = not isBusy
			eatBtn.Active = not isBusy

			local sellBtn = createButton(btnRow, {
				name = "SellBtn_" .. recipeId,
				anchorPoint = Vector2.new(1, 0),
				position = UDim2.fromScale(1, 0),
				size = UDim2.fromScale(0.485, 1),
				bgColor = UIv6.KoperasiTeal,
				text = string.format("Jual (+%d)", sellPrice),
				textColor = Colors.White,
				textSize = 13,
				font = Enum.Font.GothamBold,
				cornerRadius = 10,
			})
			sellBtn.AutoButtonColor = not isBusy
			sellBtn.Active = not isBusy

			local recipeCopy = recipe
			eatBtn.Activated:Connect(function()
				handleEatOrSell(recipeCopy, "eat")
			end)
			sellBtn.Activated:Connect(function()
				handleEatOrSell(recipeCopy, "sell")
			end)
		end
	end
end

local function renderRecipes(): ()
	local container = recipesSection
	if container == nil then
		return
	end
	clearGuiChildren(container)
	addVList(container, 8)

	local header = createLabel(
		container,
		"Resep Dapur Bantul (10 Menu)",
		14,
		UIv6.KitchenWarm,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	header.LayoutOrder = 1
	header.Size = UDim2.new(1, 0, 0, 22)

	for idx, recipe in ipairs(recipes) do
		local canAffordIngredients = hasAllIngredients(recipe)
		local isBoosted = recipe.isWarm and rainWarmBonusActive
		local card = makeAutoCard(
			container,
			"Recipe_" .. recipe.id,
			idx + 1,
			if isBoosted then Color3.fromRGB(255, 251, 235) else Colors.White,
			if isBoosted then UIv6.RainBonusGold else Colors.CreamCardBorder,
			if isBoosted then 1.8 else 1.2
		)
		addVList(card, 6)

		local titleRow = Instance.new("Frame")
		titleRow.LayoutOrder = 1
		titleRow.Size = UDim2.new(1, 0, 0, 24)
		titleRow.BackgroundTransparency = 1
		titleRow.Parent = card

		local nameLbl = createLabel(
			titleRow,
			recipe.name,
			14,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameLbl.Size = UDim2.fromScale(if recipe.isWarm then 0.66 else 1, 1)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		if recipe.isWarm then
			local warmPill = Instance.new("Frame")
			warmPill.AnchorPoint = Vector2.new(1, 0.5)
			warmPill.Position = UDim2.fromScale(1, 0.5)
			warmPill.Size = UDim2.fromOffset(0, 22)
			warmPill.AutomaticSize = Enum.AutomaticSize.X
			warmPill.BackgroundColor3 = if isBoosted
				then UIv6.RainBonusGold
				else Color3.fromRGB(254, 215, 170)
			warmPill.BorderSizePixel = 0
			warmPill.Parent = titleRow
			addCorner(warmPill, 999)
			addPadding(warmPill, 0, 8, 0, 8)

			local pillText = if isBoosted then "Hangat +20%" else "Hangat"
			local pillLbl = createLabel(
				warmPill,
				pillText,
				11,
				Color3.fromRGB(124, 45, 18),
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			pillLbl.Size = UDim2.fromOffset(0, 22)
			pillLbl.AutomaticSize = Enum.AutomaticSize.X
		end

		local ingWrap = Instance.new("Frame")
		ingWrap.LayoutOrder = 2
		ingWrap.Size = UDim2.fromScale(1, 0)
		ingWrap.AutomaticSize = Enum.AutomaticSize.Y
		ingWrap.BackgroundTransparency = 1
		ingWrap.Parent = card

		local ingLayout = Instance.new("UIListLayout")
		ingLayout.FillDirection = Enum.FillDirection.Horizontal
		ingLayout.Wraps = true
		ingLayout.SortOrder = Enum.SortOrder.LayoutOrder
		ingLayout.Padding = UDim.new(0, 5)
		ingLayout.Parent = ingWrap

		local ingCount = 0
		for _, cropId in ipairs(sortedKeys(recipe.cropIngredients)) do
			ingCount += 1
			local need = recipe.cropIngredients[cropId]
			local have = cropBag[cropId] or 0
			local enough = have >= need
			local chip = Instance.new("Frame")
			chip.LayoutOrder = ingCount
			chip.Size = UDim2.fromOffset(0, 22)
			chip.AutomaticSize = Enum.AutomaticSize.X
			chip.BackgroundColor3 = if enough
				then Color3.fromRGB(209, 250, 229)
				else Color3.fromRGB(254, 226, 226)
			chip.BorderSizePixel = 0
			chip.Parent = ingWrap
			addCorner(chip, 6)
			addPadding(chip, 0, 7, 0, 7)

			local lbl = createLabel(
				chip,
				string.format("%s %d/%d", ingredientName(cropId, false), have, need),
				11,
				if enough then Color3.fromRGB(6, 95, 70) else Color3.fromRGB(153, 27, 27),
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			lbl.Size = UDim2.fromOffset(0, 22)
			lbl.AutomaticSize = Enum.AutomaticSize.X
		end

		for _, fishId in ipairs(sortedKeys(recipe.fishIngredients)) do
			ingCount += 1
			local need = recipe.fishIngredients[fishId]
			local have = fishBag[fishId] or 0
			local enough = have >= need
			local chip = Instance.new("Frame")
			chip.LayoutOrder = ingCount
			chip.Size = UDim2.fromOffset(0, 22)
			chip.AutomaticSize = Enum.AutomaticSize.X
			chip.BackgroundColor3 = if enough
				then Color3.fromRGB(219, 234, 254)
				else Color3.fromRGB(254, 226, 226)
			chip.BorderSizePixel = 0
			chip.Parent = ingWrap
			addCorner(chip, 6)
			addPadding(chip, 0, 7, 0, 7)

			local lbl = createLabel(
				chip,
				string.format("%s %d/%d", ingredientName(fishId, true), have, need),
				11,
				if enough then Color3.fromRGB(30, 64, 175) else Color3.fromRGB(153, 27, 27),
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			lbl.Size = UDim2.fromOffset(0, 22)
			lbl.AutomaticSize = Enum.AutomaticSize.X
		end

		if ingCount == 0 then
			local noIng = createLabel(
				ingWrap,
				"Tanpa bahan kebun/ikan",
				11,
				Colors.SlateMuted,
				Enum.Font.GothamMedium,
				Enum.TextXAlignment.Left
			)
			noIng.Size = UDim2.fromOffset(0, 20)
			noIng.AutomaticSize = Enum.AutomaticSize.X
		end

		local sellPrice = effectiveSellValue(recipe)
		local speedPct = math.floor(recipe.speedBuff * 100 + 0.5)
		local metaLbl = createLabel(
			card,
			string.format(
				"Biaya: %d Koin • Jual: %d Koin • +%d XP • +%d%% Cepat",
				recipe.baseCoinCost,
				sellPrice,
				recipe.xpValue,
				speedPct
			),
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		metaLbl.LayoutOrder = 3
		metaLbl.Size = UDim2.fromScale(1, 0)
		metaLbl.AutomaticSize = Enum.AutomaticSize.Y
		metaLbl.TextWrapped = true

		local canCook = canAffordIngredients and not isBusy
		local cookBtn = createButton(card, {
			name = "CookBtn_" .. recipe.id,
			layoutOrder = 4,
			size = UDim2.new(1, 0, 0, MIN_TOUCH),
			bgColor = if canAffordIngredients then UIv6.KitchenWarm else Colors.SoftBorder,
			text = if canAffordIngredients
				then string.format("Masak (%d Koin)", recipe.baseCoinCost)
				else "Bahan Kurang",
			textColor = if canAffordIngredients then Colors.White else Colors.SlateMuted,
			textSize = 13,
			font = Enum.Font.GothamBold,
			cornerRadius = 10,
		})
		cookBtn.AutoButtonColor = canCook
		cookBtn.Active = canCook
		if canAffordIngredients then
			local recipeCopy = recipe
			cookBtn.Activated:Connect(function()
				handleCook(recipeCopy)
			end)
		end
	end
end

renderAll = function(): ()
	renderSummary()
	renderDishBag()
	renderRecipes()
end

refreshData = function(): ()
	if remotesRef == nil then
		return
	end
	local rf = remotesRef.KitchenGetRecipes
	if rf ~= nil then
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT)
		if ok and type(res) == "table" then
			applyRecipes(res.recipes)
			applyState(res.state)
			cropBag = cloneNumMap(res.cropBag)
			fishBag = cloneNumMap(res.fishBag)
			rainWarmBonusActive = res.rainWarmBonusActive == true
		elseif not ok then
			setStatus("Gagal memuat resep dapur.", "err")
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
		title = "Dapur Bantul DIY",
		backdropName = "KitchenBackdrop",
		cardName = "KitchenCard",
		headerColor1 = UIv6.KitchenWarm,
		headerColor2 = UIv6.KitchenSpice,
		cardColor = UIv6.KitchenCream,
		borderColor = UIv6.KitchenWarm,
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
	scroller.Name = "KitchenScroll"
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

	local bag = Instance.new("Frame")
	bag.Name = "DishBagSection"
	bag.LayoutOrder = 2
	bag.Size = UDim2.fromScale(1, 0)
	bag.AutomaticSize = Enum.AutomaticSize.Y
	bag.BackgroundTransparency = 1
	bag.Parent = scroller
	dishBagSection = bag

	local rec = Instance.new("Frame")
	rec.Name = "RecipesSection"
	rec.LayoutOrder = 3
	rec.Size = UDim2.fromScale(1, 0)
	rec.AutomaticSize = Enum.AutomaticSize.Y
	rec.BackgroundTransparency = 1
	rec.Parent = scroller
	recipesSection = rec

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			KitchenUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				KitchenUI.close()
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
		dishBagSection = nil
		recipesSection = nil
		panelOpen = false
		initialized = false
	end)
end

function KitchenUI.init(remotes: any, opts: InitOptions?): ()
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

function KitchenUI.open(): ()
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

function KitchenUI.close(): ()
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

function KitchenUI.toggle(): ()
	if panelOpen then
		KitchenUI.close()
	else
		KitchenUI.open()
	end
end

function KitchenUI.isOpen(): boolean
	return panelOpen
end

return KitchenUI
