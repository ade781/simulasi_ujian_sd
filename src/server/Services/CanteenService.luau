--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

type ActiveBoost = {
	humanoid: Humanoid,
	baseWalkSpeed: number,
	timerThread: thread,
}

type QuestServiceLike = {
	recordEvent: (
		userId: number,
		eventType: string,
		filterValue: string?,
		amount: number?
	) -> number,
}

type NpcMemoryServiceLike = {
	getDiscount: (userId: number, shopId: string) -> number,
}

local BITE_DEBOUNCE_SECONDS = 0.7
local MAX_BITES = 3
local BOOST_WALK_SPEED_DELTA = 2
local BOOST_DURATION_SECONDS = 20
local MAX_DISCOUNT_RATE = 0.15

local MENU_BY_ID: { [string]: Config.CanteenItemDef } = {}
for _, item in ipairs(Config.CANTEEN_MENU) do
	MENU_BY_ID[item.id] = item
end

local CanteenService = {}

local started = false
local playerRemovingConn: RBXScriptConnection? = nil
local activeBoosts: { [number]: ActiveBoost } = {}
local cachedQuestService: QuestServiceLike? = nil
local cachedNpcMemoryService: NpcMemoryServiceLike? = nil

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if not ok or type(loaded) ~= "table" then
		warn(
			string.format("[CanteenService] Failed to require %s: %s", moduleName, tostring(loaded))
		)
		return nil
	end

	return loaded
end

local function recordQuestEvent(
	userId: number,
	eventType: string,
	filterValue: string?,
	amount: number?
): ()
	local questService = cachedQuestService
	if questService == nil then
		local loaded = safeRequireSibling("QuestService")
		if loaded == nil or type(loaded.recordEvent) ~= "function" then
			return
		end
		questService = loaded :: QuestServiceLike
		cachedQuestService = questService
	end

	local ok, err = pcall(questService.recordEvent, userId, eventType, filterValue, amount)
	if not ok then
		warn(string.format("[CanteenService] recordEvent failed: %s", tostring(err)))
	end
end

local function getNpcDiscount(userId: number): number
	local npcMemory = cachedNpcMemoryService
	if npcMemory == nil then
		local loaded = safeRequireSibling("NpcMemoryService")
		if loaded == nil or type(loaded.getDiscount) ~= "function" then
			return 0
		end
		npcMemory = loaded :: NpcMemoryServiceLike
		cachedNpcMemoryService = npcMemory
	end

	-- v7 hook: expects a discount fraction in [0, 0.15] (e.g. 0.10 = 10% off).
	local ok, raw = pcall(npcMemory.getDiscount, userId, "canteen")
	if not ok or type(raw) ~= "number" or raw ~= raw or math.abs(raw) >= math.huge then
		return 0
	end

	return math.clamp(raw, 0, MAX_DISCOUNT_RATE)
end

local function clearBoost(userId: number, restoreWalkSpeed: boolean): ()
	local boost = activeBoosts[userId]
	if boost == nil then
		return
	end

	activeBoosts[userId] = nil
	pcall(task.cancel, boost.timerThread)

	if restoreWalkSpeed and boost.humanoid.Parent ~= nil then
		boost.humanoid.WalkSpeed = boost.baseWalkSpeed
	end
end

