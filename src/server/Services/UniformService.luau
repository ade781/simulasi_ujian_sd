--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type EconomyServiceLike = {
	getProfile: (userId: number) -> Types.EconomyProfile?,
}

local ACCENT_PART_NAME = "SDUniformAccent"
local DEFAULT_UNIFORM_ID: Types.UniformId = "merah_putih"

local TOP_PART_NAMES: { string } = {
	"UpperTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"Torso",
}

local BOTTOM_PART_NAMES: { string } = {
	"LowerTorso",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"Left Leg",
	"Right Leg",
}

local UNIFORM_BY_ID: { [string]: Config.UniformDef } = {}
for _, def in ipairs(Config.UNIFORMS) do
	UNIFORM_BY_ID[def.id] = def
end

local UniformService = {}

local started = false
local economyService: EconomyServiceLike? = nil
local characterConns: { [Player]: RBXScriptConnection } = {}

local function rgbToColor3(rgb: Config.RgbColor): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function getEconomyService(): EconomyServiceLike?
	if economyService ~= nil then
		return economyService
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleScript = parent:FindFirstChild("EconomyService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if ok and type(loaded) == "table" and type((loaded :: any).getProfile) == "function" then
		economyService = loaded :: EconomyServiceLike
		return economyService
	end

	return nil
end

local function resolveEquippedUniform(player: Player): Types.UniformId
	local economy = getEconomyService()
	if economy ~= nil then
		local ok, profile = pcall(economy.getProfile, player.UserId)
		if ok and type(profile) == "table" then
			local equipped = (profile :: Types.EconomyProfile).equippedUniform
			if type(equipped) == "string" and UNIFORM_BY_ID[equipped] ~= nil then
				return equipped :: Types.UniformId
			end
		end
	end
	return DEFAULT_UNIFORM_ID
end

local function removeExistingAccents(character: Model): ()
	for _, child in ipairs(character:GetChildren()) do
		if child.Name == ACCENT_PART_NAME then
			child:Destroy()
		end
	end
end

local function applyBodyAndClothingTint(character: Model, topColor: Color3, bottomColor: Color3): ()
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	if bodyColors == nil then
		local created = Instance.new("BodyColors")
		created.Parent = character
		bodyColors = created
	end

	if bodyColors ~= nil then
		bodyColors.TorsoColor3 = topColor
		bodyColors.LeftArmColor3 = topColor
		bodyColors.RightArmColor3 = topColor
		bodyColors.LeftLegColor3 = bottomColor
		bodyColors.RightLegColor3 = bottomColor
	end

	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Shirt") then
			child.Color3 = topColor
		elseif child:IsA("Pants") then
			child.Color3 = bottomColor
		end
	end

	for _, partName in ipairs(TOP_PART_NAMES) do
		local part = character:FindFirstChild(partName)
		if part ~= nil and part:IsA("BasePart") then
			part.Color = topColor
		end
	end

	for _, partName in ipairs(BOTTOM_PART_NAMES) do
		local part = character:FindFirstChild(partName)
		if part ~= nil and part:IsA("BasePart") then
			part.Color = bottomColor
		end
	end
end

local function attachAccent(character: Model, uniformId: Types.UniformId, accentColor: Color3): ()
	removeExistingAccents(character)

	local torsoInst = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torsoInst == nil or not torsoInst:IsA("BasePart") then
		return
	end

	local torso = torsoInst :: BasePart
	local accentPart = Instance.new("Part")
	accentPart.Name = ACCENT_PART_NAME
	accentPart.Material = Enum.Material.Fabric
	accentPart.Color = accentColor
	accentPart.CanCollide = false
	accentPart.CanQuery = false
	accentPart.CanTouch = false
	accentPart.CastShadow = false
	accentPart.Massless = true
	accentPart.Anchored = false
	accentPart.TopSurface = Enum.SurfaceType.Smooth
	accentPart.BottomSurface = Enum.SurfaceType.Smooth

	local thickness = 0.08
	local yOffset: number
	if uniformId == "pramuka" then
		-- Scout neckerchief band across the upper chest
		accentPart.Size = Vector3.new(math.min(torso.Size.X * 0.72, 1.35), 0.34, thickness)
		yOffset = torso.Size.Y * 0.32
	else
		-- Lightweight SD school necktie on the front of the torso
		accentPart.Size = Vector3.new(0.24, math.min(torso.Size.Y * 0.65, 1.05), thickness)
		yOffset = torso.Size.Y * 0.08
	end

	local frontOffset = -(torso.Size.Z * 0.5 + thickness * 0.5)
	accentPart.CFrame = torso.CFrame * CFrame.new(0, yOffset, frontOffset)

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = accentPart
	weld.Parent = accentPart

	accentPart.Parent = character
end

function UniformService.getUniformDef(uniformId: string): Config.UniformDef?
	if type(uniformId) ~= "string" then
		return nil
	end
	return UNIFORM_BY_ID[uniformId]
end

function UniformService.applyUniform(player: Player, uniformId: Types.UniformId): boolean
	local uniformDef = UNIFORM_BY_ID[uniformId]
	if uniformDef == nil then
		return false
	end

	local character = player.Character
	if character == nil then
		return false
	end

	local topColor = rgbToColor3(uniformDef.top)
	local bottomColor = rgbToColor3(uniformDef.bottom)
	local accentColor = rgbToColor3(uniformDef.accent)

	applyBodyAndClothingTint(character, topColor, bottomColor)
	attachAccent(character, uniformId, accentColor)
	character:SetAttribute("EquippedUniform", uniformDef.id)
	character:SetAttribute("CosmeticUniformSyncedAt", os.time())

	return true
end

local function onCharacterAdded(player: Player, character: Model): ()
	-- Wait briefly for rig parts (UpperTorso/Torso) to finish parenting on spawn
	if
		character:FindFirstChild("UpperTorso") == nil
		and character:FindFirstChild("Torso") == nil
	then
		task.wait(0.1)
	end
	if player.Parent == nil or player.Character ~= character then
		return
	end

	local equipped = resolveEquippedUniform(player)
	UniformService.applyUniform(player, equipped)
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

function UniformService.start(): ()
	if started then
		return
	end
	started = true

	for _, player in ipairs(Players:GetPlayers()) do
		bindPlayer(player)
	end

	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(unbindPlayer)
end

return UniformService
