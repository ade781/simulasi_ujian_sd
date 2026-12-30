--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type CosmeticCatalogServiceLike = {
	getEquippedCosmetics: (userId: number) -> { [string]: string },
	getItem: (cosmeticId: string) -> Config.CosmeticItemDef?,
}

type ProgressionServiceLike = {
	getProfile: (userId: number) -> Types.ProfileV2,
}

local ACCESSORY_PREFIX = "CimponAccessory_"
local BAG_NAME = "CimponAccessory_Bag"
local HAT_NAME = "CimponAccessory_Hat"
local HAT_TRIM_NAME = "CimponAccessory_HatTrim"
local SHOES_LEFT_NAME = "CimponAccessory_ShoesLeft"
local SHOES_RIGHT_NAME = "CimponAccessory_ShoesRight"
local TRAIL_NAME = "CimponAccessory_Trail"
local TRAIL_A0_NAME = "CimponAccessory_TrailA0"
local TRAIL_A1_NAME = "CimponAccessory_TrailA1"
local PIN_NAME = "CimponAccessory_Pin"

local MAX_PARTS_PER_CHARACTER = 6
local MAX_BAG_SIZE = Vector3.new(1.25, 1.35, 0.55)
local TRAIL_LIFETIME = 0.45
local TRAIL_MAX_LENGTH = 6
local DEFAULT_TITLE_ID = "siswa_baru"

local PIN_COLOR_TROPHY = Color3.fromRGB(245, 196, 48)
local PIN_COLOR_TITLE = Color3.fromRGB(13, 148, 136)

local started = false
local playerAddedConn: RBXScriptConnection? = nil
local playerRemovingConn: RBXScriptConnection? = nil
local characterConns: { [Player]: RBXScriptConnection } = {}
local cosmeticServiceRef: CosmeticCatalogServiceLike? = nil
local progressionServiceRef: ProgressionServiceLike? = nil

