--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local LockerRoomBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local MODEL_NAME = "StudentLockers"
local LOCKER_COUNT = 6

-- South courtyard corridor placement facing North (-Z) toward players arriving from main gate.
-- Footprints: X = -7.54..-4.46, Z = 5.57..6.11 (base Y = 0.00..1.79 m).
-- Clear of CeremonyPodium (Z<=-4.55), ceremony rows (Z<=3.2), GateConcreteApron (Z<=2.17),
-- PapanPengumuman (X>=-3.35, Z<=4.69), PlanterEastSouth (X>=-1.03), GazeboPerpus (Z>=7.42),
-- CreatorMonument_Perpustakaan (X=-9.30, Z=7.75), Perpustakaan (Z>=10.29),
-- TiangBendera (X=-10.74, Z=1.58), and Ruang Guru / Kelas 6 stairs (X<=-11.0).
local BANK_CENTER_X_M = -6.00
local BANK_CENTER_Z_M = 5.85
local BANK_YAW_RAD = 0

local SLOT_W_M = 0.48
local SLOT_GAP_M = 0.02
local BANK_BODY_D_M = 0.44
local DOOR_THICK_M = 0.03
local PLINTH_H_M = 0.10
local BODY_H_M = 1.62
local TOP_TRIM_H_M = 0.07

local DEFAULT_OWNER_TEXT = "Kosong"
local DEFAULT_TROPHY_COUNT = 0
local BODY_COLOR = Color3.fromRGB(218, 224, 230)
local HANDLE_COLOR = Color3.fromRGB(232, 236, 240)
local SLOT_BADGE_BG = Color3.fromRGB(226, 232, 240)

local function getDefaultDoorColor(slotIndex: number): Color3
	if slotIndex % 2 == 1 then
		return SchoolPalette.UIv4.PrimaryTeal
	end
	return SchoolPalette.UIv4.PrimaryIndigo
end

local function formatTrophyText(trophyCount: number): string
	return string.format("🏆 %d", math.max(0, math.floor(trophyCount)))
end

local function buildLockerLabelGui(door: Part, slotIndex: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LockerLabelGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.LightInfluence = 0.2
	gui.AlwaysOnTop = false
	gui.Parent = door

	local card = Instance.new("Frame")
	card.Name = "CardFrame"
	card.Size = UDim2.fromScale(0.86, 0.46)
	card.Position = UDim2.fromScale(0.07, 0.14)
	card.BackgroundColor3 = SchoolPalette.UIv4.CreamCard
	card.BorderSizePixel = 0
	card.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.10, 0)
	corner.Parent = card

	local slotBadge = Instance.new("TextLabel")
	slotBadge.Name = "SlotBadge"
	slotBadge.Size = UDim2.fromScale(1, 0.26)
	slotBadge.Position = UDim2.fromScale(0, 0)
	slotBadge.BackgroundColor3 = SLOT_BADGE_BG
	slotBadge.BorderSizePixel = 0
	slotBadge.Font = Enum.Font.GothamBold
	slotBadge.Text = string.format("LOKER #%d", slotIndex)
	slotBadge.TextColor3 = SchoolPalette.UIv4.SlateText
	slotBadge.TextScaled = true
	slotBadge.TextWrapped = true
	slotBadge.Parent = card

	local ownerLabel = Instance.new("TextLabel")
	ownerLabel.Name = "OwnerLabel"
	ownerLabel.Size = UDim2.fromScale(0.92, 0.36)
	ownerLabel.Position = UDim2.fromScale(0.04, 0.29)
	ownerLabel.BackgroundTransparency = 1
	ownerLabel.Font = Enum.Font.GothamBold
	ownerLabel.Text = DEFAULT_OWNER_TEXT
	ownerLabel.TextColor3 = SchoolPalette.UIv4.SlateText
	ownerLabel.TextScaled = true
	ownerLabel.TextWrapped = true
	ownerLabel.Parent = card

	local trophyLabel = Instance.new("TextLabel")
	trophyLabel.Name = "TrophyLabel"
	trophyLabel.Size = UDim2.fromScale(0.92, 0.30)
	trophyLabel.Position = UDim2.fromScale(0.04, 0.66)
	trophyLabel.BackgroundTransparency = 1
	trophyLabel.Font = Enum.Font.GothamBold
	trophyLabel.Text = formatTrophyText(DEFAULT_TROPHY_COUNT)
	trophyLabel.TextColor3 = SchoolPalette.UIv4.QuestWeekly
	trophyLabel.TextScaled = true
	trophyLabel.TextWrapped = true
	trophyLabel.Parent = card

	return gui
end

local function findLockersModel(parent: Instance): Model?
	if parent.Name == MODEL_NAME and parent:IsA("Model") then
		return parent
	end
	local child = parent:FindFirstChild(MODEL_NAME)
	if child and child:IsA("Model") then
		return child
	end
	local desc = parent:FindFirstChild(MODEL_NAME, true)
	if desc and desc:IsA("Model") then
		return desc
	end
	return nil
end

