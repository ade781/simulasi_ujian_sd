--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

local MinimapUI = {}

type LandmarkPin = {
	name: string,
	x: number,
	z: number,
	color: Color3,
	labelOffset: Vector2,
	labelAnchor: Vector2,
}

type RoadSegment = {
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	widthM: number,
	color: Color3,
}

local GUI_NAME = "MinimapGui"
local MIN_TOUCH_SIZE = 44
local TOGGLE_WIDTH = 74
local MAP_WIDTH_PX = 240
local MAP_HEIGHT_PX = 236
local UPDATE_INTERVAL_SEC = 1 / 6

local BOUNDS = Config.EXPANSION_BOUNDS_M
local STUDS_PER_METER = Config.STUDS_PER_METER
local X_SPAN = BOUNDS.xMax - BOUNDS.xMin
local Z_SPAN = BOUNDS.zMax - BOUNDS.zMin

local Colors = table.freeze({
	PanelBg = Color3.fromRGB(26, 38, 32),
	PanelBorder = Color3.fromRGB(116, 174, 136),
	ButtonOpenBg = Color3.fromRGB(38, 118, 72),
	ButtonCloseBg = Color3.fromRGB(156, 46, 46),
	ButtonText = Color3.fromRGB(255, 255, 255),
	MapGround = Color3.fromRGB(220, 232, 210),
	RoadAsphalt = Color3.fromRGB(82, 86, 90),
	RoadAlley = Color3.fromRGB(124, 126, 122),
	RoadMarking = Color3.fromRGB(238, 224, 152),
	TitleText = Color3.fromRGB(238, 246, 240),
	LabelText = Color3.fromRGB(24, 32, 28),
	LabelStroke = Color3.fromRGB(248, 250, 246),
	PlayerDot = Color3.fromRGB(37, 99, 235),
	PlayerStroke = Color3.fromRGB(255, 255, 255),
})

local ROAD_SEGMENTS: { RoadSegment } = {
	-- J1: Jalan Depan SDN Cimpon south extension
	{
		name = "J1",
		x1 = 2.855,
		z1 = 36.0,
		x2 = 2.855,
		z2 = 95.5,
		widthM = 4.57,
		color = Colors.RoadAsphalt,
	},
	-- J2: Jl. Samas Kretek arterial road
	{
		name = "J2",
		x1 = -52.0,
		z1 = 99.0,
		x2 = 132.0,
		z2 = 99.0,
		widthM = 7.0,
		color = Colors.RoadAsphalt,
	},
	-- G1: Gang Masjid concrete alley
	{
		name = "G1",
		x1 = 61.95,
		z1 = 95.5,
		x2 = 65.05,
		z2 = 55.0,
		widthM = 2.9,
		color = Colors.RoadAlley,
	},
}

local LANDMARKS: { LandmarkPin } = {
	{
		name = "SDN Cimpon",
		x = -12.0,
		z = 0.0,
		color = Color3.fromRGB(38, 138, 72),
		labelOffset = Vector2.new(0, -11),
		labelAnchor = Vector2.new(0.5, 1),
	},
	{
		name = "Masjid Darussalam",
		x = 55.55,
		z = 44.05,
		color = Color3.fromRGB(20, 140, 118),
		labelOffset = Vector2.new(0, -10),
		labelAnchor = Vector2.new(0.5, 1),
	},
	{
		name = "Toko Mbak Sati (Proyek)",
		x = 73.4,
		z = 82.0,
		color = Color3.fromRGB(218, 136, 20),
		labelOffset = Vector2.new(6, -12),
		labelAnchor = Vector2.new(0.5, 1),
	},
	{
		name = "Nana Pancing",
		x = 98.0,
		z = 87.5,
		color = Color3.fromRGB(36, 114, 198),
		labelOffset = Vector2.new(6, 7),
		labelAnchor = Vector2.new(0.5, 0),
	},
	{
		name = "Mie Ayam",
		x = 44.7,
		z = 86.2,
		color = Color3.fromRGB(208, 62, 56),
		labelOffset = Vector2.new(-7, -5),
		labelAnchor = Vector2.new(1, 0.5),
	},
	{
		name = "Jl. Samas",
		x = 40.0,
		z = 99.0,
		color = Color3.fromRGB(70, 74, 80),
		labelOffset = Vector2.new(0, 8),
		labelAnchor = Vector2.new(0.5, 0),
	},
	{
		name = "Gang Masjid",
		x = 63.5,
		z = 75.0,
		color = Color3.fromRGB(116, 108, 92),
		labelOffset = Vector2.new(-7, -2),
		labelAnchor = Vector2.new(1, 0.5),
	},
	{
		name = "Kolam Pancing Nana",
		x = 98.0,
		z = 106.5,
		color = SchoolPalette.UIv5.WaterDeep,
		labelOffset = Vector2.new(-6, 8),
		labelAnchor = Vector2.new(1, 0),
	},
	{
		name = "Sudut Klub",
		x = -1.48,
		z = -15.70,
		color = SchoolPalette.UIv5.ClubSains,
		labelOffset = Vector2.new(6, -8),
		labelAnchor = Vector2.new(0, 1),
	},
	{
		name = "Balai Dusun",
		x = 48.0,
		z = 122.0,
		color = SchoolPalette.UIv6.HallWood,
		labelOffset = Vector2.new(0, 7),
		labelAnchor = Vector2.new(0.5, 0),
	},
	{
		name = "Taman Bermain",
		x = 136.0,
		z = 122.0,
		color = SchoolPalette.UIv6.PlaygroundGreen,
		labelOffset = Vector2.new(0, 7),
		labelAnchor = Vector2.new(0.5, 0),
	},
	{
		name = "Sawah Besar",
		x = 150.0,
		z = 76.0,
		color = SchoolPalette.UIv6.CropGrow,
		labelOffset = Vector2.new(4, -8),
		labelAnchor = Vector2.new(1, 1),
	},
	{
		name = "Kebun Sekolah",
		x = 12.5,
		z = 30.2,
		color = SchoolPalette.UIv6.CropReady,
		labelOffset = Vector2.new(7, 0),
		labelAnchor = Vector2.new(0, 0.5),
	},
	{
		name = "Koperasi",
		x = -9.5,
		z = 8.2,
		color = SchoolPalette.UIv6.KoperasiTeal,
		labelOffset = Vector2.new(-6, 7),
		labelAnchor = Vector2.new(1, 0),
	},
}