local function applyEnergyBoost(player: Player, humanoid: Humanoid): ()
	local userId = player.UserId
	local existing = activeBoosts[userId]
	local baseWalkSpeed: number

	if existing ~= nil then
		pcall(task.cancel, existing.timerThread)
		if existing.humanoid == humanoid then
			baseWalkSpeed = existing.baseWalkSpeed
		else
			if existing.humanoid.Parent ~= nil then
				existing.humanoid.WalkSpeed = existing.baseWalkSpeed
			end
			baseWalkSpeed = humanoid.WalkSpeed
		end
	else
		baseWalkSpeed = humanoid.WalkSpeed
	end

	humanoid.WalkSpeed = baseWalkSpeed + BOOST_WALK_SPEED_DELTA

	local boostRecord: ActiveBoost
	local timerThread = task.delay(BOOST_DURATION_SECONDS, function()
		if activeBoosts[userId] ~= boostRecord then
			return
		end
		activeBoosts[userId] = nil
		if humanoid.Parent ~= nil then
			humanoid.WalkSpeed = baseWalkSpeed
		end
	end)

	boostRecord = {
		humanoid = humanoid,
		baseWalkSpeed = baseWalkSpeed,
		timerThread = timerThread,
	}
	activeBoosts[userId] = boostRecord
end

local function createSnackPart(
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function weldToHandle(handle: Part, part: Part, offset: CFrame): ()
	part.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
	part.Parent = handle.Parent
end

local function buildSnackGeometry(tool: Tool, itemId: string): Part
	local handle: Part

	if itemId == "es_teh" then
		-- Miniature iced-tea cup with a straw
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Cylinder,
			Vector3.new(0.75, 0.52, 0.52),
			Color3.fromRGB(186, 108, 42),
			Enum.Material.SmoothPlastic
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90))

		local lid = createSnackPart(
			"CupLid",
			Enum.PartType.Cylinder,
			Vector3.new(0.08, 0.56, 0.56),
			Color3.fromRGB(242, 242, 240),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, lid, CFrame.new(0.38, 0, 0))

		local straw = createSnackPart(
			"Straw",
			Enum.PartType.Cylinder,
			Vector3.new(0.42, 0.07, 0.07),
			Color3.fromRGB(218, 62, 62),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, straw, CFrame.new(0.55, 0.06, 0) * CFrame.Angles(0, 0, math.rad(-12)))
	elseif itemId == "susu_cokelat" then
		-- Miniature chocolate milk cup with a cream cap and straw
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Cylinder,
			Vector3.new(0.72, 0.5, 0.5),
			Color3.fromRGB(110, 68, 44),
			Enum.Material.SmoothPlastic
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90))

		local cap = createSnackPart(
			"CupCap",
			Enum.PartType.Cylinder,
			Vector3.new(0.08, 0.54, 0.54),
			Color3.fromRGB(246, 236, 214),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, cap, CFrame.new(0.36, 0, 0))

		local straw = createSnackPart(
			"Straw",
			Enum.PartType.Cylinder,
			Vector3.new(0.4, 0.07, 0.07),
			Color3.fromRGB(245, 245, 245),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, straw, CFrame.new(0.52, 0.05, 0) * CFrame.Angles(0, 0, math.rad(-10)))
	elseif itemId == "soto_ayam" then
		-- Miniature ceramic bowl with warm golden soto broth
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Cylinder,
			Vector3.new(0.36, 0.92, 0.92),
			Color3.fromRGB(242, 238, 226),
			Enum.Material.SmoothPlastic
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(0, -0.1, 0) * CFrame.Angles(0, 0, math.rad(90))

		local broth = createSnackPart(
			"Broth",
			Enum.PartType.Cylinder,
			Vector3.new(0.06, 0.82, 0.82),
			Color3.fromRGB(224, 182, 72),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, broth, CFrame.new(0.16, 0, 0))
	elseif itemId == "cilok_bumbu" then
		-- Wooden skewer stick with three peanut-glazed cilok balls
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Cylinder,
			Vector3.new(1.15, 0.08, 0.08),
			Color3.fromRGB(204, 168, 114),
			Enum.Material.Wood
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(-0.25, 0, 0) * CFrame.Angles(0, 0, math.rad(90))

		local ballOffsets = { 0.08, 0.3, 0.52 }
		for index, xOffset in ipairs(ballOffsets) do
			local ball = createSnackPart(
				"Cilok_" .. tostring(index),
				Enum.PartType.Ball,
				Vector3.new(0.24, 0.24, 0.24),
				Color3.fromRGB(168, 106, 58),
				Enum.Material.SmoothPlastic
			)
			weldToHandle(handle, ball, CFrame.new(xOffset, 0, 0))
		end
	elseif itemId == "nasi_kucing" then
		-- Compact banana-leaf wrapped packet with paper band
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Block,
			Vector3.new(0.76, 0.32, 0.58),
			Color3.fromRGB(82, 136, 68),
			Enum.Material.SmoothPlastic
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(0, -0.05, 0)

		local band = createSnackPart(
			"WrapBand",
			Enum.PartType.Block,
			Vector3.new(0.2, 0.34, 0.6),
			Color3.fromRGB(196, 164, 112),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, band, CFrame.new(0, 0, 0))
	else
		-- Wrapped kraft-paper snack packet (bakwan_hangat and fallback)
		handle = createSnackPart(
			"Handle",
			Enum.PartType.Block,
			Vector3.new(0.62, 0.44, 0.28),
			Color3.fromRGB(206, 168, 118),
			Enum.Material.SmoothPlastic
		)
		handle.Parent = tool
		tool.Grip = CFrame.new(0, -0.05, 0)

		local fritter = createSnackPart(
			"BakwanTop",
			Enum.PartType.Cylinder,
			Vector3.new(0.16, 0.44, 0.44),
			Color3.fromRGB(218, 152, 54),
			Enum.Material.SmoothPlastic
		)
		weldToHandle(handle, fritter, CFrame.new(0, 0.24, 0) * CFrame.Angles(0, math.rad(90), 0))
	end

	return handle
