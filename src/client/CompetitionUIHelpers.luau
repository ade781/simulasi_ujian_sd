--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

export type ModalOptions = {
	title: string,
	backdropName: string?,
	cardName: string?,
	headerColor1: Color3?,
	headerColor2: Color3?,
	cardColor: Color3?,
	borderColor: Color3?,
	cardSize: UDim2?,
	maxSize: Vector2?,
	minSize: Vector2?,
	headerHeightScale: number?,
	closeText: string?,
	bodyPadTop: number?,
	bodyPadRight: number?,
	bodyPadBottom: number?,
	bodyPadLeft: number?,
}

export type ModalShell = {
	backdrop: Frame,
	modal: Frame,
	header: Frame,
	titleLabel: TextLabel,
	closeButton: TextButton,
	body: Frame,
}

export type ButtonOptions = {
	name: string?,
	text: string,
	bgColor: Color3,
	textColor: Color3?,
	textSize: number?,
	font: Enum.Font?,
	cornerRadius: number?,
	size: UDim2?,
	position: UDim2?,
	anchorPoint: Vector2?,
	layoutOrder: number?,
	automaticSize: Enum.AutomaticSize?,
	strokeColor: Color3?,
	strokeThickness: number?,
}

export type ProgressBarRefs = {
	track: Frame,
	fill: Frame,
}

export type TimerBarRefs = {
	header: Frame,
	badgeLabel: TextLabel,
	timerLabel: TextLabel,
	bar: ProgressBarRefs,
}

export type ScoreSlotRefs = {
	container: Frame,
	nameLabel: TextLabel,
	scoreLabel: TextLabel,
	bar: ProgressBarRefs,
}

local rawUi = (SchoolPalette :: any).UIv4
local Colors = table.freeze({
	PrimaryIndigo = if rawUi and rawUi.PrimaryIndigo
		then rawUi.PrimaryIndigo
		else Color3.fromRGB(67, 56, 202),
	PrimaryIndigoDark = if rawUi and rawUi.PrimaryIndigoDark
		then rawUi.PrimaryIndigoDark
		else Color3.fromRGB(49, 46, 129),
	PrimaryTeal = if rawUi and rawUi.PrimaryTeal
		then rawUi.PrimaryTeal
		else Color3.fromRGB(13, 148, 136),
	GoldTrophy = if rawUi and rawUi.GoldTrophy
		then rawUi.GoldTrophy
		else Color3.fromRGB(234, 179, 8),
	EmeraldSuccess = if rawUi and rawUi.EmeraldSuccess
		then rawUi.EmeraldSuccess
		else Color3.fromRGB(16, 185, 129),
	EmeraldSuccessDark = if rawUi and rawUi.EmeraldSuccessDark
		then rawUi.EmeraldSuccessDark
		else Color3.fromRGB(5, 150, 105),
	CrimsonDanger = if rawUi and rawUi.CrimsonDanger
		then rawUi.CrimsonDanger
		else Color3.fromRGB(220, 38, 38),
	CreamCard = if rawUi and rawUi.CreamCard
		then rawUi.CreamCard
		else Color3.fromRGB(252, 249, 242),
	CreamCardBorder = if rawUi and rawUi.CreamCardBorder
		then rawUi.CreamCardBorder
		else Color3.fromRGB(226, 218, 202),
	SlateMuted = if rawUi and rawUi.SlateMuted
		then rawUi.SlateMuted
		else Color3.fromRGB(100, 116, 139),
	SlateText = if rawUi and rawUi.SlateText
		then rawUi.SlateText
		else Color3.fromRGB(30, 41, 59),
	DarkBackdrop = if rawUi and rawUi.DarkBackdrop
		then rawUi.DarkBackdrop
		else Color3.fromRGB(15, 23, 42),
	DarkSurface = if rawUi and rawUi.DarkSurface
		then rawUi.DarkSurface
		else Color3.fromRGB(30, 41, 59),
	DuelPlayerA = if rawUi and rawUi.DuelPlayerA
		then rawUi.DuelPlayerA
		else Color3.fromRGB(37, 99, 235),
	DuelPlayerB = if rawUi and rawUi.DuelPlayerB
		then rawUi.DuelPlayerB
		else Color3.fromRGB(225, 29, 72),
	White = Color3.fromRGB(255, 255, 255),
	SoftSurface = Color3.fromRGB(241, 245, 249),
	SoftBorder = Color3.fromRGB(203, 213, 225),
	SoftSelected = Color3.fromRGB(224, 231, 255),
})

local CompetitionUIHelpers = {}
CompetitionUIHelpers.Colors = Colors

function CompetitionUIHelpers.addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