local DRAMA_NODE_COORDS: { [string]: Vector2 } = table.freeze({
	taman_ayunan = Vector2.new(141.50, 122.00),
	j2_pertigaan = Vector2.new(2.85, 99.00),
	kebun_sekolah = Vector2.new(12.50, 28.00),
	sawah_jalan_masuk = Vector2.new(150.00, 92.50),
	balai_dusun_depan = Vector2.new(48.00, 116.50),
	sd_gate_road = Vector2.new(2.85, -0.30),
})

local screenGui: ScreenGui? = nil
local panelFrame: Frame? = nil
local toggleBtn: TextButton? = nil
local playerDot: Frame? = nil
local dramaDot: TextLabel? = nil
local weatherBadgeFrame: Frame? = nil
local weatherBadgeDot: Frame? = nil
local weatherBadgeLabel: TextLabel? = nil
local weatherText = "Cerah"
local weatherIsRaining = false
local heartbeatConn: RBXScriptConnection? = nil
local dramaConn: RBXScriptConnection? = nil
local isExpanded = false
local isHudVisible = true

local function worldMetersToPixel(xm: number, zm: number): Vector2
	local u = math.clamp((xm - BOUNDS.xMin) / X_SPAN, 0, 1)
	local v = math.clamp((zm - BOUNDS.zMin) / Z_SPAN, 0, 1)
	return Vector2.new(u * MAP_WIDTH_PX, v * MAP_HEIGHT_PX)
end

local function addCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
end

local function addRoadStrip(parent: Frame, road: RoadSegment)
	local p1 = worldMetersToPixel(road.x1, road.z1)
	local p2 = worldMetersToPixel(road.x2, road.z2)
	local delta = p2 - p1
	local lengthPx = delta.Magnitude
	local mid = (p1 + p2) * 0.5
	local widthPx = math.max(3, math.round(road.widthM * (MAP_WIDTH_PX / X_SPAN)))
	local angleDeg = math.deg(math.atan2(delta.Y, delta.X))

	local strip = Instance.new("Frame")
	strip.Name = "Road_" .. road.name
	strip.AnchorPoint = Vector2.new(0.5, 0.5)
	strip.Position = UDim2.fromOffset(mid.X, mid.Y)
	strip.Size = UDim2.fromOffset(math.max(lengthPx, 1), widthPx)
	strip.Rotation = angleDeg
	strip.BackgroundColor3 = road.color
	strip.BorderSizePixel = 0
	strip.ZIndex = 2
	strip.Parent = parent

	if road.name == "J2" then
		local centerLine = Instance.new("Frame")
		centerLine.Name = "CenterLine"
		centerLine.AnchorPoint = Vector2.new(0.5, 0.5)
		centerLine.Position = UDim2.fromScale(0.5, 0.5)
		centerLine.Size = UDim2.new(0.96, 0, 0, 1)
		centerLine.BackgroundColor3 = Colors.RoadMarking
		centerLine.BackgroundTransparency = 0.25
		centerLine.BorderSizePixel = 0
		centerLine.ZIndex = 3
		centerLine.Parent = strip
	end