end

function CanteenService.start(_mapRoot: Folder?): ()
	if started then
		return
	end
	started = true

	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(function(player: Player)
			clearBoost(player.UserId, false)
		end)
	end
end

function CanteenService.getEffectivePrice(userId: number, itemId: string): number?
	if type(itemId) ~= "string" then
		return nil
	end

	local item = MENU_BY_ID[itemId]
	if item == nil then
		return nil
	end

	local basePrice = math.floor(item.price)
	if basePrice <= 0 then
		return 0
	end

	if type(userId) ~= "number" or userId ~= userId or math.abs(userId) >= math.huge then
		return basePrice
	end

	local safeUserId = math.floor(userId)
	if safeUserId == 0 then
		return basePrice
	end

	local discount = getNpcDiscount(safeUserId)
	if discount <= 0 then
		return basePrice
	end

	return math.max(1, math.floor(basePrice * (1 - discount) + 0.5))
end

function CanteenService.giveSnackTool(player: Player, itemId: string): boolean
	if player.Parent == nil or type(itemId) ~= "string" then
		return false
	end

	local item = MENU_BY_ID[itemId]
	if item == nil then
		return false
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack == nil then
		return false
	end

	local tool = Instance.new("Tool")
	tool.Name = item.label
	tool.ToolTip = item.description
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool:SetAttribute("CanteenItemId", item.id)
	tool:SetAttribute("BitesRemaining", MAX_BITES)

	buildSnackGeometry(tool, item.id)

	local bitesRemaining = MAX_BITES
	local lastActivatedAt = 0

	tool.Activated:Connect(function()
		if bitesRemaining <= 0 then
			return
		end

		local now = os.clock()
		if now - lastActivatedAt < BITE_DEBOUNCE_SECONDS then
			return
		end

		local character = player.Character
		if character == nil or tool.Parent ~= character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid == nil or humanoid.Health <= 0 then
			return
		end

		lastActivatedAt = now
		bitesRemaining -= 1
		tool:SetAttribute("BitesRemaining", bitesRemaining)

		applyEnergyBoost(player, humanoid)

		if bitesRemaining <= 0 then
			tool:Destroy()
		end
	end)

	tool.Parent = backpack
	recordQuestEvent(player.UserId, "canteen_buy", item.id, 1)
	return true
end

return CanteenService
