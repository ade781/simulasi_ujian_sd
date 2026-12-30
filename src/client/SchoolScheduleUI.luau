--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

local GUI_NAME = "SchoolScheduleGui"

local Colors = table.freeze({
	PillBg = Color3.fromRGB(26, 36, 30),
	PillBorder = SchoolPalette.Exterior.BatikCream,
	ClockText = Color3.fromRGB(246, 236, 208),
	SlotText = Color3.fromRGB(224, 234, 224),
	ProgressTrack = SchoolPalette.Exterior.BatikCream,
	ProgressFill = SchoolPalette.Exterior.MintWall,
	CourtyardText = Color3.fromRGB(250, 248, 242),
})

local COURTYARD_LABELS: { [string]: string } = table.freeze({
	upacara = "Lapangan: Upacara",
	olahraga = "Lapangan: Olahraga",
	pramuka = "Lapangan: Pramuka",
	none = "Lapangan: Bebas",
})

local COURTYARD_COLORS: { [string]: Color3 } = table.freeze({
	upacara = Color3.fromRGB(168, 52, 46),
	olahraga = Color3.fromRGB(44, 128, 76),
	pramuka = SchoolPalette.Activities.ScoutBrown,
	none = Color3.fromRGB(64, 76, 68),
})

local SchoolScheduleUI = {}

local screenGui: ScreenGui? = nil
local clockLabel: TextLabel? = nil
local slotLabel: TextLabel? = nil
local courtyardPill: Frame? = nil
local courtyardLabel: TextLabel? = nil
local progressFill: Frame? = nil
local scheduleConn: RBXScriptConnection? = nil
local lastSlotId: string? = nil

local function applyScheduleState(state: any, allowBell: boolean): ()
	if type(state) ~= "table" then
		return
	end

	local nextSlotId = if type(state.slotId) == "string" then state.slotId else nil
	if nextSlotId ~= nil then
		if allowBell and lastSlotId ~= nil and nextSlotId ~= lastSlotId then
			pcall(AudioController.playBellStart)
		end
		lastSlotId = nextSlotId
	end

	if clockLabel ~= nil and type(state.clockText) == "string" then
		clockLabel.Text = state.clockText
	end

	if slotLabel ~= nil and type(state.slotLabel) == "string" then
		slotLabel.Text = state.slotLabel
	end

	local owner = if type(state.courtyardOwner) == "string" then state.courtyardOwner else "none"
	if courtyardLabel ~= nil then
		courtyardLabel.Text = COURTYARD_LABELS[owner] or COURTYARD_LABELS.none
	end
	if courtyardPill ~= nil then
		courtyardPill.BackgroundColor3 = COURTYARD_COLORS[owner] or COURTYARD_COLORS.none
	end

	if progressFill ~= nil and type(state.slotProgress) == "number" then
		local ratio = if state.slotProgress == state.slotProgress
			then math.clamp(state.slotProgress, 0, 1)
			else 0
		progressFill.Size = UDim2.fromScale(ratio, 1)
	end
end