function CompetitionUIHelpers.addStroke(
	parent: GuiObject,
	color: Color3,
	thickness: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1.2
	stroke.Parent = parent
	return stroke
end

function CompetitionUIHelpers.addGradient(
	parent: GuiObject,
	c1: Color3,
	c2: Color3,
	rotation: number?
): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(c1, c2)
	grad.Rotation = rotation or 90
	grad.Parent = parent
	return grad
end

function CompetitionUIHelpers.addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingRight = UDim.new(0, right)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	pad.Parent = parent
	return pad
end

function CompetitionUIHelpers.clearGuiChildren(container: GuiObject): ()
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function CompetitionUIHelpers.createLabel(
	parent: Instance,
	text: string,
	textSize: number,
	color: Color3,
	font: Enum.Font?,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = font or Enum.Font.GothamMedium
	label.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

function CompetitionUIHelpers.createCard(
	parent: Instance,
	name: string,
	bgColor: Color3?,
	borderColor: Color3?,
	cornerRadius: number?,
	strokeThickness: number?
): Frame
	local card = Instance.new("Frame")
	card.Name = name
	card.BackgroundColor3 = bgColor or Colors.White
	card.BorderSizePixel = 0
	card.Parent = parent
	CompetitionUIHelpers.addCorner(card, cornerRadius or 12)
	if borderColor ~= nil then
		CompetitionUIHelpers.addStroke(card, borderColor, strokeThickness or 1.2)
	end
	return card
end

function CompetitionUIHelpers.createButton(
	parent: Instance,
	opts: ButtonOptions
): TextButton
	local btn = Instance.new("TextButton")
	if opts.name ~= nil then
		btn.Name = opts.name
	end
	if opts.anchorPoint ~= nil then
		btn.AnchorPoint = opts.anchorPoint
	end
	if opts.position ~= nil then
		btn.Position = opts.position
	end
	if opts.size ~= nil then
		btn.Size = opts.size
	end
	if opts.layoutOrder ~= nil then
		btn.LayoutOrder = opts.layoutOrder
	end
	if opts.automaticSize ~= nil then
		btn.AutomaticSize = opts.automaticSize
	end
	btn.BackgroundColor3 = opts.bgColor
	btn.BorderSizePixel = 0
	btn.Text = opts.text
	btn.TextColor3 = opts.textColor or Colors.White
	btn.TextSize = opts.textSize or 13
	btn.Font = opts.font or Enum.Font.GothamBold
	btn.Parent = parent
	CompetitionUIHelpers.addCorner(btn, opts.cornerRadius or 8)
	if opts.strokeColor ~= nil then
		CompetitionUIHelpers.addStroke(btn, opts.strokeColor, opts.strokeThickness or 1)
	end
	return btn
end

function CompetitionUIHelpers.createModalShell(
	parent: Instance,
	opts: ModalOptions
): ModalShell
	local backdrop = Instance.new("Frame")
	backdrop.Name = opts.backdropName or "CompetitionBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.DarkBackdrop
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = parent

	local modal = CompetitionUIHelpers.createCard(
		backdrop,
		opts.cardName or "CompetitionCard",
		opts.cardColor or Colors.CreamCard,
		opts.borderColor or Colors.CreamCardBorder,
		16,
		1.5
	)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = opts.cardSize or UDim2.fromScale(0.92, 0.86)
	modal.ClipsDescendants = true

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = opts.maxSize or Vector2.new(540, 560)
	constraint.MinSize = opts.minSize or Vector2.new(280, 280)
	constraint.Parent = modal

	local headerScale = opts.headerHeightScale or 0.11
	local headerColor1 = opts.headerColor1 or Colors.PrimaryIndigo
	local headerColor2 = opts.headerColor2 or Colors.PrimaryIndigoDark

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.fromScale(1, headerScale)
	header.BackgroundColor3 = headerColor1
	header.BorderSizePixel = 0
	header.Parent = modal
	CompetitionUIHelpers.addGradient(header, headerColor1, headerColor2, 0)

	local titleLabel = CompetitionUIHelpers.createLabel(
		header,
		opts.title,
		18,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLabel.Name = "Title"
	titleLabel.Position = UDim2.fromScale(0.04, 0)
	titleLabel.Size = UDim2.fromScale(0.72, 1)
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local closeButton = CompetitionUIHelpers.createButton(header, {
		name = "CloseButton",
		anchorPoint = Vector2.new(1, 0.5),
		position = UDim2.fromScale(0.97, 0.5),
		size = UDim2.fromScale(0.18, 0.68),
		bgColor = Colors.White,
		text = opts.closeText or "Tutup",
		textColor = headerColor2,
		textSize = 13,
		font = Enum.Font.GothamBold,
		cornerRadius = 8,
	})

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromScale(0, headerScale)
	body.Size = UDim2.fromScale(1, 1 - headerScale)
	body.BackgroundTransparency = 1
	body.Parent = modal
	CompetitionUIHelpers.addPadding(
		body,
		opts.bodyPadTop or 12,
		opts.bodyPadRight or 14,
		opts.bodyPadBottom or 12,
		opts.bodyPadLeft or 14
	)

	return {
		backdrop = backdrop,
		modal = modal,
		header = header,
		titleLabel = titleLabel,
		closeButton = closeButton,
		body = body,
	}
end

function CompetitionUIHelpers.createProgressBar(
	parent: Instance,
	name: string,
	size: UDim2,
	position: UDim2?,
	trackColor: Color3?,
	fillColor: Color3?,
	cornerRadius: number?,
	initialRatio: number?
): ProgressBarRefs
	local radius = cornerRadius or 6
	local track = Instance.new("Frame")
	track.Name = name
	if position ~= nil then
		track.Position = position
	end
	track.Size = size
	track.BackgroundColor3 = trackColor or Colors.SoftSurface
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = parent
	CompetitionUIHelpers.addCorner(track, radius)

	local ratio = math.clamp(initialRatio or 0, 0, 1)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(ratio, 1)
	fill.BackgroundColor3 = fillColor or Colors.PrimaryTeal
	fill.BorderSizePixel = 0
	fill.Parent = track
	CompetitionUIHelpers.addCorner(fill, radius)

	return {
		track = track,
		fill = fill,
	}
end

function CompetitionUIHelpers.setProgressBar(
	bar: ProgressBarRefs,
	ratio: number,
	fillColor: Color3?
): ()
	bar.fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	if fillColor ~= nil then
		bar.fill.BackgroundColor3 = fillColor
	end
end

function CompetitionUIHelpers.createTimerBar(
	parent: Instance,
	name: string,
	initialBadge: string,
	initialTimerText: string,
	accentColor: Color3?,
	trackColor: Color3?
): TimerBarRefs
	local header = Instance.new("Frame")
	header.Name = name .. "Header"
	header.Size = UDim2.fromScale(1, 0.08)
	header.BackgroundTransparency = 1
	header.Parent = parent

	local badgeLabel = CompetitionUIHelpers.createLabel(
		header,
		initialBadge,
		15,
		accentColor or Colors.PrimaryIndigo,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	badgeLabel.Size = UDim2.fromScale(0.55, 1)

	local timerLabel = CompetitionUIHelpers.createLabel(
		header,
		initialTimerText,
		15,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	timerLabel.AnchorPoint = Vector2.new(1, 0)
	timerLabel.Position = UDim2.fromScale(1, 0)
	timerLabel.Size = UDim2.fromScale(0.35, 1)

	local bar = CompetitionUIHelpers.createProgressBar(
		parent,
		name .. "Track",
		UDim2.fromScale(1, 0.025),
		UDim2.fromScale(0, 0.085),
		trackColor or Colors.SoftBorder,
		Colors.PrimaryTeal,
		6,
		1
	)

	return {
		header = header,
		badgeLabel = badgeLabel,
		timerLabel = timerLabel,
		bar = bar,
	}
end

function CompetitionUIHelpers.updateTimerBar(
	timerBar: TimerBarRefs,
	remainingSec: number,
	totalSec: number,
	urgentThresholdSec: number?,
	normalFillColor: Color3?,
	urgentColor: Color3?,
	normalTextColor: Color3?
): number
	local clampedRem = math.max(0, remainingSec)
	local ratio = if totalSec > 0 then math.clamp(clampedRem / totalSec, 0, 1) else 0
	local secInt = math.ceil(clampedRem)
	local threshold = urgentThresholdSec or 5
	local isUrgent = secInt <= threshold
	local dangerColor = urgentColor or Colors.CrimsonDanger

	timerBar.timerLabel.Text = string.format("%dd", secInt)
	timerBar.timerLabel.TextColor3 = if isUrgent
		then dangerColor
		else normalTextColor or Colors.SlateText

	CompetitionUIHelpers.setProgressBar(
		timerBar.bar,
		ratio,
		if isUrgent then dangerColor else normalFillColor or Colors.PrimaryTeal
	)

	return secInt
end

function CompetitionUIHelpers.createScoreSlot(
	parent: Instance,
	name: string,
	defaultName: string,
	barColor: Color3,
	alignRight: boolean?
): ScoreSlotRefs
	local container = Instance.new("Frame")
	container.Name = name
	if alignRight == true then
		container.AnchorPoint = Vector2.new(1, 0)
		container.Position = UDim2.fromScale(1, 0)
	end
	container.Size = UDim2.fromScale(0.47, 1)
	container.BackgroundTransparency = 1
	container.Parent = parent

	local nameLabel = CompetitionUIHelpers.createLabel(
		container,
		defaultName,
		12,
		barColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	nameLabel.Size = UDim2.fromScale(0.72, 0.5)
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local scoreLabel = CompetitionUIHelpers.createLabel(
		container,
		"0",
		13,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	scoreLabel.AnchorPoint = Vector2.new(1, 0)
	scoreLabel.Position = UDim2.fromScale(1, 0)
	scoreLabel.Size = UDim2.fromScale(0.28, 0.5)

	local bar = CompetitionUIHelpers.createProgressBar(
		container,
		name .. "Track",
		UDim2.fromScale(1, 0.30),
		UDim2.fromScale(0, 0.62),
		Colors.SoftSurface,
		barColor,
		6,
		0.05
	)

	return {
		container = container,
		nameLabel = nameLabel,
		scoreLabel = scoreLabel,
		bar = bar,
	}
end

return CompetitionUIHelpers