end

local function addLandmarkPin(parent: Frame, pin: LandmarkPin)
	local pos = worldMetersToPixel(pin.x, pin.z)

	local dot = Instance.new("Frame")
	dot.Name = "Pin_" .. pin.name
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromOffset(pos.X, pos.Y)
	dot.Size = UDim2.fromOffset(9, 9)
	dot.BackgroundColor3 = pin.color
	dot.BorderSizePixel = 0
	dot.ZIndex = 6
	addCorner(dot, 99)
	addStroke(dot, Colors.PlayerStroke, 1.5, 0)
	dot.Parent = parent

	local label = Instance.new("TextLabel")
	label.Name = "Label_" .. pin.name
	label.AnchorPoint = pin.labelAnchor
	label.Position = UDim2.fromOffset(pos.X + pin.labelOffset.X, pos.Y + pin.labelOffset.Y)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.Size = UDim2.fromOffset(0, 0)
	label.BackgroundTransparency = 1
	label.Text = pin.name
	label.TextColor3 = Colors.LabelText
	label.TextStrokeColor3 = Colors.LabelStroke
	label.TextStrokeTransparency = 0.15
	label.TextSize = 9
	label.Font = Enum.Font.GothamBold
	label.ZIndex = 7
	label.Parent = parent
end

local function refreshToggleVisual()
	if panelFrame then
		panelFrame.Visible = isExpanded
	end
	if toggleBtn then
		toggleBtn.Text = if isExpanded then "Tutup" else "Peta"
		toggleBtn.BackgroundColor3 = if isExpanded
			then Colors.ButtonCloseBg
			else Colors.ButtonOpenBg
	end
end

local function updatePlayerDot()
	if not playerDot or not isExpanded or not isHudVisible then
		return
	end
	local localPlayer = Players.LocalPlayer
	local char = localPlayer and localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local xm = root.Position.X / STUDS_PER_METER
		local zm = root.Position.Z / STUDS_PER_METER
		local pos = worldMetersToPixel(xm, zm)
		playerDot.Position = UDim2.fromOffset(pos.X, pos.Y)
		playerDot.Visible = true
	else
		playerDot.Visible = false
	end
end

local function applyWeatherBadgeVisual()
	if weatherBadgeLabel then
		weatherBadgeLabel.Text = weatherText
	end
	local accent = if weatherIsRaining
		then SchoolPalette.UIv5.WeatherHujan
		else SchoolPalette.UIv5.WeatherCerah
	if weatherBadgeDot then
		weatherBadgeDot.BackgroundColor3 = accent
	end
	if weatherBadgeFrame then
		weatherBadgeFrame.BackgroundColor3 = if weatherIsRaining
			then Color3.fromRGB(22, 42, 74)
			else Colors.PanelBg
	end
end

local function updateDramaMarker(payload: any)
	if not dramaDot then
		return
	end
	if type(payload) ~= "table" or payload.active ~= true then
		dramaDot.Visible = false
		return
	end
	local nodeId = if type(payload.nodeId) == "string" then payload.nodeId else ""
	local coords = DRAMA_NODE_COORDS[nodeId]
	if not coords then
		dramaDot.Visible = false
		return
	end
	local pos = worldMetersToPixel(coords.X, coords.Y)
	dramaDot.Position = UDim2.fromOffset(pos.X, pos.Y)
	dramaDot.Visible = true
end

function MinimapUI.setDramaMarker(payload: any): ()
	updateDramaMarker(payload)
end

function MinimapUI.setWeatherBadge(label: string, isRaining: boolean?)
	weatherText = if label ~= "" then label else "Cerah"
	weatherIsRaining = isRaining == true
	applyWeatherBadgeVisual()
end

function MinimapUI.setVisible(visible: boolean)
	isHudVisible = visible
	if screenGui then
		screenGui.Enabled = visible
	end
	if visible then
		updatePlayerDot()
	end
end