function SchoolScheduleUI.init(remotes: any): ()
	if screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end

	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	screenGui = gui

	local pill = Instance.new("Frame")
	pill.Name = "SchedulePill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, 10)
	pill.Size = UDim2.new(0.42, 0, 0, 48)
	pill.BackgroundColor3 = Colors.PillBg
	pill.BackgroundTransparency = 0.08
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(180, 48)
	sizeConstraint.MaxSize = Vector2.new(340, 48)
	sizeConstraint.Parent = pill

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0, 12)
	pillCorner.Parent = pill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = Colors.PillBorder
	pillStroke.Thickness = 1.2
	pillStroke.Transparency = 0.35
	pillStroke.Parent = pill

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(10, 4)
	content.Size = UDim2.new(1, -20, 1, -8)
	content.BackgroundTransparency = 1
	content.Parent = pill

	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.Position = UDim2.fromOffset(0, 0)
	topRow.Size = UDim2.new(1, 0, 0, 18)
	topRow.BackgroundTransparency = 1
	topRow.Parent = content

	local clock = Instance.new("TextLabel")
	clock.Name = "ClockLabel"
	clock.Position = UDim2.fromOffset(0, 0)
	clock.Size = UDim2.fromScale(0.45, 1)
	clock.BackgroundTransparency = 1
	clock.Text = "07:00 WIB"
	clock.TextColor3 = Colors.ClockText
	clock.TextSize = 13
	clock.Font = Enum.Font.GothamBold
	clock.TextXAlignment = Enum.TextXAlignment.Left
	clock.Parent = topRow
	clockLabel = clock

	local badge = Instance.new("Frame")
	badge.Name = "CourtyardPill"
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.fromScale(1, 0.5)
	badge.Size = UDim2.fromOffset(0, 18)
	badge.AutomaticSize = Enum.AutomaticSize.X
	badge.BackgroundColor3 = COURTYARD_COLORS.none
	badge.BorderSizePixel = 0
	badge.Parent = topRow
	courtyardPill = badge

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0, 9)
	badgeCorner.Parent = badge

	local badgePad = Instance.new("UIPadding")
	badgePad.PaddingLeft = UDim.new(0, 7)
	badgePad.PaddingRight = UDim.new(0, 7)
	badgePad.Parent = badge

	local badgeText = Instance.new("TextLabel")
	badgeText.Name = "CourtyardLabel"
	badgeText.Size = UDim2.fromOffset(0, 18)
	badgeText.AutomaticSize = Enum.AutomaticSize.X
	badgeText.BackgroundTransparency = 1
	badgeText.Text = COURTYARD_LABELS.none
	badgeText.TextColor3 = Colors.CourtyardText
	badgeText.TextSize = 10
	badgeText.Font = Enum.Font.GothamBold
	badgeText.Parent = badge
	courtyardLabel = badgeText

	local slot = Instance.new("TextLabel")
	slot.Name = "SlotLabel"
	slot.Position = UDim2.fromOffset(0, 20)
	slot.Size = UDim2.new(1, 0, 0, 17)
	slot.BackgroundTransparency = 1
	slot.Text = "Memuat jadwal sekolah..."
	slot.TextColor3 = Colors.SlotText
	slot.TextSize = 12
	slot.Font = Enum.Font.GothamMedium
	slot.TextXAlignment = Enum.TextXAlignment.Left
	slot.TextTruncate = Enum.TextTruncate.AtEnd
	slot.Parent = content
	slotLabel = slot

	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.Position = UDim2.new(0, 0, 1, -3)
	track.Size = UDim2.new(1, 0, 0, 3)
	track.BackgroundColor3 = Colors.ProgressTrack
	track.BackgroundTransparency = 0.78
	track.BorderSizePixel = 0
	track.Parent = pill

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.Position = UDim2.fromOffset(0, 0)
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Colors.ProgressFill
	fill.BorderSizePixel = 0
	fill.Parent = track
	progressFill = fill

	if type(remotes) == "table" then
		local scheduleChanged = remotes.ScheduleChanged
		if scheduleChanged ~= nil and scheduleChanged.OnClientEvent ~= nil then
			scheduleConn = scheduleChanged.OnClientEvent:Connect(function(state: any)
				applyScheduleState(state, true)
			end)
		end

		local getSchedule = remotes.GetSchoolSchedule
		if getSchedule ~= nil then
			task.spawn(function()
				local ok, initialState = RemoteInvokeHelper.invokeWithTimeout(
					getSchedule,
					10
				)
				if ok and gui.Parent ~= nil then
					applyScheduleState(initialState, false)
				end
			end)
		end
	end

	gui.Destroying:Connect(function()
		if scheduleConn ~= nil then
			scheduleConn:Disconnect()
			scheduleConn = nil
		end
		screenGui = nil
		clockLabel = nil
		slotLabel = nil
		courtyardPill = nil
		courtyardLabel = nil
		progressFill = nil
		lastSlotId = nil
	end)
end

return SchoolScheduleUI