local function rgbToColor3(rgb: Config.RgbColor): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function getCosmeticCatalogService(): CosmeticCatalogServiceLike?
	if cosmeticServiceRef ~= nil then
		return cosmeticServiceRef
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleScript = parent:FindFirstChild("CosmeticCatalogService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).getEquippedCosmetics) == "function"
		and type((loaded :: any).getItem) == "function"
	then
		cosmeticServiceRef = loaded :: CosmeticCatalogServiceLike
		return cosmeticServiceRef
	end

	return nil
end

local function getProgressionService(): ProgressionServiceLike?
	if progressionServiceRef ~= nil then
		return progressionServiceRef
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleScript = parent:FindFirstChild("ProgressionService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if ok and type(loaded) == "table" and type((loaded :: any).getProfile) == "function" then
		progressionServiceRef = loaded :: ProgressionServiceLike
		return progressionServiceRef
	end

	return nil
end

local function findBasePart(character: Model, names: { string }): BasePart?
	for _, name in ipairs(names) do
		local found = character:FindFirstChild(name)
		if found ~= nil and found:IsA("BasePart") then
			return found
		end
	end
	return nil
end

local function createAccessoryPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Shape = if shape ~= nil then shape else Enum.PartType.Block
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function attachWeldedPart(
	character: Model,
	anchor: BasePart,
	part: Part,
	offset: CFrame
): ()
	part.CFrame = anchor.CFrame * offset

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part

	part.Parent = character
end

local function getPinColor(userId: number): Color3?
	local progression = getProgressionService()
	if progression == nil then
		return nil
	end

	local ok, profile = pcall(progression.getProfile, userId)
	if not ok or type(profile) ~= "table" then
		return nil
	end

	local trophies = (profile :: Types.ProfileV2).trophyIds
	if type(trophies) == "table" and #trophies > 0 then
		return PIN_COLOR_TROPHY
	end

	local unlocked = (profile :: Types.ProfileV2).unlockedTitles
	if type(unlocked) == "table" then
		for titleId, isUnlocked in pairs(unlocked) do
			if isUnlocked == true and titleId ~= DEFAULT_TITLE_ID then
				return PIN_COLOR_TITLE
			end
		end
	end

	return nil
end

local function applyBag(
	character: Model,
	item: Config.CosmeticItemDef,
	partsUsed: number
): (boolean, number)
	if partsUsed + 1 > MAX_PARTS_PER_CHARACTER then
		return false, partsUsed
	end

	local torso = findBasePart(character, { "UpperTorso", "Torso" })
	if torso == nil then
		return false, partsUsed
	end

	local size = Vector3.new(
		math.min(torso.Size.X * 0.7, MAX_BAG_SIZE.X),
		math.min(torso.Size.Y * 0.85, MAX_BAG_SIZE.Y),
		math.min(0.5, MAX_BAG_SIZE.Z)
	)
	local bagPart = createAccessoryPart(
		BAG_NAME,
		size,
		rgbToColor3(item.color),
		Enum.Material.Fabric,
		Enum.PartType.Block
	)
	local backOffset = CFrame.new(0, 0.02, torso.Size.Z * 0.5 + size.Z * 0.5)
	attachWeldedPart(character, torso, bagPart, backOffset)
	return true, partsUsed + 1
end

local function applyHat(
	character: Model,
	item: Config.CosmeticItemDef,
	partsUsed: number
): (boolean, number)
	if partsUsed + 1 > MAX_PARTS_PER_CHARACTER then
		return false, partsUsed
	end

	local head = findBasePart(character, { "Head" })
	if head == nil then
		return false, partsUsed
	end

	local primaryColor = rgbToColor3(item.color)
	local accentColor = rgbToColor3(item.accent)
	local headTopY = head.Size.Y * 0.5

	if item.id == "hat_baret_pramuka" then
		local baret = createAccessoryPart(
			HAT_NAME,
			Vector3.new(0.28, 1.4, 1.4),
			primaryColor,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
		local offset = CFrame.new(0.05, headTopY + 0.06, 0)
			* CFrame.Angles(0, 0, math.rad(90))
			* CFrame.Angles(math.rad(8), 0, math.rad(14))
		attachWeldedPart(character, head, baret, offset)
		return true, partsUsed + 1
	end

	if item.id == "hat_caping_bantul" then
		local brim = createAccessoryPart(
			HAT_NAME,
			Vector3.new(0.22, 2.25, 2.25),
			primaryColor,
			Enum.Material.WoodPlanks,
			Enum.PartType.Cylinder
		)
		local brimOffset = CFrame.new(0, headTopY + 0.06, 0)
			* CFrame.Angles(0, 0, math.rad(90))
		attachWeldedPart(character, head, brim, brimOffset)
		partsUsed += 1

		if partsUsed + 1 <= MAX_PARTS_PER_CHARACTER then
			local crown = createAccessoryPart(
				HAT_TRIM_NAME,
				Vector3.new(0.26, 1.05, 1.05),
				accentColor,
				Enum.Material.Fabric,
				Enum.PartType.Cylinder
			)
			local crownOffset = CFrame.new(0, headTopY + 0.24, 0)
				* CFrame.Angles(0, 0, math.rad(90))
			attachWeldedPart(character, head, crown, crownOffset)
			partsUsed += 1
		end
		return true, partsUsed
	end

	local crown = createAccessoryPart(
		HAT_NAME,
		Vector3.new(1.22, 0.38, 1.24),
		primaryColor,
		Enum.Material.Fabric,
		Enum.PartType.Block
	)
	attachWeldedPart(character, head, crown, CFrame.new(0, headTopY + 0.14, 0))
	partsUsed += 1

	if partsUsed + 1 <= MAX_PARTS_PER_CHARACTER then
		local visor = createAccessoryPart(
			HAT_TRIM_NAME,
			Vector3.new(1.16, 0.1, 0.56),
			accentColor,
			Enum.Material.Fabric,
			Enum.PartType.Block
		)
		attachWeldedPart(
			character,
			head,
			visor,
			CFrame.new(0, headTopY + 0.02, -(head.Size.Z * 0.5 + 0.18))
		)
		partsUsed += 1
	end

	return true, partsUsed
end

local function applyShoes(
	character: Model,
	item: Config.CosmeticItemDef,
	partsUsed: number
): (boolean, number)
	local shoeColor = rgbToColor3(item.color)
	local appliedAny = false

	local slots = {
		{ name = SHOES_LEFT_NAME, candidates = { "LeftFoot", "Left Leg" } },
		{ name = SHOES_RIGHT_NAME, candidates = { "RightFoot", "Right Leg" } },
	}

	for _, slot in ipairs(slots) do
		if partsUsed + 1 > MAX_PARTS_PER_CHARACTER then
			break
		end
		local limb = findBasePart(character, slot.candidates)
		if limb ~= nil then
			local trimHeight = math.min(0.22, limb.Size.Y * 0.7)
			local trimSize = Vector3.new(
				limb.Size.X * 1.03,
				trimHeight,
				limb.Size.Z * 1.04
			)
			local trimPart = createAccessoryPart(
				slot.name,
				trimSize,
				shoeColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Block
			)
			local offsetY = -(limb.Size.Y * 0.5 - trimHeight * 0.5)
			attachWeldedPart(character, limb, trimPart, CFrame.new(0, offsetY, 0))
			partsUsed += 1
			appliedAny = true
		end
	end

	return appliedAny, partsUsed
end

local function applyTrail(character: Model, item: Config.CosmeticItemDef): boolean
	local anchor = findBasePart(character, { "HumanoidRootPart", "UpperTorso", "Torso" })
	if anchor == nil then
		return false
	end

	local a0 = Instance.new("Attachment")
	a0.Name = TRAIL_A0_NAME
	a0.Position = Vector3.new(0, -0.55, 0.35)
	a0.Parent = anchor

	local a1 = Instance.new("Attachment")
	a1.Name = TRAIL_A1_NAME
	a1.Position = Vector3.new(0, 0.55, 0.35)
	a1.Parent = anchor

	local trail = Instance.new("Trail")
	trail.Name = TRAIL_NAME
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = TRAIL_LIFETIME
	trail.MaxLength = TRAIL_MAX_LENGTH
	trail.MinLength = 0.15
	trail.FaceCamera = true
	trail.LightEmission = 0.25
	trail.Color = ColorSequence.new(rgbToColor3(item.color), rgbToColor3(item.accent))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.75),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	trail.Parent = anchor

	return true
end

local function applyPin(
	character: Model,
	userId: number,
	partsUsed: number
): (boolean, number)
	if partsUsed + 1 > MAX_PARTS_PER_CHARACTER then
		return false, partsUsed
	end

	local pinColor = getPinColor(userId)
	if pinColor == nil then
		return false, partsUsed
	end

	local torso = findBasePart(character, { "UpperTorso", "Torso" })
	if torso == nil then
		return false, partsUsed
	end

	local pin = createAccessoryPart(
		PIN_NAME,
		Vector3.new(0.06, 0.22, 0.22),
		pinColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	local offset = CFrame.new(
		-torso.Size.X * 0.24,
		torso.Size.Y * 0.24,
		-(torso.Size.Z * 0.5 + 0.04)
	) * CFrame.Angles(0, math.rad(90), 0)
	attachWeldedPart(character, torso, pin, offset)
	return true, partsUsed + 1
end

local function isNonRobuxItem(item: Config.CosmeticItemDef?): boolean
	if item == nil then
		return false
	end
	if item.placeholder ~= nil and item.placeholder.futureRobuxPrice > 0 then
		return false
	end
	return true
end

local AccessoryVisualService = {}

function AccessoryVisualService.getMaxPartsPerCharacter(): number
	return MAX_PARTS_PER_CHARACTER
end

function AccessoryVisualService.clearAccessories(character: Model): ()
	local toDestroy: { Instance } = {}
	for _, descendant in ipairs(character:GetDescendants()) do
		if string.sub(descendant.Name, 1, #ACCESSORY_PREFIX) == ACCESSORY_PREFIX then
			table.insert(toDestroy, descendant)
		end
	end
	for _, inst in ipairs(toDestroy) do
		if inst.Parent ~= nil then
			inst:Destroy()
		end
	end
end

function AccessoryVisualService.applyEquipped(player: Player): number
	local character = player.Character
	if character == nil then
		return 0
	end

	AccessoryVisualService.clearAccessories(character)

	local groupsApplied = 0
	local partsUsed = 0

	local catalog = getCosmeticCatalogService()
	if catalog ~= nil then
		local okEquipped, equipped = pcall(catalog.getEquippedCosmetics, player.UserId)
		if okEquipped and type(equipped) == "table" then
			local function resolveItem(category: string): Config.CosmeticItemDef?
				local cosmeticId = equipped[category]
				if type(cosmeticId) ~= "string" or #cosmeticId == 0 then
					return nil
				end
				local okItem, item = pcall(catalog.getItem, cosmeticId)
				if okItem and isNonRobuxItem(item) then
					return item
				end
				return nil
			end

			local bagItem = resolveItem("bag")
			if bagItem ~= nil then
				local applied, nextCount = applyBag(character, bagItem, partsUsed)
				partsUsed = nextCount
				if applied then
					groupsApplied += 1
				end
			end

			local hatItem = resolveItem("hat")
			if hatItem ~= nil then
				local applied, nextCount = applyHat(character, hatItem, partsUsed)
				partsUsed = nextCount
				if applied then
					groupsApplied += 1
				end
			end

			local shoesItem = resolveItem("shoes")
			if shoesItem ~= nil then
				local applied, nextCount = applyShoes(character, shoesItem, partsUsed)
				partsUsed = nextCount
				if applied then
					groupsApplied += 1
				end
			end

			local trailItem = resolveItem("trail")
			if trailItem ~= nil and applyTrail(character, trailItem) then
				groupsApplied += 1
			end
		end
	end

	local pinApplied, finalCount = applyPin(character, player.UserId, partsUsed)
	partsUsed = finalCount
	if pinApplied then
		groupsApplied += 1
	end

	character:SetAttribute("CimponAccessoryGroups", groupsApplied)
	character:SetAttribute("CimponAccessoryParts", partsUsed)
	return groupsApplied
end

local function onCharacterAdded(player: Player, character: Model): ()
	if
		findBasePart(character, { "UpperTorso", "Torso" }) == nil
		and findBasePart(character, { "Head" }) == nil
	then
		task.wait(0.1)
	end
	if player.Parent == nil or player.Character ~= character then
		return
	end
	AccessoryVisualService.applyEquipped(player)
end

local function bindPlayer(player: Player): ()
	if characterConns[player] ~= nil then
		return
	end

	characterConns[player] = player.CharacterAdded:Connect(function(character: Model)
		onCharacterAdded(player, character)
	end)

	local existingCharacter = player.Character
	if existingCharacter ~= nil then
		task.spawn(onCharacterAdded, player, existingCharacter)
	end
end

local function unbindPlayer(player: Player): ()
	local conn = characterConns[player]
	if conn ~= nil then
		conn:Disconnect()
		characterConns[player] = nil
	end
end

function AccessoryVisualService.start(): ()
	if started then
		return
	end
	started = true

	if playerAddedConn == nil then
		playerAddedConn = Players.PlayerAdded:Connect(bindPlayer)
	end
	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(unbindPlayer)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		bindPlayer(player)
	end
end

return AccessoryVisualService