function MinimapUI.init(remotes: any?)
	if screenGui and screenGui.Parent then
		return
	end

	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.IgnoreGuiInset = false
	gui.Enabled = isHudVisible
	gui.Parent = playerGui
	screenGui = gui

	-- Positioned directly beneath ReportUI's top-right bar (y=10, h=44)
	local anchor = Instance.new("Frame")
	anchor.Name = "MinimapAnchor"
	anchor.AnchorPoint = Vector2.new(1, 0)
	anchor.Position = UDim2.new(1, -12, 0, 62)
	anchor.Size = UDim2.fromOffset(MAP_WIDTH_PX + 16, 0)
	anchor.AutomaticSize = Enum.AutomaticSize.Y
	anchor.BackgroundTransparency = 1
	anchor.Parent = gui

	local anchorLayout = Instance.new("UIListLayout")
	anchorLayout.FillDirection = Enum.FillDirection.Vertical
	anchorLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	anchorLayout.SortOrder = Enum.SortOrder.LayoutOrder
	anchorLayout.Padding = UDim.new(0, 6)
	anchorLayout.Parent = anchor

	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.LayoutOrder = 1
	topRow.AutomaticSize = Enum.AutomaticSize.X
	topRow.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
	topRow.BackgroundTransparency = 1
	topRow.Parent = anchor

	local topRowLayout = Instance.new("UIListLayout")
	topRowLayout.FillDirection = Enum.FillDirection.Horizontal
	topRowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	topRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topRowLayout.Padding = UDim.new(0, 6)
	topRowLayout.Parent = topRow

	local weatherPill = Instance.new("Frame")
	weatherPill.Name = "WeatherBadge"
	weatherPill.LayoutOrder = 1
	weatherPill.AutomaticSize = Enum.AutomaticSize.X
	weatherPill.Size = UDim2.fromOffset(0, 26)
	weatherPill.BackgroundColor3 = Colors.PanelBg
	weatherPill.BackgroundTransparency = 0.14
	weatherPill.BorderSizePixel = 0
	addCorner(weatherPill, 13)
	addStroke(weatherPill, Colors.PanelBorder, 1, 0.3)
	weatherPill.Parent = topRow
	weatherBadgeFrame = weatherPill

	local weatherPad = Instance.new("UIPadding")
	weatherPad.PaddingLeft = UDim.new(0, 8)
	weatherPad.PaddingRight = UDim.new(0, 8)
	weatherPad.Parent = weatherPill

	local weatherLayout = Instance.new("UIListLayout")
	weatherLayout.FillDirection = Enum.FillDirection.Horizontal
	weatherLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	weatherLayout.Padding = UDim.new(0, 5)
	weatherLayout.Parent = weatherPill

	local weatherDot = Instance.new("Frame")
	weatherDot.Name = "Dot"
	weatherDot.LayoutOrder = 1
	weatherDot.Size = UDim2.fromOffset(7, 7)
	weatherDot.BackgroundColor3 = SchoolPalette.UIv5.WeatherCerah
	weatherDot.BorderSizePixel = 0
	addCorner(weatherDot, 99)
	weatherDot.Parent = weatherPill
	weatherBadgeDot = weatherDot

	local weatherLabel = Instance.new("TextLabel")
	weatherLabel.Name = "Label"
	weatherLabel.LayoutOrder = 2
	weatherLabel.AutomaticSize = Enum.AutomaticSize.X
	weatherLabel.Size = UDim2.fromScale(0, 1)
	weatherLabel.BackgroundTransparency = 1
	weatherLabel.Text = weatherText
	weatherLabel.TextColor3 = Colors.TitleText
	weatherLabel.TextSize = 11
	weatherLabel.Font = Enum.Font.GothamBold
	weatherLabel.Parent = weatherPill
	weatherBadgeLabel = weatherLabel
	applyWeatherBadgeVisual()

	local btn = Instance.new("TextButton")
	btn.Name = "MinimapToggle"
	btn.LayoutOrder = 2
	btn.Size = UDim2.fromOffset(TOGGLE_WIDTH, MIN_TOUCH_SIZE)
	btn.BackgroundColor3 = Colors.ButtonOpenBg
	btn.Text = "Peta"
	btn.TextColor3 = Colors.ButtonText
	btn.TextSize = 14
	btn.Font = Enum.Font.GothamBold
	btn.AutoButtonColor = true
	addCorner(btn, 10)
	addStroke(btn, Colors.PanelBorder, 1.5, 0.2)
	btn.Parent = topRow
	toggleBtn = btn

	local panel = Instance.new("Frame")
	panel.Name = "MinimapPanel"
	panel.LayoutOrder = 2
	panel.Size = UDim2.fromOffset(MAP_WIDTH_PX + 16, MAP_HEIGHT_PX + 34)
	panel.BackgroundColor3 = Colors.PanelBg
	panel.BackgroundTransparency = 0.06
	panel.BorderSizePixel = 0
	panel.Visible = false
	addCorner(panel, 12)
	addStroke(panel, Colors.PanelBorder, 1.5, 0.2)
	panel.Parent = anchor
	panelFrame = panel

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Position = UDim2.fromOffset(10, 6)
	header.Size = UDim2.new(1, -20, 0, 18)
	header.BackgroundTransparency = 1
	header.Text = "Peta Dusun Cimpon  (U ↑)"
	header.TextColor3 = Colors.TitleText
	header.TextSize = 11
	header.Font = Enum.Font.GothamBold
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.Parent = panel

	local canvas = Instance.new("Frame")
	canvas.Name = "MapCanvas"
	canvas.Position = UDim2.fromOffset(8, 26)
	canvas.Size = UDim2.fromOffset(MAP_WIDTH_PX, MAP_HEIGHT_PX)
	canvas.BackgroundColor3 = Colors.MapGround
	canvas.BorderSizePixel = 0
	canvas.ClipsDescendants = true
	addCorner(canvas, 8)
	addStroke(canvas, Colors.PanelBorder, 1, 0.35)
	canvas.Parent = panel

	for _, road in ipairs(ROAD_SEGMENTS) do
		addRoadStrip(canvas, road)
	end

	for _, pin in ipairs(LANDMARKS) do
		addLandmarkPin(canvas, pin)
	end

	local dramaMarker = Instance.new("TextLabel")
	dramaMarker.Name = "DramaMarker"
	dramaMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	dramaMarker.Size = UDim2.fromOffset(16, 16)
	dramaMarker.BackgroundColor3 = SchoolPalette.UIv7.DramaOrange
	dramaMarker.BorderSizePixel = 0
	dramaMarker.Text = "!"
	dramaMarker.TextColor3 = Colors.PlayerStroke
	dramaMarker.TextSize = 11
	dramaMarker.Font = Enum.Font.GothamBold
	dramaMarker.Visible = false
	dramaMarker.ZIndex = 9
	addCorner(dramaMarker, 99)
	addStroke(dramaMarker, Colors.PlayerStroke, 1.5, 0)
	dramaMarker.Parent = canvas
	dramaDot = dramaMarker

	local dot = Instance.new("Frame")
	dot.Name = "PlayerDot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(11, 11)
	dot.BackgroundColor3 = Colors.PlayerDot
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.ZIndex = 10
	addCorner(dot, 99)
	addStroke(dot, Colors.PlayerStroke, 2, 0)
	dot.Parent = canvas
	playerDot = dot

	btn.Activated:Connect(function()
		isExpanded = not isExpanded
		refreshToggleVisual()
		if isExpanded then
			updatePlayerDot()
		end
	end)

	refreshToggleVisual()

	local elapsed = 0
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < UPDATE_INTERVAL_SEC then
			return
		end
		elapsed = 0
		updatePlayerDot()
	end)

	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	local dramaRemote: any = if type(remotes) == "table"
		then remotes.VillageDramaUpdated
		else nil
	if dramaRemote == nil and remotesFolder ~= nil then
		-- Fallback when init() is called without remotes (after Remotes.waitForAll).
		dramaRemote = remotesFolder:FindFirstChild("VillageDramaUpdated")
	end
	local receivedDramaPush = false
	if dramaRemote and dramaRemote:IsA("RemoteEvent") then
		dramaConn = dramaRemote.OnClientEvent:Connect(function(payload: any)
			receivedDramaPush = true
			updateDramaMarker(payload)
		end)
	end

	local getDramaRemote: any = if type(remotes) == "table"
		then remotes.GetVillageDrama
		else nil
	if getDramaRemote == nil and remotesFolder ~= nil then
		getDramaRemote = remotesFolder:FindFirstChild("GetVillageDrama")
	end
	if getDramaRemote and getDramaRemote:IsA("RemoteFunction") then
		task.spawn(function()
			local ok, res = RemoteInvokeHelper.invokeWithTimeout(getDramaRemote, 8)
			if
				gui.Parent ~= nil
				and not receivedDramaPush
				and ok
				and type(res) == "table"
				and res.ok == true
				and type(res.event) == "table"
			then
				updateDramaMarker(res.event)
			end
		end)
	end

	gui.Destroying:Connect(function()
		if heartbeatConn then
			heartbeatConn:Disconnect()
			heartbeatConn = nil
		end
		if dramaConn then
			dramaConn:Disconnect()
			dramaConn = nil
		end
		screenGui = nil
		panelFrame = nil
		toggleBtn = nil
		playerDot = nil
		dramaDot = nil
		weatherBadgeFrame = nil
		weatherBadgeDot = nil
		weatherBadgeLabel = nil
	end)
end

return MinimapUI