-- Builds a lightweight 6-slot student locker bank (20 Parts total: 1 plinth, 1 top trim,
-- and 3 Parts per locker: Body, Door, Handle). Idempotent on `parent`.
function LockerRoomBuilder.build(parent: Instance): Model
	local existing = parent:FindFirstChild(MODEL_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("StudentLockers", true)
	model:SetAttribute("LandmarkInfo", "Deretan Loker Siswa SD Negeri Cimpon (6 Slot)")

	local totalSpanM = LOCKER_COUNT * SLOT_W_M + (LOCKER_COUNT - 1) * SLOT_GAP_M
	local halfSpanM = totalSpanM / 2
	local bodyZ1 = -BANK_BODY_D_M / 2
	local bodyZ2 = BANK_BODY_D_M / 2

	-- Part 1: Shared concrete plinth base
	local basePlinth = MapUtils.makeBoxM(
		model,
		"BasePlinth",
		-halfSpanM - 0.04,
		bodyZ1 - 0.04,
		halfSpanM + 0.04,
		bodyZ2 + 0.02,
		0,
		PLINTH_H_M,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Part 2: Shared top trim/roof strip
	local topTrim = MapUtils.makeBoxM(
		model,
		"TopTrim",
		-halfSpanM - 0.05,
		bodyZ1 - 0.06,
		halfSpanM + 0.05,
		bodyZ2 + 0.04,
		PLINTH_H_M + BODY_H_M,
		TOP_TRIM_H_M,
		SchoolPalette.UIv4.PrimaryTeal,
		Enum.Material.SmoothPlastic,
		true
	)
	topTrim.CastShadow = false

	-- Parts 3..20: 6 locker slots (Body + Door + Handle each = 18 Parts)
	for i = 1, LOCKER_COUNT do
		local slotModel = Instance.new("Model")
		slotModel.Name = string.format("Locker_%d", i)
		slotModel:SetAttribute("LockerSlotIndex", i)
		slotModel.Parent = model

		local x1 = -halfSpanM + (i - 1) * (SLOT_W_M + SLOT_GAP_M)
		local x2 = x1 + SLOT_W_M

		MapUtils.makeBoxM(
			slotModel,
			"Body",
			x1,
			bodyZ1,
			x2,
			bodyZ2,
			PLINTH_H_M,
			BODY_H_M,
			BODY_COLOR,
			Enum.Material.SmoothPlastic,
			true
		)

		local door = MapUtils.makeBoxM(
			slotModel,
			"Door",
			x1 + 0.02,
			bodyZ1 - DOOR_THICK_M,
			x2 - 0.02,
			bodyZ1,
			PLINTH_H_M + 0.03,
			BODY_H_M - 0.06,
			getDefaultDoorColor(i),
			Enum.Material.SmoothPlastic,
			false
		)
		door.CastShadow = false
		door:SetAttribute("LockerSlotIndex", i)

		local handle = MapUtils.makeBoxM(
			slotModel,
			"Handle",
			x2 - 0.09,
			bodyZ1 - DOOR_THICK_M - 0.02,
			x2 - 0.055,
			bodyZ1 - DOOR_THICK_M,
			PLINTH_H_M + 0.72,
			0.14,
			HANDLE_COLOR,
			SchoolPalette.Materials.Aluminum,
			false
		)
		handle.CastShadow = false

		buildLockerLabelGui(door, i)

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LockerPrompt"
		prompt.ActionText = "Buka Loker"
		prompt.ObjectText = string.format("Loker Siswa #%d", i)
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = door
	end

	-- Pivot from local ground origin (0, 0, 0) into courtyard before assigning PrimaryPart.
	model.WorldPivot = CFrame.identity
	model:PivotTo(
		CFrame.new(BANK_CENTER_X_M * STUDS_PER_METER, 0, BANK_CENTER_Z_M * STUDS_PER_METER)
			* CFrame.Angles(0, BANK_YAW_RAD, 0)
	)
	model.PrimaryPart = basePlinth
	model.Parent = parent

	return model
end

-- Updates a locker slot's displayed owner name, trophy count, and optional door tint
-- without creating any new Parts.
function LockerRoomBuilder.updateLockerDisplay(
	parent: Instance,
	slotIndex: number,
	ownerName: string?,
	trophyCount: number,
	themeColor: Color3?
): ()
	if slotIndex < 1 or slotIndex > LOCKER_COUNT or slotIndex % 1 ~= 0 then
		return
	end

	local model = findLockersModel(parent)
	if model == nil then
		return
	end

	local slotModel = model:FindFirstChild(string.format("Locker_%d", slotIndex))
	if slotModel == nil then
		return
	end

	local door = slotModel:FindFirstChild("Door")
	if door == nil or not door:IsA("BasePart") then
		return
	end

	local isVacant = ownerName == nil or ownerName == ""
	local gui = door:FindFirstChild("LockerLabelGui")
	if gui and gui:IsA("SurfaceGui") then
		local ownerLabel = gui:FindFirstChild("OwnerLabel", true)
		if ownerLabel and ownerLabel:IsA("TextLabel") then
			ownerLabel.Text = if isVacant then DEFAULT_OWNER_TEXT else (ownerName :: string)
		end

		local trophyLabel = gui:FindFirstChild("TrophyLabel", true)
		if trophyLabel and trophyLabel:IsA("TextLabel") then
			trophyLabel.Text = formatTrophyText(trophyCount)
		end
	end

	if themeColor ~= nil then
		door.Color = themeColor
	elseif isVacant then
		door.Color = getDefaultDoorColor(slotIndex)
	end
end

return LockerRoomBuilder
