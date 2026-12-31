--!strict

local Players = game:GetService("Players")

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

local GUI_NAME = "SchoolScheduleGui"

local Colors = table.freeze({
	PillBg = Color3.fromRGB(17, 24, 28),
	PillBorder = Color3.fromRGB(30, 41, 59),
	ClockText = Color3.fromRGB(248, 250, 252),
	SlotText = Color3.fromRGB(226, 232, 240),
	SeparatorText = Color3.fromRGB(100, 116, 139),
	ProgressTrack = Color3.fromRGB(30, 41, 59),
	ProgressFill = Color3.fromRGB(15, 118, 110),
})

local COURTYARD_LABELS: { [string]: string } = table.freeze({
	upacara = "Lapangan: Upacara",
	olahraga = "Lapangan: Olahraga",
	pramuka = "Lapangan: Pramuka",
	none = "Lapangan: Bebas",
})

local COURTYARD_COLORS: { [string]: Color3 } = table.freeze({
	upacara = Color3.fromRGB(248, 113, 113),
	olahraga = Color3.fromRGB(52, 211, 153),
	pramuka = Color3.fromRGB(251, 191, 36),
	none = Color3.fromRGB(148, 163, 184),
})

local SchoolScheduleUI = {}

local screenGui: ScreenGui? = nil
local clockLabel: TextLabel? = nil
local slotLabel: TextLabel? = nil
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
		courtyardLabel.TextColor3 = COURTYARD_COLORS[owner] or COURTYARD_COLORS.none
	end

	if progressFill ~= nil and type(state.slotProgress) == "number" then
		local ratio = if state.slotProgress == state.slotProgress
			then math.clamp(state.slotProgress, 0, 1)
			else 0
		progressFill.Size = UDim2.fromScale(ratio, 1)
	end
end

function SchoolScheduleUI.setVisible(visible: boolean): ()
	if screenGui ~= nil then
		screenGui.Enabled = visible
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
	pill.Position = UDim2.new(0.5, 0, 0, 8)
	pill.Size = UDim2.fromOffset(0, 40)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = Colors.PillBg
	pill.BackgroundTransparency = 0.22
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(200, 40)
	sizeConstraint.MaxSize = Vector2.new(480, 42)
	sizeConstraint.Parent = pill

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(1, 0)
	pillCorner.Parent = pill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = Colors.PillBorder
	pillStroke.Thickness = 1
	pillStroke.Transparency = 0.2
	pillStroke.Parent = pill

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromOffset(0, 40)
	content.AutomaticSize = Enum.AutomaticSize.X
	content.BackgroundTransparency = 1
	content.Parent = pill

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = content

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.Parent = content

	local clock = Instance.new("TextLabel")
	clock.Name = "ClockLabel"
	clock.LayoutOrder = 1
	clock.Size = UDim2.fromOffset(0, 24)
	clock.AutomaticSize = Enum.AutomaticSize.X
	clock.BackgroundTransparency = 1
	clock.Text = "07:30 WIB"
	clock.TextColor3 = Colors.ClockText
	clock.TextSize = 12
	clock.Font = Enum.Font.GothamBold
	clock.Parent = content
	clockLabel = clock

	local sep1 = Instance.new("TextLabel")
	sep1.Name = "Sep1"
	sep1.LayoutOrder = 2
	sep1.Size = UDim2.fromOffset(6, 24)
	sep1.BackgroundTransparency = 1
	sep1.Text = "·"
	sep1.TextColor3 = Colors.SeparatorText
	sep1.TextSize = 14
	sep1.Font = Enum.Font.GothamBold
	sep1.Parent = content

	local slot = Instance.new("TextLabel")
	slot.Name = "SlotLabel"
	slot.LayoutOrder = 3
	slot.Size = UDim2.fromOffset(0, 24)
	slot.AutomaticSize = Enum.AutomaticSize.X
	slot.BackgroundTransparency = 1
	slot.Text = "Memuat jadwal..."
	slot.TextColor3 = Colors.SlotText
	slot.TextSize = 12
	slot.Font = Enum.Font.GothamMedium
	slot.TextTruncate = Enum.TextTruncate.AtEnd
	slot.Parent = content
	slotLabel = slot

	local slotConstraint = Instance.new("UISizeConstraint")
	slotConstraint.MaxSize = Vector2.new(180, 24)
	slotConstraint.Parent = slot

	local sep2 = Instance.new("TextLabel")
	sep2.Name = "Sep2"
	sep2.LayoutOrder = 4
	sep2.Size = UDim2.fromOffset(6, 24)
	sep2.BackgroundTransparency = 1
	sep2.Text = "·"
	sep2.TextColor3 = Colors.SeparatorText
	sep2.TextSize = 14
	sep2.Font = Enum.Font.GothamBold
	sep2.Parent = content

	local badgeText = Instance.new("TextLabel")
	badgeText.Name = "CourtyardLabel"
	badgeText.LayoutOrder = 5
	badgeText.Size = UDim2.fromOffset(0, 24)
	badgeText.AutomaticSize = Enum.AutomaticSize.X
	badgeText.BackgroundTransparency = 1
	badgeText.Text = COURTYARD_LABELS.none
	badgeText.TextColor3 = COURTYARD_COLORS.none
	badgeText.TextSize = 12
	badgeText.Font = Enum.Font.GothamBold
	badgeText.Parent = content
	courtyardLabel = badgeText

	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.AnchorPoint = Vector2.new(0, 1)
	track.Position = UDim2.fromScale(0, 1)
	track.Size = UDim2.new(1, 0, 0, 2)
	track.BackgroundColor3 = Colors.ProgressTrack
	track.BackgroundTransparency = 0.4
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
				local ok, initialState = RemoteInvokeHelper.invokeWithTimeout(getSchedule, 10)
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
		courtyardLabel = nil
		progressFill = nil
		lastSlotId = nil
	end)
end

return SchoolScheduleUI
