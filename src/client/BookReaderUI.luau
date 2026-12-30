--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local BookReaderHelpers = require(script.Parent:WaitForChild("BookReaderHelpers"))

type BookPage = BookReaderHelpers.BookPage
type BookEntry = BookReaderHelpers.BookEntry
type GuestbookEntry = BookReaderHelpers.GuestbookEntry

type LibraryState = {
	readBooks: { [string]: boolean },
	bookmarks: { [string]: number },
	heldBookId: string?,
	borrowedCount: number,
	totalReadOverride: number?,
	guestbook: { GuestbookEntry },
	signedToday: boolean,
}

type CategoryTab = {
	key: string,
	label: string,
}

local GUI_NAME = "BookReaderUI"
local MIN_TOUCH_SIZE = 44
local SPREAD_BREAKPOINT_PX = 720

local CATEGORY_TABS: { CategoryTab } = {
	{ key = "all", label = "Semua" },
	{ key = "pelajaran", label = "Pelajaran" },
	{ key = "cerita_rakyat", label = "Cerita Rakyat" },
	{ key = "fiksi", label = "Fiksi" },
	{ key = "sains", label = "Sains" },
	{ key = "sejarah_budaya", label = "Sejarah" },
	{ key = "bahasa_jawa", label = "B. Jawa" },
}

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(18, 14, 10),
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSub = Color3.fromRGB(210, 236, 218),
	ShelfBg = Color3.fromRGB(244, 238, 224),
	ShelfBorder = Color3.fromRGB(196, 178, 148),
	ShelfWoodRail = Color3.fromRGB(132, 92, 58),
	ShelfWoodRailDark = Color3.fromRGB(98, 66, 40),
	CardBorder = Color3.fromRGB(204, 188, 158),
	TabInactiveBg = Color3.fromRGB(234, 224, 204),
	TabInactiveText = Color3.fromRGB(82, 62, 44),
	TabInactiveBorder = Color3.fromRGB(202, 186, 158),
	DeskWalnut = Color3.fromRGB(78, 53, 36),
	DeskWalnutLight = Color3.fromRGB(92, 63, 42),
	DeskWalnutDark = Color3.fromRGB(60, 40, 26),
	DeskPlankSeam = Color3.fromRGB(46, 30, 19),
	IvoryPaper = Color3.fromRGB(251, 245, 232),
	PaperEdge1 = Color3.fromRGB(242, 233, 214),
	PaperEdge2 = Color3.fromRGB(228, 216, 192),
	PaperEdge3 = Color3.fromRGB(210, 195, 168),
	PaperEdgeLine = Color3.fromRGB(182, 166, 140),
	BookCoverBack = Color3.fromRGB(78, 52, 36),
	BookCoverTrim = Color3.fromRGB(112, 76, 52),
	PaperBorder = Color3.fromRGB(206, 190, 160),
	PageRule = Color3.fromRGB(210, 184, 128),
	SpineCreaseDark = Color3.fromRGB(92, 68, 46),
	SpineCreaseSoft = Color3.fromRGB(168, 142, 112),
	SepiaTitle = Color3.fromRGB(48, 34, 22),
	SepiaBody = Color3.fromRGB(56, 44, 32),
	SepiaMuted = Color3.fromRGB(118, 96, 74),
	Primary = Color3.fromRGB(38, 118, 72),
	PrimarySoft = Color3.fromRGB(220, 242, 226),
	PrimaryText = Color3.fromRGB(22, 101, 52),
	GoldBg = Color3.fromRGB(254, 243, 199),
	GoldText = Color3.fromRGB(146, 64, 14),
	GoldLine = Color3.fromRGB(218, 174, 78),
	GoldCream = Color3.fromRGB(253, 230, 138),
	GoldAction = Color3.fromRGB(180, 116, 24),
	BookmarkRed = Color3.fromRGB(185, 28, 28),
	BookmarkRedDark = Color3.fromRGB(128, 18, 18),
	BookmarkSoftBg = Color3.fromRGB(254, 226, 226),
	BookmarkSoftText = Color3.fromRGB(153, 27, 27),
	BookmarkGoldLine = Color3.fromRGB(246, 208, 128),
	ButtonMutedBg = Color3.fromRGB(222, 214, 200),
	ButtonMutedText = Color3.fromRGB(128, 116, 102),
	GradeBadgeBg = Color3.fromRGB(255, 244, 214),
	GradeBadgeText = Color3.fromRGB(132, 86, 18),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	White = Color3.fromRGB(255, 255, 255),
	FooterBg = Color3.fromRGB(238, 229, 210),
	LedgerRule = Color3.fromRGB(222, 210, 190),
	LedgerAlt = Color3.fromRGB(248, 243, 232),
	CompleteBg = Color3.fromRGB(220, 252, 231),
	CompleteText = Color3.fromRGB(22, 101, 52),
	CompleteBorder = Color3.fromRGB(134, 239, 172),
})

local BookReaderUI = {}

local initialized = false
local isOpenState = false
local onCloseCallback: (() -> ())? = nil
local currentMode: "shelf" | "reader" | "guestbook" = "shelf"
local textScale = Config.DEFAULT_PREFERENCES.textScale or 1.0
local booksLoaded = false
local books: { BookEntry } = {}
local selectedBook: BookEntry? = nil
local currentPageIndex = 1
local activeShelfCategory = "all"
local remoteSet: Remotes.RemoteSet? = nil
local remotesLoading = false

local libraryState: LibraryState = {
	readBooks = {},
	bookmarks = {},
	heldBookId = nil,
	borrowedCount = 0,
	totalReadOverride = nil,
	guestbook = {},
	signedToday = false,
}

local rootGui: ScreenGui? = nil
local modalRoot: Frame? = nil
local modalWindow: Frame? = nil
local modalSizeConstraint: UISizeConstraint? = nil
local headerFrame: Frame? = nil
local headerTitleGroup: Frame? = nil
local headerTitleLabel: TextLabel? = nil
local headerSubtitleLabel: TextLabel? = nil
local closeButtonRef: TextButton? = nil
local inlineToastRef: TextLabel? = nil
local contentAreaFrame: Frame? = nil

-- Shelf view refs
local shelfView: Frame? = nil
local shelfPaddingRef: UIPadding? = nil
local hasShelfBanner = false
local shelfBannerFrame: Frame? = nil
local shelfBannerTextGroup: Frame? = nil
local shelfCategoryTabs: ScrollingFrame? = nil
local shelfGuestbookButton: TextButton? = nil
local shelfTabButtons: { [string]: TextButton } = {}
local shelfCountLabel: TextLabel? = nil
local shelfScroll: ScrollingFrame? = nil
local shelfGridLayout: UIGridLayout? = nil

-- Reader view refs
local readerView: Frame? = nil
local readerTopBar: Frame? = nil
local readerActionBarPadding: UIPadding? = nil
local readerDeskStage: Frame? = nil
local readerDeskPadding: UIPadding? = nil
local readerPlankLayer: Frame? = nil
local readerFooterFrame: Frame? = nil
local pickupButton: TextButton? = nil
local bookmarkButton: TextButton? = nil
local bookShell: Frame? = nil
local bookShellPadding: UIPadding? = nil
local bookShellStroke: UIStroke? = nil
local leftEdgeStack: Frame? = nil
local rightEdgeStack: Frame? = nil
local leftPageFrame: Frame? = nil
local rightPageFrame: Frame? = nil
local spineShadowFrame: Frame? = nil
local centerRibbonTop: Frame? = nil
local centerRibbonBottom: Frame? = nil
local singleSpineEdge: Frame? = nil
local leftScroll: ScrollingFrame? = nil
local leftScrollPadding: UIPadding? = nil
local leftRunningHeaderLabel: TextLabel? = nil
local leftRunningRule: Frame? = nil
local leftFooterHairline: Frame? = nil
local leftPage1Ornament: Frame? = nil
local leftPage1IconHost: Frame? = nil
local leftPage1TitleLabel: TextLabel? = nil
local leftPage1MetaLabel: TextLabel? = nil
local leftChapterLabel: TextLabel? = nil
local leftIllusFrame: Frame? = nil
local leftIllusImage: ImageLabel? = nil
local leftIllusCaption: TextLabel? = nil
local leftBodyLabel: TextLabel? = nil
local leftPageNumLabel: TextLabel? = nil
local leftRibbon: Frame? = nil
local rightScroll: ScrollingFrame? = nil
local rightScrollPadding: UIPadding? = nil
local rightRunningHeaderLabel: TextLabel? = nil
local rightRunningRule: Frame? = nil
local rightFooterHairline: Frame? = nil
local rightChapterLabel: TextLabel? = nil
local rightIllusFrame: Frame? = nil
local rightIllusImage: ImageLabel? = nil
local rightIllusCaption: TextLabel? = nil
local rightBodyLabel: TextLabel? = nil
local rightPageNumLabel: TextLabel? = nil
local rightRibbon: Frame? = nil
local rightEndPlate: Frame? = nil
local rightEndPlatePadding: UIPadding? = nil
local rightEndTitleLabel: TextLabel? = nil
local rightEndAuthorLabel: TextLabel? = nil
local readerFooterLabel: TextLabel? = nil
local readerCompleteBadge: Frame? = nil
local prevButton: TextButton? = nil
local nextButton: TextButton? = nil
local toastBanner: TextLabel? = nil
local toastToken = 0

-- Guestbook view refs
local guestbookView: Frame? = nil
local guestbookPaddingRef: UIPadding? = nil
local guestbookTopFrame: Frame? = nil
local guestbookStatsRow: Frame? = nil
local guestbookLedgerCard: Frame? = nil
local guestbookReadCardPadding: UIPadding? = nil
local guestbookBorrowCardPadding: UIPadding? = nil
local guestbookReadCountLabel: TextLabel? = nil
local guestbookBorrowedCountLabel: TextLabel? = nil
local guestbookHeldTitleLabel: TextLabel? = nil
local guestbookSignButton: TextButton? = nil
local guestbookLogScroll: ScrollingFrame? = nil

local connections: { RBXScriptConnection } = {}
local markedReadSentForSession: { [string]: boolean } = {}

local darkenColor = BookReaderHelpers.darkenColor
local lightenColor = BookReaderHelpers.lightenColor
local addCorner = BookReaderHelpers.addCorner
local addRoundCorner = BookReaderHelpers.addRoundCorner
local addStroke = BookReaderHelpers.addStroke
local addPadding = BookReaderHelpers.addPadding
local addGradient = BookReaderHelpers.addGradient
local addShape = BookReaderHelpers.addShape
local addCircle = BookReaderHelpers.addCircle
local makeLabel = BookReaderHelpers.makeLabel
local makeButton = BookReaderHelpers.makeButton
local clearChildren = BookReaderHelpers.clearChildren
local normalizeShelfCategoryKey = BookReaderHelpers.normalizeShelfCategoryKey
local buildProceduralCoverArt = BookReaderHelpers.buildProceduralCoverArt
local normalizeAssetId = BookReaderHelpers.normalizeAssetId
local getBookCoverAssetId = BookReaderHelpers.getBookCoverAssetId
local getBookIllustrationAssetId = BookReaderHelpers.getBookIllustrationAssetId
local appendNormalizedBooks = BookReaderHelpers.appendNormalizedBooks
local applyServerGuestbook = BookReaderHelpers.applyServerGuestbook

local function playClick()
	AudioController.playSfx("ui_click")
end

local function showInlineNotice(message: string)
	local banner = toastBanner
	if not banner then
		return
	end
	toastToken += 1
	local myToken = toastToken
	banner.Text = message
	banner.Visible = true
	task.delay(2.4, function()
		if toastToken == myToken and banner.Parent then
			banner.Visible = false
		end
	end)
end

local function getRemotesAsync(): Remotes.RemoteSet?
	if remoteSet then
		return remoteSet
	end
	if remotesLoading then
		return nil
	end
	remotesLoading = true
	local ok, result = pcall(function()
		return Remotes.waitForAll(8)
	end)
	remotesLoading = false
	if ok and result then
		remoteSet = result :: Remotes.RemoteSet
		return remoteSet
	end
	return nil
end

local function getViewportSize(): Vector2
	if rootGui and rootGui.AbsoluteSize.X > 0 and rootGui.AbsoluteSize.Y > 0 then
		return rootGui.AbsoluteSize
	end
	local cam = Workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
		return cam.ViewportSize
	end
	return Vector2.new(1024, 720)
end

local function isSpreadMode(): boolean
	return getViewportSize().X >= SPREAD_BREAKPOINT_PX
end

local function updateModalPlacement(): ()
	local win = modalWindow
	if not win then
		return
	end
	local vp = getViewportSize()
	-- IgnoreGuiInset = false already reserves Roblox's topbar, so center cleanly inside the safe area.
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	if vp.Y >= 520 then
		win.Size = UDim2.fromScale(0.94, 0.92)
		if modalSizeConstraint then
			modalSizeConstraint.MaxSize = Vector2.new(1080, 740)
			modalSizeConstraint.MinSize = Vector2.new(280, 240)
		end
	else
		win.Size = UDim2.fromScale(0.97, 0.96)
		if modalSizeConstraint then
			modalSizeConstraint.MaxSize = Vector2.new(1080, 740)
			modalSizeConstraint.MinSize = Vector2.new(280, 220)
		end
	end
end

local function updateShelfResponsiveChrome(): ()
	local vp = getViewportSize()
	local isCompactHeight = vp.Y < 490
	local isNarrow = vp.X < 430
	local showBanner = hasShelfBanner and not isCompactHeight

	if shelfPaddingRef then
		shelfPaddingRef.PaddingTop = UDim.new(0, if isCompactHeight then 8 else 10)
		shelfPaddingRef.PaddingBottom = UDim.new(0, if isCompactHeight then 8 else 10)
		shelfPaddingRef.PaddingLeft = UDim.new(0, if isNarrow then 10 else 14)
		shelfPaddingRef.PaddingRight = UDim.new(0, if isNarrow then 10 else 14)
	end

	if shelfBannerFrame then
		shelfBannerFrame.Visible = showBanner
	end
	if shelfBannerTextGroup then
		shelfBannerTextGroup.Visible = (vp.X >= 520)
	end

	local bannerOffset = if showBanner then 70 else 0
	local guestbookW = if isNarrow then 72 else 104
	if shelfGuestbookButton then
		shelfGuestbookButton.Position = UDim2.new(1, 0, 0, bannerOffset + 1)
		shelfGuestbookButton.Size = UDim2.fromOffset(guestbookW, MIN_TOUCH_SIZE)
		shelfGuestbookButton.Text = if isNarrow then "Tamu" else "Buku Tamu"
	end
	if shelfCategoryTabs then
		shelfCategoryTabs.Position = UDim2.fromOffset(0, bannerOffset)
		shelfCategoryTabs.Size = UDim2.new(1, -(guestbookW + 8), 0, MIN_TOUCH_SIZE + 4)
	end
	if shelfCountLabel then
		shelfCountLabel.Position = UDim2.fromOffset(0, bannerOffset + MIN_TOUCH_SIZE + 4)
		shelfCountLabel.Size = UDim2.new(1, 0, 0, 18)
	end
	if shelfScroll then
		local gridTop = bannerOffset + MIN_TOUCH_SIZE + 26
		shelfScroll.Position = UDim2.fromOffset(0, gridTop)
		shelfScroll.Size = UDim2.new(1, 0, 1, -gridTop)
	end
end

local function updateResponsiveChrome(): ()
	updateModalPlacement()
	local vp = getViewportSize()
	local isShortMobile = vp.Y < 480
	local isNarrow = vp.X < 430
	local isSuperNarrow = vp.X < 360

	-- Header & ContentArea
	local headerH = if isShortMobile then 46 else 52
	local closeW = if isSuperNarrow then 72 elseif isNarrow then 80 else 88
	if headerFrame then
		headerFrame.Size = UDim2.new(1, 0, 0, headerH)
	end
	if headerTitleGroup then
		local leftPad = if isShortMobile then 12 else 16
		headerTitleGroup.Position = UDim2.fromOffset(leftPad, if isShortMobile then 4 else 6)
		headerTitleGroup.Size =
			UDim2.new(1, -(leftPad + closeW + 20), 1, if isShortMobile then -8 else -12)
	end
	if headerTitleLabel then
		headerTitleLabel.TextSize = if isShortMobile then 15 else 17
		headerTitleLabel.Size = UDim2.new(1, 0, 0, if isShortMobile then 20 else 22)
	end
	if headerSubtitleLabel then
		headerSubtitleLabel.Position = UDim2.fromOffset(0, if isShortMobile then 20 else 22)
		headerSubtitleLabel.Size = UDim2.new(1, 0, 0, if isShortMobile then 15 else 16)
		headerSubtitleLabel.TextSize = if isShortMobile then 10 else 11
	end
	if closeButtonRef then
		closeButtonRef.Position = UDim2.new(1, -12, 0.5, 0)
		closeButtonRef.Size = UDim2.fromOffset(closeW, MIN_TOUCH_SIZE)
	end
	if inlineToastRef then
		inlineToastRef.Position = UDim2.new(0.5, 0, 0, headerH + 6)
	end
	if contentAreaFrame then
		contentAreaFrame.Position = UDim2.fromOffset(0, headerH)
		contentAreaFrame.Size = UDim2.new(1, 0, 1, -headerH)
	end

	-- Shelf responsive chrome
	updateShelfResponsiveChrome()

	-- Reader chrome
	local topBarH = if isShortMobile then 46 else 50
	local footerH = if isShortMobile then 48 else 52
	if readerTopBar then
		readerTopBar.Size = UDim2.new(1, 0, 0, topBarH)
	end
	if readerActionBarPadding then
		readerActionBarPadding.PaddingTop = UDim.new(0, if isShortMobile then 1 else 3)
		readerActionBarPadding.PaddingBottom = UDim.new(0, if isShortMobile then 1 else 3)
		readerActionBarPadding.PaddingLeft = UDim.new(0, if isShortMobile then 8 else 12)
		readerActionBarPadding.PaddingRight = UDim.new(0, if isShortMobile then 8 else 12)
	end
	if readerFooterFrame then
		readerFooterFrame.Size = UDim2.new(1, 0, 0, footerH)
	end

	local navW = if isSuperNarrow then 88 elseif isNarrow then 104 else 124
	local navMargin = if isNarrow then 8 else 12
	if prevButton then
		prevButton.Position = UDim2.new(0, navMargin, 0.5, 0)
		prevButton.Size = UDim2.fromOffset(navW, MIN_TOUCH_SIZE)
		prevButton.Text = if isSuperNarrow
			then "‹ Sblm"
			elseif isNarrow then "‹ Prev"
			else "‹ Sebelumnya"
	end
	if nextButton then
		nextButton.Position = UDim2.new(1, -navMargin, 0.5, 0)
		nextButton.Size = UDim2.fromOffset(navW, MIN_TOUCH_SIZE)
		nextButton.Text = if isSuperNarrow
			then "Lanjut ›"
			elseif isNarrow then "Next ›"
			else "Berikutnya ›"
	end

	local deskPadT = if isShortMobile then 4 else 8
	local deskPadX = if isShortMobile then 8 else 14
	local deskPadB = if isShortMobile then 4 else 10
	if readerDeskStage then
		readerDeskStage.Position = UDim2.fromOffset(0, topBarH)
		readerDeskStage.Size = UDim2.new(1, 0, 1, -(topBarH + footerH))
	end
	if readerDeskPadding then
		readerDeskPadding.PaddingTop = UDim.new(0, deskPadT)
		readerDeskPadding.PaddingRight = UDim.new(0, deskPadX)
		readerDeskPadding.PaddingBottom = UDim.new(0, deskPadB)
		readerDeskPadding.PaddingLeft = UDim.new(0, deskPadX)
	end
	if readerPlankLayer then
		readerPlankLayer.Position = UDim2.fromOffset(-deskPadX, -deskPadT)
		readerPlankLayer.Size = UDim2.new(1, deskPadX * 2, 1, deskPadT + deskPadB)
	end
	if bookShellPadding then
		bookShellPadding.PaddingTop = UDim.new(0, if isShortMobile then 3 else 5)
		bookShellPadding.PaddingRight = UDim.new(0, if isShortMobile then 6 else 10)
		bookShellPadding.PaddingBottom = UDim.new(0, if isShortMobile then 4 else 7)
		bookShellPadding.PaddingLeft = UDim.new(0, if isShortMobile then 6 else 10)
	end

	local pageMarginX = if isShortMobile then 14 else 20
	for _, hdr in ipairs({ leftRunningHeaderLabel, rightRunningHeaderLabel }) do
		if hdr then
			hdr.Position = UDim2.fromOffset(pageMarginX, 5)
			hdr.Size = UDim2.new(1, -pageMarginX * 2, 0, 14)
		end
	end
	for _, rule in ipairs({ leftRunningRule, rightRunningRule }) do
		if rule then
			rule.Position = UDim2.fromOffset(pageMarginX, 20)
			rule.Size = UDim2.new(1, -pageMarginX * 2, 0, 1)
		end
	end
	for _, scrlPad in ipairs({ leftScrollPadding, rightScrollPadding }) do
		if scrlPad then
			scrlPad.PaddingTop = UDim.new(0, if isShortMobile then 6 else 8)
			scrlPad.PaddingRight = UDim.new(0, if isShortMobile then 12 else 18)
			scrlPad.PaddingBottom = UDim.new(0, if isShortMobile then 10 else 12)
			scrlPad.PaddingLeft = UDim.new(0, if isShortMobile then 14 else 20)
		end
	end
	for _, footRule in ipairs({ leftFooterHairline, rightFooterHairline }) do
		if footRule then
			footRule.Size = UDim2.new(1, -pageMarginX * 2, 0, 1)
		end
	end

	local illusSize = if vp.Y >= 520 then 136 else 100
	if leftIllusImage then
		leftIllusImage.Size = UDim2.fromOffset(illusSize, illusSize)
	end
	if rightIllusImage then
		rightIllusImage.Size = UDim2.fromOffset(illusSize, illusSize)
	end

	if rightEndPlatePadding then
		rightEndPlatePadding.PaddingTop = UDim.new(0, if isShortMobile then 12 else 20)
		rightEndPlatePadding.PaddingRight = UDim.new(0, if isShortMobile then 16 else 24)
		rightEndPlatePadding.PaddingBottom = UDim.new(0, if isShortMobile then 12 else 18)
		rightEndPlatePadding.PaddingLeft = UDim.new(0, if isShortMobile then 16 else 24)
	end

	-- Guestbook chrome
	if guestbookPaddingRef then
		guestbookPaddingRef.PaddingTop = UDim.new(0, if isShortMobile then 8 else 12)
		guestbookPaddingRef.PaddingRight = UDim.new(0, if isShortMobile then 12 else 16)
		guestbookPaddingRef.PaddingBottom = UDim.new(0, if isShortMobile then 8 else 12)
		guestbookPaddingRef.PaddingLeft = UDim.new(0, if isShortMobile then 12 else 16)
	end
	if guestbookTopFrame then
		guestbookTopFrame.Size = UDim2.new(1, 0, 0, if isShortMobile then 44 else 48)
	end
	local statsTop = if isShortMobile then 50 else 56
	local statsH = if isShortMobile then 64 else 80
	if guestbookStatsRow then
		guestbookStatsRow.Position = UDim2.fromOffset(0, statsTop)
		guestbookStatsRow.Size = UDim2.new(1, 0, 0, statsH)
	end
	local statPadV = if isShortMobile then 6 else 10
	for _, sPad in ipairs({ guestbookReadCardPadding, guestbookBorrowCardPadding }) do
		if sPad then
			sPad.PaddingTop = UDim.new(0, statPadV)
			sPad.PaddingBottom = UDim.new(0, statPadV)
		end
	end
	if guestbookReadCountLabel then
		guestbookReadCountLabel.Position = UDim2.fromOffset(0, if isShortMobile then 16 else 20)
		guestbookReadCountLabel.Size = UDim2.new(1, 0, 0, if isShortMobile then 30 else 38)
		guestbookReadCountLabel.TextSize = if isShortMobile then 24 else 30
	end
	if guestbookBorrowedCountLabel then
		guestbookBorrowedCountLabel.Position = UDim2.fromOffset(0, if isShortMobile then 15 else 18)
		guestbookBorrowedCountLabel.Size = UDim2.new(1, 0, 0, if isShortMobile then 22 else 30)
		guestbookBorrowedCountLabel.TextSize = if isShortMobile then 20 else 26
	end
	if guestbookHeldTitleLabel then
		guestbookHeldTitleLabel.Position = UDim2.fromOffset(0, if isShortMobile then 37 else 48)
		guestbookHeldTitleLabel.Size = UDim2.new(1, 0, 0, if isShortMobile then 14 else 16)
	end
	local ledgerTop = statsTop + statsH + (if isShortMobile then 8 else 12)
	if guestbookLedgerCard then
		guestbookLedgerCard.Position = UDim2.fromOffset(0, ledgerTop)
		guestbookLedgerCard.Size = UDim2.new(1, 0, 1, -ledgerTop)
	end
end

local function loadBooksFromStorage(): ()
	if booksLoaded and #books > 0 then
		return
	end

	local booksFolder = ReplicatedStorage:FindFirstChild("BooksData")
		or ReplicatedStorage:WaitForChild("BooksData", 5)
	if not booksFolder then
		return
	end

	local dataNodes: { Instance } = {}
	for _, child in ipairs(booksFolder:GetChildren()) do
		if child:IsA("ModuleScript") or child:IsA("StringValue") then
			table.insert(dataNodes, child)
		end
	end

	table.sort(dataNodes, function(a: Instance, b: Instance)
		return a.Name < b.Name
	end)

	if #dataNodes == 0 then
		return
	end

	local combined: { BookEntry } = {}
	local seenIds: { [string]: boolean } = {}

	for _, dataNode in ipairs(dataNodes) do
		local rawData: any = nil
		if dataNode:IsA("ModuleScript") then
			local ok, result = pcall(require, dataNode)
			if ok then
				rawData = result
			else
				warn(
					string.format(
						"[BookReaderUI] Gagal memuat ModuleScript %s: %s",
						dataNode.Name,
						tostring(result)
					)
				)
			end
		elseif dataNode:IsA("StringValue") then
			rawData = dataNode.Value
		end

		if type(rawData) == "string" then
			local ok, decoded = pcall(function()
				return HttpService:JSONDecode(rawData)
			end)
			if ok then
				rawData = decoded
			else
				warn(
					string.format(
						"[BookReaderUI] Gagal decode JSON %s: %s",
						dataNode.Name,
						tostring(decoded)
					)
				)
				rawData = nil
			end
		end

		if rawData ~= nil then
			appendNormalizedBooks(combined, seenIds, rawData)
		end
	end

	if #combined > 0 then
		books = combined
		booksLoaded = true
	end
end

local function countReadBooks(): number
	local count = 0
	for _, flag in pairs(libraryState.readBooks) do
		if flag then
			count += 1
		end
	end
	if libraryState.totalReadOverride and libraryState.totalReadOverride > count then
		return libraryState.totalReadOverride
	end
	return count
end

local function findBookById(bookId: string?): BookEntry?
	if not bookId or bookId == "" then
		return nil
	end
	for _, entry in ipairs(books) do
		if entry.id == bookId then
			return entry
		end
	end
	return nil
end

local function mergeLibraryStatePayload(payload: any): ()
	if type(payload) ~= "table" then
		return
	end

	local rawRead = payload.readBooks
		or payload.booksRead
		or payload.read_books
		or payload.completedBooks
	if type(rawRead) == "table" then
		local mergedRead: { [string]: boolean } = {}
		for k, v in pairs(rawRead) do
			if type(k) == "number" and type(v) == "string" then
				mergedRead[v] = true
			elseif type(k) == "string" and v then
				mergedRead[k] = true
			end
		end
		for bookId, flag in pairs(libraryState.readBooks) do
			if flag then
				mergedRead[bookId] = true
			end
		end
		libraryState.readBooks = mergedRead
	end

	local rawBookmarks = payload.bookmarks
	if type(rawBookmarks) == "table" then
		local parsedBookmarks: { [string]: number } = {}
		for bookId, pageNum in pairs(rawBookmarks) do
			if type(bookId) == "string" and type(pageNum) == "number" and pageNum >= 1 then
				parsedBookmarks[bookId] = math.floor(pageNum)
			end
		end
		libraryState.bookmarks = parsedBookmarks
	end

	local held = payload.heldBookId
		or payload.held_book_id
		or payload.activeBookId
		or payload.borrowedBookId
	if type(held) == "string" and held ~= "" then
		libraryState.heldBookId = held
	elseif payload.heldBookId == false or payload.held_book_id == false then
		libraryState.heldBookId = nil
	end

	local rawBorrowed = payload.borrowedCount or payload.borrowed_count or payload.activeLoans
	if type(rawBorrowed) == "number" then
		libraryState.borrowedCount = math.max(0, math.floor(rawBorrowed))
	elseif libraryState.heldBookId ~= nil then
		libraryState.borrowedCount = math.max(libraryState.borrowedCount, 1)
	end

	local rawTotalRead = payload.totalRead or payload.total_read or payload.booksReadCount
	if type(rawTotalRead) == "number" then
		libraryState.totalReadOverride = math.max(0, math.floor(rawTotalRead))
	end

	local rawGuestbook = payload.guestbook
		or payload.guestbookEntries
		or payload.recentGuests
		or payload.recentVisitors
		or payload.visitors
	if type(rawGuestbook) == "table" then
		libraryState.guestbook = applyServerGuestbook(rawGuestbook)
	end

	if type(payload.signedToday) == "boolean" then
		libraryState.signedToday = payload.signedToday
	end
end

local function getFilteredBooks(): { BookEntry }
	if activeShelfCategory == "all" then
		return books
	end
	local filtered: { BookEntry } = {}
	for _, book in ipairs(books) do
		if book.shelfCategory == activeShelfCategory then
			table.insert(filtered, book)
		end
	end
	return filtered
end

local function updateTabStyles(): ()
	for key, btn in pairs(shelfTabButtons) do
		local isActive = (key == activeShelfCategory)
		btn.BackgroundColor3 = if isActive then Colors.Primary else Colors.TabInactiveBg
		btn.TextColor3 = if isActive then Colors.White else Colors.TabInactiveText
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isActive then Colors.Primary else Colors.TabInactiveBorder
		end
	end
end

local function updateShelfGridCellSize(): ()
	local scroll = shelfScroll
	local grid = shelfGridLayout
	if not scroll or not grid then
		return
	end

	local availableWidth = scroll.AbsoluteSize.X - 16
	if availableWidth <= 0 then
		return
	end

	local gapX = 14
	local gapY = 18
	local cols = 1
	if availableWidth >= 820 then
		cols = 5
	elseif availableWidth >= 620 then
		cols = 4
	elseif availableWidth >= 440 then
		cols = 3
	elseif availableWidth >= 260 then
		cols = 2
	end

	local cellWidth = math.floor((availableWidth - gapX * (cols - 1)) / cols)
	local clampedW = math.clamp(cellWidth, 112, 182)
	local cellHeight = math.floor((clampedW - 7) * 1.34) + 6
	grid.CellSize = UDim2.fromOffset(clampedW, cellHeight)
	grid.CellPadding = UDim2.fromOffset(gapX, gapY)
end

local function createBookmarkRibbon(parent: GuiObject, zIndex: number): Frame
	local ribbon = Instance.new("Frame")
	ribbon.Name = "BookmarkRibbon"
	ribbon.AnchorPoint = Vector2.new(1, 0)
	ribbon.Position = UDim2.new(1, -22, 0, -2)
	ribbon.Size = UDim2.fromOffset(22, 50)
	ribbon.BackgroundColor3 = Colors.BookmarkRed
	ribbon.BorderSizePixel = 0
	ribbon.ClipsDescendants = true
	ribbon.Visible = false
	ribbon.ZIndex = zIndex
	ribbon.Parent = parent

	local darkFold = Instance.new("Frame")
	darkFold.Name = "ShadowSide"
	darkFold.Size = UDim2.new(0, 4, 1, 0)
	darkFold.BackgroundColor3 = Colors.BookmarkRedDark
	darkFold.BorderSizePixel = 0
	darkFold.ZIndex = zIndex + 1
	darkFold.Parent = ribbon

	local goldThread = Instance.new("Frame")
	goldThread.Name = "GoldThread"
	goldThread.Position = UDim2.new(0.5, -1, 0, 0)
	goldThread.Size = UDim2.new(0, 2, 1, -12)
	goldThread.BackgroundColor3 = Colors.BookmarkGoldLine
	goldThread.BackgroundTransparency = 0.45
	goldThread.BorderSizePixel = 0
	goldThread.ZIndex = zIndex + 1
	goldThread.Parent = ribbon

	local notch = Instance.new("Frame")
	notch.Name = "SwallowtailNotch"
	notch.AnchorPoint = Vector2.new(0.5, 0.5)
	notch.Position = UDim2.new(0.5, 0, 1, 1)
	notch.Size = UDim2.fromOffset(16, 16)
	notch.Rotation = 45
	notch.BackgroundColor3 = Colors.IvoryPaper
	notch.BorderSizePixel = 0
	notch.ZIndex = zIndex + 2
	notch.Parent = ribbon

	return ribbon
end

local function updateReaderActionButtons(): ()
	local book = selectedBook
	if not book then
		return
	end

	local isHeld = (libraryState.heldBookId == book.id)
	if pickupButton then
		pickupButton.Text = if isHeld then "Sedang Dipegang ✓" else "Ambil & Pegang Buku"
		pickupButton.BackgroundColor3 = if isHeld then Colors.PrimarySoft else Colors.GoldAction
		pickupButton.TextColor3 = if isHeld then Colors.PrimaryText else Colors.White
		local stroke = pickupButton:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isHeld then Colors.Primary else Colors.GoldAction
		end
	end

	local bmPage = libraryState.bookmarks[book.id]
	local spread = isSpreadMode()
	local visibleRight = if spread then currentPageIndex + 1 else currentPageIndex
	local isCurrentBookmarked = (
		bmPage ~= nil
		and bmPage >= currentPageIndex
		and bmPage <= visibleRight
	)

	if bookmarkButton then
		if isCurrentBookmarked and bmPage ~= nil then
			bookmarkButton.Text = string.format("Ditandai Hal. %d ✓", bmPage)
			bookmarkButton.BackgroundColor3 = Colors.BookmarkRed
			bookmarkButton.TextColor3 = Colors.White
			local stroke = bookmarkButton:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = Colors.BookmarkRedDark
			end
		else
			bookmarkButton.Text = "Tandai Halaman"
			bookmarkButton.BackgroundColor3 = Colors.White
			bookmarkButton.TextColor3 = Colors.BookmarkSoftText
			local stroke = bookmarkButton:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = Colors.BookmarkRed
			end
		end
	end
end

local function applyTextScaleToReader(): ()
	local scale = math.clamp(textScale, 0.85, 1.4)
	local spread = isSpreadMode()
	local titleSize = math.floor((if spread then 19 else 20) * scale + 0.5)
	local bodySize = math.floor((if spread then 15 else 16) * scale + 0.5)

	if leftChapterLabel then
		leftChapterLabel.TextSize = titleSize
	end
	if leftBodyLabel then
		leftBodyLabel.TextSize = bodySize
	end
	if rightChapterLabel then
		rightChapterLabel.TextSize = titleSize
	end
	if rightBodyLabel then
		rightBodyLabel.TextSize = bodySize
	end
end

local function maybeMarkBookRead(book: BookEntry, highestVisiblePage: number): ()
	local totalPages = math.max(#book.pages, 1)
	if highestVisiblePage < totalPages then
		return
	end

	local wasAlreadyRead = libraryState.readBooks[book.id] == true
	libraryState.readBooks[book.id] = true

	if not markedReadSentForSession[book.id] then
		markedReadSentForSession[book.id] = true
		if not wasAlreadyRead then
			showInlineNotice("Buku Selesai Dibaca! Progres tersimpan.")
		end
		task.spawn(function()
			local remotes = getRemotesAsync()
			if remotes then
				pcall(function()
					remotes.MarkBookRead:FireServer(book.id)
				end)
			end
		end)
	end
end

local function renderReaderPage(): ()
	local book = selectedBook
	if not book then
		return
	end

	local totalPages = math.max(#book.pages, 1)
	local spread = isSpreadMode()

	if spread then
		if currentPageIndex % 2 == 0 then
			currentPageIndex -= 1
		end
	end
	currentPageIndex = math.clamp(currentPageIndex, 1, totalPages)

	local leftPage = book.pages[currentPageIndex] or {
		title = book.title,
		content = "",
	}
	local rightPageIdx = currentPageIndex + 1
	local hasRightPage = spread and (rightPageIdx <= totalPages)
	local rightPage = if hasRightPage then book.pages[rightPageIdx] else nil
	local highestVisible = if spread then math.min(rightPageIdx, totalPages) else currentPageIndex

	if headerTitleLabel then
		headerTitleLabel.Text = book.title
	end
	if headerSubtitleLabel then
		headerSubtitleLabel.Text =
			string.format("%s  •  %s  •  %s", book.author, book.gradeRange, book.category)
	end

	-- Colored hardcover binding board matching the active book's accent_color
	if bookShell then
		bookShell.BackgroundColor3 = darkenColor(book.coverColor, 0.88)
		local maxConstraint = bookShell:FindFirstChildOfClass("UISizeConstraint")
		if maxConstraint then
			maxConstraint.MaxSize = if spread
				then Vector2.new(980, 1000)
				else Vector2.new(640, 1000)
		end
	end
	if bookShellStroke then
		bookShellStroke.Color = darkenColor(book.coverColor, 0.56)
	end

	if leftEdgeStack then
		leftEdgeStack.Visible = spread
	end
	if rightEdgeStack then
		rightEdgeStack.Visible = spread
	end
	if spineShadowFrame then
		spineShadowFrame.Visible = spread
	end
	if centerRibbonTop then
		centerRibbonTop.Visible = spread
	end
	if centerRibbonBottom then
		centerRibbonBottom.Visible = spread
	end
	if singleSpineEdge then
		singleSpineEdge.Visible = not spread
	end

	if leftPageFrame then
		if spread then
			leftPageFrame.Position = UDim2.fromOffset(0, 0)
			leftPageFrame.Size = UDim2.fromScale(0.5, 1)
		else
			leftPageFrame.Position = UDim2.fromOffset(0, 0)
			leftPageFrame.Size = UDim2.fromScale(1, 1)
		end
	end

	if rightPageFrame then
		rightPageFrame.Visible = spread
		rightPageFrame.Position = UDim2.fromScale(0.5, 0)
		rightPageFrame.Size = UDim2.fromScale(0.5, 1)
	end

	-- Running headers
	local runningText = "Perpustakaan Tunas Ilmu  •  " .. book.title
	if leftRunningHeaderLabel then
		leftRunningHeaderLabel.Text = runningText
	end
	if rightRunningHeaderLabel then
		rightRunningHeaderLabel.Text = runningText
	end

	-- Page 1 header ornament (mini illustrated cover badge + author + gold rule)
	if leftPage1Ornament then
		local showOrnament = (currentPageIndex == 1)
		leftPage1Ornament.Visible = showOrnament
		if showOrnament then
			if leftPage1TitleLabel then
				leftPage1TitleLabel.Text = book.title
			end
			if leftPage1MetaLabel then
				leftPage1MetaLabel.Text =
					string.format("Karya %s  •  %s", book.author, book.gradeRange)
			end
			if leftPage1IconHost then
				clearChildren(leftPage1IconHost)
				local miniCoverAssetId = getBookCoverAssetId(book.coverKey)
				if miniCoverAssetId ~= "" then
					leftPage1IconHost.BackgroundColor3 = Color3.fromRGB(248, 244, 232)
					local miniImg = Instance.new("ImageLabel")
					miniImg.Name = "MiniCoverImage"
					miniImg.Size = UDim2.fromScale(1, 1)
					miniImg.BackgroundTransparency = 1
					miniImg.Image = miniCoverAssetId
					miniImg.ScaleType = Enum.ScaleType.Fit
					miniImg.ZIndex = 17
					miniImg.Parent = leftPage1IconHost
				else
					leftPage1IconHost.BackgroundColor3 = book.coverColor
					buildProceduralCoverArt(leftPage1IconHost, book, 16, true)
				end
			end
		end
	end

	-- Page 1 illustration: right page in two-page spread, left page in single-page mode (or 1-page book)
	local illusAssetId = getBookIllustrationAssetId(book.id)
	local showIllusOnLeft = (currentPageIndex == 1)
		and (illusAssetId ~= "")
		and ((not spread) or not hasRightPage)
	local showIllusOnRight = spread
		and hasRightPage
		and (currentPageIndex == 1)
		and (illusAssetId ~= "")
	local illusCaptionText = "Ilustrasi: " .. book.title

	if leftIllusFrame then
		leftIllusFrame.Visible = showIllusOnLeft
	end
	if leftIllusImage then
		leftIllusImage.Image = if showIllusOnLeft then illusAssetId else ""
	end
	if leftIllusCaption then
		leftIllusCaption.Text = if showIllusOnLeft then illusCaptionText else ""
	end

	if rightIllusFrame then
		rightIllusFrame.Visible = showIllusOnRight
	end
	if rightIllusImage then
		rightIllusImage.Image = if showIllusOnRight then illusAssetId else ""
	end
	if rightIllusCaption then
		rightIllusCaption.Text = if showIllusOnRight then illusCaptionText else ""
	end

	-- Populate left page
	if leftChapterLabel then
		leftChapterLabel.Text = leftPage.title
	end
	if leftBodyLabel then
		leftBodyLabel.Text = leftPage.content
	end
	if leftPageNumLabel then
		leftPageNumLabel.Text = string.format("—  %d  —", currentPageIndex)
	end
	if leftScroll then
		leftScroll.CanvasPosition = Vector2.new(0, 0)
	end

	-- Populate right page (or decorative end-of-book plate)
	if spread then
		if hasRightPage and rightPage then
			if rightScroll then
				rightScroll.Visible = true
				rightScroll.CanvasPosition = Vector2.new(0, 0)
			end
			if rightEndPlate then
				rightEndPlate.Visible = false
			end
			if rightChapterLabel then
				rightChapterLabel.Text = rightPage.title
			end
			if rightBodyLabel then
				rightBodyLabel.Text = rightPage.content
			end
			if rightPageNumLabel then
				rightPageNumLabel.Text = string.format("—  %d  —", rightPageIdx)
			end
		else
			if rightScroll then
				rightScroll.Visible = false
			end
			if rightEndPlate then
				rightEndPlate.Visible = true
			end
			if rightEndTitleLabel then
				rightEndTitleLabel.Text = book.title
			end
			if rightEndAuthorLabel then
				rightEndAuthorLabel.Text = "Karya " .. book.author
			end
			if rightPageNumLabel then
				rightPageNumLabel.Text = "—  Tamat  —"
			end
		end
	end

	-- Bookmark ribbons tucked into top-right corner of matching page
	local bmPage = libraryState.bookmarks[book.id]
	if leftRibbon then
		leftRibbon.Visible = (bmPage == currentPageIndex)
	end
	if rightRibbon then
		rightRibbon.Visible = (spread and hasRightPage and bmPage == rightPageIdx)
	end

	maybeMarkBookRead(book, highestVisible)

	local isFinished = (highestVisible >= totalPages)
	if readerFooterLabel then
		if spread then
			if hasRightPage then
				readerFooterLabel.Text =
					string.format("Hal. %d–%d / %d", currentPageIndex, rightPageIdx, totalPages)
			else
				readerFooterLabel.Text = string.format("Hal. %d / %d", currentPageIndex, totalPages)
			end
		else
			readerFooterLabel.Text = string.format("Hal. %d / %d", currentPageIndex, totalPages)
		end
	end
	if readerCompleteBadge then
		readerCompleteBadge.Visible = isFinished or (libraryState.readBooks[book.id] == true)
	end

	local canPrev = currentPageIndex > 1
	local canNext = if spread
		then (currentPageIndex + 2 <= totalPages)
		else (currentPageIndex < totalPages)

	if prevButton then
		prevButton.Active = canPrev
		prevButton.AutoButtonColor = canPrev
		prevButton.BackgroundColor3 = if canPrev then Colors.Primary else Colors.ButtonMutedBg
		prevButton.TextColor3 = if canPrev then Colors.White else Colors.ButtonMutedText
	end
	if nextButton then
		nextButton.Active = canNext
		nextButton.AutoButtonColor = canNext
		nextButton.BackgroundColor3 = if canNext then Colors.Primary else Colors.ButtonMutedBg
		nextButton.TextColor3 = if canNext then Colors.White else Colors.ButtonMutedText
	end

	updateReaderActionButtons()
	applyTextScaleToReader()
	updateResponsiveChrome()
end

local function buildGuestbookView(): ()
	if guestbookReadCountLabel then
		guestbookReadCountLabel.Text = tostring(countReadBooks())
	end
	if guestbookBorrowedCountLabel then
		local count = libraryState.borrowedCount
		if libraryState.heldBookId ~= nil and count < 1 then
			count = 1
		end
		guestbookBorrowedCountLabel.Text = tostring(count)
	end
	if guestbookHeldTitleLabel then
		local heldBook = findBookById(libraryState.heldBookId)
		if heldBook then
			guestbookHeldTitleLabel.Text = "Sedang dipegang: " .. heldBook.title
		else
			guestbookHeldTitleLabel.Text = "Belum ada buku yang sedang dipegang"
		end
	end
	if guestbookSignButton then
		if libraryState.signedToday then
			guestbookSignButton.Text = "Kunjungan Tercatat Hari Ini ✓"
			guestbookSignButton.BackgroundColor3 = Colors.PrimarySoft
			guestbookSignButton.TextColor3 = Colors.PrimaryText
		else
			guestbookSignButton.Text = "Catat Kunjungan Hari Ini"
			guestbookSignButton.BackgroundColor3 = Colors.Primary
			guestbookSignButton.TextColor3 = Colors.White
		end
	end

	local scroll = guestbookLogScroll
	if not scroll then
		return
	end
	clearChildren(scroll)

	if #libraryState.guestbook == 0 then
		local empty = makeLabel(
			scroll,
			'Belum ada catatan pengunjung hari ini.\nKlik tombol "Catat Kunjungan Hari Ini" untuk menjadi yang pertama!',
			14,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		empty.Size = UDim2.new(1, 0, 0, 96)
		empty.TextWrapped = true
		return
	end

	for i, entry in ipairs(libraryState.guestbook) do
		local row = Instance.new("Frame")
		row.Name = "VisitorRow_" .. tostring(i)
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, 56)
		row.BackgroundColor3 = if i % 2 == 0 then Colors.LedgerAlt else Colors.White
		row.BorderSizePixel = 0
		row.Parent = scroll

		local bottomRule = Instance.new("Frame")
		bottomRule.Name = "Rule"
		bottomRule.AnchorPoint = Vector2.new(0, 1)
		bottomRule.Position = UDim2.fromScale(0, 1)
		bottomRule.Size = UDim2.new(1, 0, 0, 1)
		bottomRule.BackgroundColor3 = Colors.LedgerRule
		bottomRule.BorderSizePixel = 0
		bottomRule.Parent = row

		local numLbl = makeLabel(
			row,
			string.format("%02d", i),
			13,
			Colors.SepiaMuted,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		numLbl.Position = UDim2.fromOffset(10, 0)
		numLbl.Size = UDim2.new(0, 32, 1, 0)

		local nameLbl = makeLabel(
			row,
			entry.name,
			14,
			Colors.SepiaTitle,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameLbl.Position = UDim2.fromOffset(48, 8)
		nameLbl.Size = UDim2.new(1, -168, 0, 20)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local noteLbl = makeLabel(
			row,
			entry.note,
			12,
			Colors.SepiaMuted,
			Enum.Font.Gotham,
			Enum.TextXAlignment.Left
		)
		noteLbl.Position = UDim2.fromOffset(48, 29)
		noteLbl.Size = UDim2.new(1, -168, 0, 18)
		noteLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local timeChip = Instance.new("Frame")
		timeChip.Name = "TimeChip"
		timeChip.AnchorPoint = Vector2.new(1, 0.5)
		timeChip.Position = UDim2.new(1, -12, 0.5, 0)
		timeChip.AutomaticSize = Enum.AutomaticSize.X
		timeChip.Size = UDim2.fromOffset(0, 24)
		timeChip.BackgroundColor3 = Colors.PrimarySoft
		timeChip.BorderSizePixel = 0
		addCorner(timeChip, 6)
		addPadding(timeChip, 0, 8, 0, 8)
		timeChip.Parent = row

		local timeLbl = makeLabel(
			timeChip,
			entry.timeLabel,
			11,
			Colors.PrimaryText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		timeLbl.AutomaticSize = Enum.AutomaticSize.X
		timeLbl.Size = UDim2.fromScale(0, 1)
	end
end

local function buildShelfCards(): ()
	local scroll = shelfScroll
	if not scroll then
		return
	end
	clearChildren(scroll)
	scroll.CanvasPosition = Vector2.new(0, 0)
	updateTabStyles()

	local filtered = getFilteredBooks()

	if #filtered == 0 then
		if shelfCountLabel then
			shelfCountLabel.Text = "Belum ada buku pada rak kategori ini"
		end
		local emptyBox = Instance.new("Frame")
		emptyBox.Name = "EmptyShelf"
		emptyBox.Size = UDim2.new(1, -8, 0, 140)
		emptyBox.BackgroundColor3 = Colors.IvoryPaper
		emptyBox.BorderSizePixel = 0
		addCorner(emptyBox, 12)
		addStroke(emptyBox, Colors.PaperBorder, 1)
		addPadding(emptyBox, 20, 20, 20, 20)
		emptyBox.Parent = scroll

		local msg = makeLabel(
			emptyBox,
			if #books == 0
				then "Koleksi buku sedang disiapkan oleh petugas perpustakaan.\nSilakan kembali sebentar lagi!"
				else 'Belum ada buku pada kategori ini.\nCoba pilih tab "Semua" untuk melihat seluruh koleksi.',
			15,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		msg.Size = UDim2.fromScale(1, 1)
		msg.TextWrapped = true
		return
	end

	local readTotal = countReadBooks()
	if shelfCountLabel then
		shelfCountLabel.Text = string.format(
			"%d Buku ditampilkan  •  %d/%d Sudah Dibaca",
			#filtered,
			readTotal,
			#books
		)
	end

	for index, book in ipairs(filtered) do
		local isRead = libraryState.readBooks[book.id] == true
		local bmPage = libraryState.bookmarks[book.id]
		local isHeld = (libraryState.heldBookId == book.id)

		-- Outer slot holds the physical hardcover book drop shadow, paper edges, shelf shadow & clickable front cover
		local slot = Instance.new("Frame")
		slot.Name = "BookSlot_" .. book.id
		slot.LayoutOrder = index
		slot.BackgroundTransparency = 1
		slot.Parent = scroll

		-- Soft drop shadow beneath the standing portrait book
		local shadow = Instance.new("Frame")
		shadow.Name = "DropShadow"
		shadow.Position = UDim2.fromOffset(5, 7)
		shadow.Size = UDim2.new(1, -6, 1, -10)
		shadow.BackgroundColor3 = Color3.fromRGB(48, 32, 18)
		shadow.BackgroundTransparency = 0.72
		shadow.BorderSizePixel = 0
		shadow.ZIndex = 1
		addCorner(shadow, 8)
		shadow.Parent = slot

		-- Wooden shelf ledge shadow strip at bottom of each book slot
		local shelfLip = Instance.new("Frame")
		shelfLip.Name = "ShelfLedge"
		shelfLip.AnchorPoint = Vector2.new(0, 1)
		shelfLip.Position = UDim2.new(0, -4, 1, 2)
		shelfLip.Size = UDim2.new(1, 8, 0, 5)
		shelfLip.BackgroundColor3 = Colors.ShelfWoodRail
		shelfLip.BackgroundTransparency = 0.15
		shelfLip.BorderSizePixel = 0
		shelfLip.ZIndex = 0
		addCorner(shelfLip, 2)
		shelfLip.Parent = slot

		local shelfLipBottom = Instance.new("Frame")
		shelfLipBottom.AnchorPoint = Vector2.new(0, 1)
		shelfLipBottom.Position = UDim2.fromScale(0, 1)
		shelfLipBottom.Size = UDim2.new(1, 0, 0, 2)
		shelfLipBottom.BackgroundColor3 = Colors.ShelfWoodRailDark
		shelfLipBottom.BorderSizePixel = 0
		shelfLipBottom.ZIndex = 0
		shelfLipBottom.Parent = shelfLip

		-- Stacked crisp white paper edge peeking out the right side of the portrait book
		local paperRight = Instance.new("Frame")
		paperRight.Name = "PaperStackRight"
		paperRight.AnchorPoint = Vector2.new(1, 0)
		paperRight.Position = UDim2.new(1, -1, 0, 5)
		paperRight.Size = UDim2.new(0, 8, 1, -15)
		paperRight.BackgroundColor3 = Colors.PaperEdge1
		paperRight.BorderSizePixel = 0
		paperRight.ZIndex = 2
		addCorner(paperRight, 3)
		addStroke(paperRight, Colors.PaperEdgeLine, 1, 0.25)
		paperRight.Parent = slot

		for _, lx in ipairs({ 2, 5 }) do
			local line = Instance.new("Frame")
			line.Position = UDim2.fromOffset(lx, 2)
			line.Size = UDim2.new(0, 1, 1, -4)
			line.BackgroundColor3 = Colors.PaperEdge3
			line.BorderSizePixel = 0
			line.ZIndex = 3
			line.Parent = paperRight
		end

		-- Main clickable upright hardcover front cover
		local coverAssetId = getBookCoverAssetId(book.coverKey)
		local hasCoverImage = (coverAssetId ~= "")

		local card = Instance.new("TextButton")
		card.Name = "BookCard_" .. book.id
		card.AutoButtonColor = true
		card.Position = UDim2.fromOffset(0, 0)
		card.Size = UDim2.new(1, -7, 1, -6)
		card.BackgroundColor3 = if hasCoverImage
			then Color3.fromRGB(248, 244, 232)
			else book.coverColor
		card.BorderSizePixel = 0
		card.Text = ""
		card.ClipsDescendants = true
		card.ZIndex = 4
		addCorner(card, 7)
		addStroke(
			card,
			if isHeld then Colors.GoldAction else darkenColor(book.coverColor, 0.58),
			if isHeld then 2.5 else 1.2
		)
		card.Parent = slot

		-- Use uploaded illustrated cover PNG directly when available so titles are never double-rendered
		if hasCoverImage then
			local coverImg = Instance.new("ImageLabel")
			coverImg.Name = "CoverImage"
			coverImg.Size = UDim2.fromScale(1, 1)
			coverImg.BackgroundTransparency = 1
			coverImg.Image = coverAssetId
			coverImg.ScaleType = Enum.ScaleType.Fit
			coverImg.ZIndex = 5
			coverImg.Parent = card
		else
			-- Rich procedural vector illustration filling the cover (fallback when no uploaded PNG exists)
			buildProceduralCoverArt(card, book, 5, false)

			-- Deepened bottom gradient scrim so the title & category pill always stay super readable
			local scrim = Instance.new("Frame")
			scrim.Name = "BottomScrim"
			scrim.AnchorPoint = Vector2.new(0, 1)
			scrim.Position = UDim2.fromScale(0, 1)
			scrim.Size = UDim2.fromScale(1, 0.46)
			scrim.BackgroundColor3 = darkenColor(book.coverColor, 0.36)
			scrim.BorderSizePixel = 0
			scrim.ZIndex = 13
			scrim.Parent = card

			local scrimGrad = Instance.new("UIGradient")
			scrimGrad.Rotation = 90
			scrimGrad.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.28, 0.38),
				NumberSequenceKeypoint.new(1, 0.05),
			})
			scrimGrad.Parent = scrim
		end

		-- Realistic vertical hardcover spine shadow on left edge
		local spineWidth = if hasCoverImage then 10 else 13
		local spine = Instance.new("Frame")
		spine.Name = "BookSpine"
		spine.Size = UDim2.new(0, spineWidth, 1, 0)
		spine.BackgroundColor3 = darkenColor(book.coverColor, 0.62)
		spine.BackgroundTransparency = if hasCoverImage then 0.55 else 0
		spine.BorderSizePixel = 0
		spine.ZIndex = 14
		spine.Parent = card

		local spineHighlight = Instance.new("Frame")
		spineHighlight.Position = UDim2.fromOffset(spineWidth - 3, 0)
		spineHighlight.Size = UDim2.new(0, 2, 1, 0)
		spineHighlight.BackgroundColor3 = Colors.White
		spineHighlight.BackgroundTransparency = 0.72
		spineHighlight.BorderSizePixel = 0
		spineHighlight.ZIndex = 15
		spineHighlight.Parent = spine

		local hingeGroove = Instance.new("Frame")
		hingeGroove.Position = UDim2.fromOffset(spineWidth - 1, 0)
		hingeGroove.Size = UDim2.new(0, 2, 1, 0)
		hingeGroove.BackgroundColor3 = Color3.new(0, 0, 0)
		hingeGroove.BackgroundTransparency = 0.65
		hingeGroove.BorderSizePixel = 0
		hingeGroove.ZIndex = 15
		hingeGroove.Parent = spine

		-- Subtle cream/gold inner cover decorative border frame
		local innerBorder = Instance.new("Frame")
		innerBorder.Name = "GoldCoverFrame"
		innerBorder.Position = UDim2.fromOffset(if hasCoverImage then 12 else 18, 6)
		innerBorder.Size = UDim2.new(1, if hasCoverImage then -18 else -24, 1, -12)
		innerBorder.BackgroundTransparency = 1
		innerBorder.ZIndex = 15
		addCorner(innerBorder, 4)
		addStroke(innerBorder, Colors.GoldCream, 1, if hasCoverImage then 0.62 else 0.48)
		innerBorder.Parent = card

		-- Miniature crimson bookmark ribbon peeking down top-right when bookmarked
		if bmPage ~= nil then
			local miniRibbon = Instance.new("Frame")
			miniRibbon.Name = "CoverBookmark"
			miniRibbon.AnchorPoint = Vector2.new(1, 0)
			miniRibbon.Position = UDim2.new(1, -12, 0, 0)
			miniRibbon.Size = UDim2.fromOffset(12, 26)
			miniRibbon.BackgroundColor3 = Colors.BookmarkRed
			miniRibbon.BorderSizePixel = 0
			miniRibbon.ZIndex = 18
			addCorner(miniRibbon, 2)
			addStroke(miniRibbon, Colors.BookmarkRedDark, 1, 0.2)
			miniRibbon.Parent = card

			local miniGold = Instance.new("Frame")
			miniGold.Position = UDim2.new(0.5, -1, 0, 0)
			miniGold.Size = UDim2.new(0, 2, 1, -4)
			miniGold.BackgroundColor3 = Colors.BookmarkGoldLine
			miniGold.BackgroundTransparency = 0.4
			miniGold.BorderSizePixel = 0
			miniGold.ZIndex = 19
			miniGold.Parent = miniRibbon

			local miniTip = Instance.new("Frame")
			miniTip.AnchorPoint = Vector2.new(0.5, 1)
			miniTip.Position = UDim2.new(0.5, 0, 1, -1)
			miniTip.Size = UDim2.new(1, -2, 0, 3)
			miniTip.BackgroundColor3 = Colors.BookmarkGoldLine
			miniTip.BorderSizePixel = 0
			miniTip.ZIndex = 19
			miniTip.Parent = miniRibbon
		end

		if hasCoverImage then
			-- Tiny corner status pill ONLY when read or currently held
			if isRead or isHeld then
				local statusPill = Instance.new("Frame")
				statusPill.Name = "CoverStatusPill"
				statusPill.AnchorPoint = Vector2.new(1, 1)
				statusPill.Position = UDim2.new(1, -7, 1, -7)
				statusPill.AutomaticSize = Enum.AutomaticSize.X
				statusPill.Size = UDim2.fromOffset(0, 18)
				statusPill.BackgroundColor3 = if isRead then Colors.CompleteBg else Colors.GoldBg
				statusPill.BorderSizePixel = 0
				statusPill.ZIndex = 18
				addCorner(statusPill, 5)
				addStroke(
					statusPill,
					if isRead then Colors.CompleteBorder else Colors.GoldLine,
					1,
					0.15
				)
				addPadding(statusPill, 0, 6, 0, 6)
				statusPill.Parent = card

				local statusLbl = makeLabel(
					statusPill,
					if isRead then "✓ Dibaca" else "Dipegang",
					8,
					if isRead then Colors.CompleteText else Colors.GoldText,
					Enum.Font.GothamBold,
					Enum.TextXAlignment.Center
				)
				statusLbl.AutomaticSize = Enum.AutomaticSize.X
				statusLbl.Size = UDim2.fromScale(0, 1)
				statusLbl.ZIndex = 19
			end
		else
			-- Top bar on procedural fallback cover: Grade pill + Page count chip
			local topRow = Instance.new("Frame")
			topRow.Name = "CoverTopBar"
			topRow.Position = UDim2.fromOffset(22, 10)
			topRow.Size = UDim2.new(1, -30, 0, 20)
			topRow.BackgroundTransparency = 1
			topRow.ZIndex = 16
			topRow.Parent = card

			local gradeTag = Instance.new("Frame")
			gradeTag.Name = "GradeTag"
			gradeTag.AutomaticSize = Enum.AutomaticSize.X
			gradeTag.Size = UDim2.fromOffset(0, 18)
			gradeTag.BackgroundColor3 = Colors.GradeBadgeBg
			gradeTag.BorderSizePixel = 0
			gradeTag.ZIndex = 16
			addCorner(gradeTag, 4)
			addPadding(gradeTag, 0, 6, 0, 6)
			gradeTag.Parent = topRow

			local gradeLbl = makeLabel(
				gradeTag,
				book.gradeRange,
				9,
				Colors.GradeBadgeText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			gradeLbl.AutomaticSize = Enum.AutomaticSize.X
			gradeLbl.Size = UDim2.fromScale(0, 1)
			gradeLbl.ZIndex = 17

			local pagesChip = Instance.new("Frame")
			pagesChip.Name = "PageCountChip"
			pagesChip.AnchorPoint = Vector2.new(1, 0)
			pagesChip.Position = UDim2.fromScale(1, 0)
			pagesChip.AutomaticSize = Enum.AutomaticSize.X
			pagesChip.Size = UDim2.fromOffset(0, 18)
			pagesChip.BackgroundColor3 = Color3.new(0, 0, 0)
			pagesChip.BackgroundTransparency = 0.5
			pagesChip.BorderSizePixel = 0
			pagesChip.ZIndex = 16
			addCorner(pagesChip, 4)
			addPadding(pagesChip, 0, 5, 0, 5)
			pagesChip.Parent = topRow

			local pagesLbl = makeLabel(
				pagesChip,
				string.format("%d h", #book.pages),
				9,
				Colors.White,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			pagesLbl.AutomaticSize = Enum.AutomaticSize.X
			pagesLbl.Size = UDim2.fromScale(0, 1)
			pagesLbl.ZIndex = 17

			-- Bottom title & category block right on the procedural fallback cover
			local titleBlock = Instance.new("Frame")
			titleBlock.Name = "CoverTitleBlock"
			titleBlock.AnchorPoint = Vector2.new(0, 1)
			titleBlock.Position = UDim2.new(0, 21, 1, -10)
			titleBlock.Size = UDim2.new(1, -29, 0, 92)
			titleBlock.BackgroundTransparency = 1
			titleBlock.ZIndex = 16
			titleBlock.Parent = card

			local tbLayout = Instance.new("UIListLayout")
			tbLayout.FillDirection = Enum.FillDirection.Vertical
			tbLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
			tbLayout.Padding = UDim.new(0, 4)
			tbLayout.SortOrder = Enum.SortOrder.LayoutOrder
			tbLayout.Parent = titleBlock

			-- Subtle gold rule above category/title
			local goldDivider = Instance.new("Frame")
			goldDivider.LayoutOrder = 1
			goldDivider.Size = UDim2.new(0.45, 0, 0, 1.5)
			goldDivider.BackgroundColor3 = Colors.GoldCream
			goldDivider.BackgroundTransparency = 0.25
			goldDivider.BorderSizePixel = 0
			goldDivider.ZIndex = 16
			goldDivider.Parent = titleBlock

			-- Category pill + optional status chip
			local pillRow = Instance.new("Frame")
			pillRow.LayoutOrder = 2
			pillRow.Size = UDim2.new(1, 0, 0, 18)
			pillRow.BackgroundTransparency = 1
			pillRow.ZIndex = 16
			pillRow.Parent = titleBlock

			local pillLayout = Instance.new("UIListLayout")
			pillLayout.FillDirection = Enum.FillDirection.Horizontal
			pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			pillLayout.Padding = UDim.new(0, 4)
			pillLayout.Parent = pillRow

			local catPill = Instance.new("Frame")
			catPill.AutomaticSize = Enum.AutomaticSize.X
			catPill.Size = UDim2.fromOffset(0, 16)
			catPill.BackgroundColor3 = Colors.White
			catPill.BackgroundTransparency = 0.1
			catPill.BorderSizePixel = 0
			catPill.ZIndex = 16
			addCorner(catPill, 4)
			addPadding(catPill, 0, 5, 0, 5)
			catPill.Parent = pillRow

			local catLbl = makeLabel(
				catPill,
				book.category,
				8,
				darkenColor(book.coverColor, 0.55),
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			catLbl.AutomaticSize = Enum.AutomaticSize.X
			catLbl.Size = UDim2.fromScale(0, 1)
			catLbl.ZIndex = 17

			if isRead then
				local donePill = Instance.new("Frame")
				donePill.AutomaticSize = Enum.AutomaticSize.X
				donePill.Size = UDim2.fromOffset(0, 16)
				donePill.BackgroundColor3 = Colors.CompleteBg
				donePill.BorderSizePixel = 0
				donePill.ZIndex = 16
				addCorner(donePill, 4)
				addPadding(donePill, 0, 5, 0, 5)
				donePill.Parent = pillRow

				local dLbl = makeLabel(
					donePill,
					"✓ Dibaca",
					8,
					Colors.CompleteText,
					Enum.Font.GothamBold,
					Enum.TextXAlignment.Center
				)
				dLbl.AutomaticSize = Enum.AutomaticSize.X
				dLbl.Size = UDim2.fromScale(0, 1)
				dLbl.ZIndex = 17
			elseif isHeld then
				local hPill = Instance.new("Frame")
				hPill.AutomaticSize = Enum.AutomaticSize.X
				hPill.Size = UDim2.fromOffset(0, 16)
				hPill.BackgroundColor3 = Colors.GoldBg
				hPill.BorderSizePixel = 0
				hPill.ZIndex = 16
				addCorner(hPill, 4)
				addPadding(hPill, 0, 5, 0, 5)
				hPill.Parent = pillRow

				local hLbl = makeLabel(
					hPill,
					"Dipegang",
					8,
					Colors.GoldText,
					Enum.Font.GothamBold,
					Enum.TextXAlignment.Center
				)
				hLbl.AutomaticSize = Enum.AutomaticSize.X
				hLbl.Size = UDim2.fromScale(0, 1)
				hLbl.ZIndex = 17
			end

			-- Actual book short title right on the illustrated cover!
			local titleLbl = makeLabel(
				titleBlock,
				book.title,
				math.floor(13 * math.clamp(textScale, 0.9, 1.12) + 0.5),
				Colors.White,
				Enum.Font.Merriweather,
				Enum.TextXAlignment.Left
			)
			titleLbl.LayoutOrder = 3
			titleLbl.Size = UDim2.new(1, 0, 0, 44)
			titleLbl.TextWrapped = true
			titleLbl.TextYAlignment = Enum.TextYAlignment.Bottom
			titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
			titleLbl.TextStrokeColor3 = Color3.new(0, 0, 0)
			titleLbl.TextStrokeTransparency = 0.55
			titleLbl.ZIndex = 16

			-- Author micro line
			local authorLbl = makeLabel(
				titleBlock,
				book.author,
				9,
				Color3.fromRGB(246, 238, 220),
				Enum.Font.GothamMedium,
				Enum.TextXAlignment.Left
			)
			authorLbl.LayoutOrder = 4
			authorLbl.Size = UDim2.new(1, 0, 0, 12)
			authorLbl.TextTruncate = Enum.TextTruncate.AtEnd
			authorLbl.ZIndex = 16
		end

		card.Activated:Connect(function()
			playClick()
			selectedBook = book
			local savedPage = libraryState.bookmarks[book.id]
			if savedPage and savedPage >= 1 and savedPage <= #book.pages then
				currentPageIndex = savedPage
			else
				currentPageIndex = 1
			end
			if shelfView then
				shelfView.Visible = false
			end
			if guestbookView then
				guestbookView.Visible = false
			end
			if readerView then
				readerView.Visible = true
			end
			currentMode = "reader"
			renderReaderPage()
		end)
	end

	updateShelfGridCellSize()
end

local function showView(mode: "shelf" | "reader" | "guestbook"): ()
	currentMode = mode
	if shelfView then
		shelfView.Visible = (mode == "shelf")
	end
	if readerView then
		readerView.Visible = (mode == "reader")
	end
	if guestbookView then
		guestbookView.Visible = (mode == "guestbook")
	end

	if mode == "shelf" then
		if headerTitleLabel then
			headerTitleLabel.Text = "Perpustakaan Tunas Ilmu"
		end
		if headerSubtitleLabel then
			headerSubtitleLabel.Text = "Rak Buku & Cerpen Pilihan Siswa • " .. Config.SCHOOL_NAME
		end
		buildShelfCards()
	elseif mode == "guestbook" then
		if headerTitleLabel then
			headerTitleLabel.Text = "Buku Tamu & Sirkulasi"
		end
		if headerSubtitleLabel then
			headerSubtitleLabel.Text = "Catatan Kunjungan Perpustakaan • " .. Config.SCHOOL_NAME
		end
		buildGuestbookView()
	else
		renderReaderPage()
	end
end

local function fetchLibraryStateAsync(): ()
	task.spawn(function()
		local remotes = getRemotesAsync()
		if not remotes then
			return
		end
		local ok, a, b = pcall(function()
			return remotes.GetLibraryState:InvokeServer()
		end)
		if not ok then
			return
		end
		local payload: any = nil
		if type(a) == "table" then
			payload = a
		elseif a == true and type(b) == "table" then
			payload = b
		end
		if payload ~= nil then
			mergeLibraryStatePayload(payload)
			if isOpenState then
				if currentMode == "shelf" then
					buildShelfCards()
				elseif currentMode == "reader" then
					renderReaderPage()
				elseif currentMode == "guestbook" then
					buildGuestbookView()
				end
			end
		end
	end)
end

local function handlePickupBook(): ()
	local book = selectedBook
	if not book then
		return
	end
	playClick()
	libraryState.heldBookId = book.id
	libraryState.borrowedCount = math.max(libraryState.borrowedCount, 1)
	updateReaderActionButtons()
	showInlineNotice("Buku diambil & dipegang: " .. book.title)

	task.spawn(function()
		local remotes = getRemotesAsync()
		if remotes then
			pcall(function()
				remotes.PickupBook:FireServer(book.id)
			end)
		end
	end)
end

local function handleToggleBookmark(): ()
	local book = selectedBook
	if not book or currentMode ~= "reader" then
		return
	end
	playClick()

	local spread = isSpreadMode()
	local visibleRight = if spread then currentPageIndex + 1 else currentPageIndex
	local existing = libraryState.bookmarks[book.id]

	local targetPage: number
	local isClearing = (
		existing ~= nil
		and existing >= currentPageIndex
		and existing <= visibleRight
	)
	if isClearing and existing ~= nil then
		targetPage = existing
		libraryState.bookmarks[book.id] = nil
		showInlineNotice("Penanda halaman dihapus.")
	else
		targetPage = currentPageIndex
		libraryState.bookmarks[book.id] = targetPage
		showInlineNotice(string.format("Halaman %d ditandai dengan pita merah!", targetPage))
	end

	renderReaderPage()

	task.spawn(function()
		local remotes = getRemotesAsync()
		if remotes then
			pcall(function()
				remotes.ToggleBookmark:FireServer(book.id, targetPage)
			end)
		end
	end)
end

local function handleSignGuestbook(): ()
	playClick()
	local localPlayer = Players.LocalPlayer
	local displayName = if localPlayer then localPlayer.DisplayName else "Siswa"

	if guestbookSignButton then
		guestbookSignButton.Active = false
		guestbookSignButton.Text = "Mencatat..."
	end

	task.spawn(function()
		local remotes = getRemotesAsync()
		local ok = false
		local a: any = nil
		local b: any = nil
		if remotes then
			ok, a, b = pcall(function()
				return remotes.SignGuestbook:InvokeServer()
			end)
		end

		if ok then
			if type(a) == "table" then
				mergeLibraryStatePayload(a)
			elseif a == true and type(b) == "table" then
				mergeLibraryStatePayload(b)
			end
		end

		libraryState.signedToday = true
		local alreadyListed = false
		for _, entry in ipairs(libraryState.guestbook) do
			if entry.name == displayName then
				alreadyListed = true
				break
			end
		end
		if not alreadyListed then
			local nowLabel = "Baru saja"
			local dateOk, formatted = pcall(function()
				return os.date("%d/%m %H:%M")
			end)
			if dateOk and type(formatted) == "string" then
				nowLabel = formatted
			end
			table.insert(libraryState.guestbook, 1, {
				name = displayName,
				timeLabel = nowLabel,
				note = string.format("Sudah membaca %d buku", countReadBooks()),
			})
		end

		if guestbookSignButton then
			guestbookSignButton.Active = true
		end
		buildGuestbookView()
		showInlineNotice("Kunjungan hari ini berhasil dicatat!")
	end)
end

local function stepPage(direction: number): ()
	local book = selectedBook
	if not book or currentMode ~= "reader" then
		return
	end
	local step = if isSpreadMode() then 2 else 1
	local delta = if direction >= 0 then step else -step
	local target = currentPageIndex + delta
	local totalPages = math.max(#book.pages, 1)

	if direction < 0 and currentPageIndex <= 1 then
		return
	end
	if direction > 0 then
		if isSpreadMode() and currentPageIndex + 2 > totalPages then
			return
		end
		if not isSpreadMode() and currentPageIndex >= totalPages then
			return
		end
	end

	playClick()
	currentPageIndex = math.clamp(target, 1, totalPages)
	renderReaderPage()
end

local function buildSinglePageColumn(
	parent: Frame,
	name: string,
	isRight: boolean
): (
	ScrollingFrame,
	TextLabel,
	TextLabel,
	TextLabel,
	TextLabel,
	Frame
)
	local page = Instance.new("Frame")
	page.Name = name
	page.BackgroundColor3 = Colors.IvoryPaper
	page.BorderSizePixel = 0
	page.ClipsDescendants = true
	page.ZIndex = 14
	page.Parent = parent

	if not isRight then
		leftPageFrame = page
	end

	-- Running header on every page
	local runningHeader = makeLabel(
		page,
		"Perpustakaan Tunas Ilmu",
		10,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium,
		if isRight then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left
	)
	runningHeader.Name = "RunningHeader"
	runningHeader.Position = UDim2.fromOffset(20, 5)
	runningHeader.Size = UDim2.new(1, -40, 0, 14)
	runningHeader.TextTruncate = Enum.TextTruncate.AtEnd
	runningHeader.ZIndex = 15

	local runningRule = Instance.new("Frame")
	runningRule.Name = "RunningHeaderRule"
	runningRule.Position = UDim2.fromOffset(20, 20)
	runningRule.Size = UDim2.new(1, -40, 0, 1)
	runningRule.BackgroundColor3 = Colors.LedgerRule
	runningRule.BorderSizePixel = 0
	runningRule.ZIndex = 15
	runningRule.Parent = page

	if isRight then
		rightRunningRule = runningRule
	else
		leftRunningRule = runningRule
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name .. "Scroll"
	scroll.Position = UDim2.fromOffset(0, 22)
	scroll.Size = UDim2.new(1, 0, 1, -50)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.PaperBorder
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.ZIndex = 15
	scroll.Parent = page
	local scrollPad = addPadding(scroll, 8, 18, 12, 20)
	if isRight then
		rightScrollPadding = scrollPad
	else
		leftScrollPadding = scrollPad
	end

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 7)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	-- Page 1 header ornament (only attached to left page, toggled dynamically when currentPageIndex == 1)
	if not isRight then
		local ornament = Instance.new("Frame")
		ornament.Name = "Page1Ornament"
		ornament.LayoutOrder = 0
		ornament.Size = UDim2.new(1, 0, 0, 58)
		ornament.BackgroundColor3 = Color3.fromRGB(246, 238, 218)
		ornament.BorderSizePixel = 0
		ornament.Visible = false
		ornament.ZIndex = 15
		addCorner(ornament, 8)
		addStroke(ornament, Colors.GoldLine, 1, 0.35)
		addPadding(ornament, 5, 10, 5, 8)
		ornament.Parent = scroll
		leftPage1Ornament = ornament

		local iconHost = Instance.new("Frame")
		iconHost.Name = "MiniCoverBadge"
		iconHost.Size = UDim2.fromOffset(36, 48)
		iconHost.BackgroundColor3 = Color3.fromRGB(248, 244, 232)
		iconHost.BorderSizePixel = 0
		iconHost.ClipsDescendants = true
		iconHost.ZIndex = 16
		addCorner(iconHost, 5)
		addStroke(iconHost, Colors.GoldLine, 1, 0.2)
		iconHost.Parent = ornament
		leftPage1IconHost = iconHost

		local infoCol = Instance.new("Frame")
		infoCol.Name = "OrnamentMeta"
		infoCol.Position = UDim2.fromOffset(46, 0)
		infoCol.Size = UDim2.new(1, -46, 1, 0)
		infoCol.BackgroundTransparency = 1
		infoCol.ZIndex = 16
		infoCol.Parent = ornament

		local ornTag = makeLabel(
			infoCol,
			"✦  KOLEKSI BACAAN SISWA  ✦",
			8,
			Colors.GoldText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		ornTag.Size = UDim2.new(1, 0, 0, 12)
		ornTag.ZIndex = 16

		local ornTitle = makeLabel(
			infoCol,
			"",
			12,
			Colors.SepiaTitle,
			Enum.Font.Merriweather,
			Enum.TextXAlignment.Left
		)
		ornTitle.Position = UDim2.fromOffset(0, 13)
		ornTitle.Size = UDim2.new(1, 0, 0, 18)
		ornTitle.TextTruncate = Enum.TextTruncate.AtEnd
		ornTitle.ZIndex = 16
		leftPage1TitleLabel = ornTitle

		local ornAuthor = makeLabel(
			infoCol,
			"",
			10,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		ornAuthor.Position = UDim2.fromOffset(0, 32)
		ornAuthor.Size = UDim2.new(1, 0, 0, 14)
		ornAuthor.TextTruncate = Enum.TextTruncate.AtEnd
		ornAuthor.ZIndex = 16
		leftPage1MetaLabel = ornAuthor
	end

	local chapterLbl = makeLabel(
		scroll,
		"Bab 1",
		19,
		Colors.SepiaTitle,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Left
	)
	chapterLbl.Name = "ChapterTitle"
	chapterLbl.LayoutOrder = 1
	chapterLbl.Size = UDim2.fromScale(1, 0)
	chapterLbl.AutomaticSize = Enum.AutomaticSize.Y
	chapterLbl.TextWrapped = true
	chapterLbl.ZIndex = 15

	local rule = Instance.new("Frame")
	rule.Name = "TitleDivider"
	rule.LayoutOrder = 2
	rule.Size = UDim2.new(1, 0, 0, 1.5)
	rule.BackgroundColor3 = Colors.PageRule
	rule.BorderSizePixel = 0
	rule.ZIndex = 15
	rule.Parent = scroll

	local illusFrame = Instance.new("Frame")
	illusFrame.Name = "IllustrationFrame"
	illusFrame.LayoutOrder = 3
	illusFrame.Size = UDim2.fromScale(1, 0)
	illusFrame.AutomaticSize = Enum.AutomaticSize.Y
	illusFrame.BackgroundColor3 = Color3.fromRGB(246, 238, 218)
	illusFrame.BorderSizePixel = 0
	illusFrame.Visible = false
	illusFrame.ZIndex = 15
	addCorner(illusFrame, 8)
	addStroke(illusFrame, Colors.PageRule, 1, 0.25)
	addPadding(illusFrame, 6, 6, 6, 6)
	illusFrame.Parent = scroll

	local illusLayout = Instance.new("UIListLayout")
	illusLayout.FillDirection = Enum.FillDirection.Vertical
	illusLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	illusLayout.Padding = UDim.new(0, 3)
	illusLayout.SortOrder = Enum.SortOrder.LayoutOrder
	illusLayout.Parent = illusFrame

	local illusImage = Instance.new("ImageLabel")
	illusImage.Name = "IllustrationImage"
	illusImage.LayoutOrder = 1
	illusImage.Size = UDim2.fromOffset(136, 136)
	illusImage.BackgroundTransparency = 1
	illusImage.ScaleType = Enum.ScaleType.Fit
	illusImage.ZIndex = 16
	addCorner(illusImage, 6)
	illusImage.Parent = illusFrame

	local illusCaption = makeLabel(
		illusFrame,
		"",
		10,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	illusCaption.Name = "IllustrationCaption"
	illusCaption.LayoutOrder = 2
	illusCaption.Size = UDim2.new(1, 0, 0, 14)
	illusCaption.TextTruncate = Enum.TextTruncate.AtEnd
	illusCaption.ZIndex = 16

	if isRight then
		rightIllusFrame = illusFrame
		rightIllusImage = illusImage
		rightIllusCaption = illusCaption
	else
		leftIllusFrame = illusFrame
		leftIllusImage = illusImage
		leftIllusCaption = illusCaption
	end

	local bodyLbl = makeLabel(
		scroll,
		"",
		15,
		Colors.SepiaBody,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Left
	)
	bodyLbl.Name = "BodyText"
	bodyLbl.LayoutOrder = 4
	bodyLbl.Size = UDim2.fromScale(1, 0)
	bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
	bodyLbl.TextWrapped = true
	bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
	bodyLbl.LineHeight = 1.5
	bodyLbl.ZIndex = 15

	-- Bottom decorative page number badge
	local numRule = Instance.new("Frame")
	numRule.Name = "FooterHairline"
	numRule.AnchorPoint = Vector2.new(0.5, 1)
	numRule.Position = UDim2.new(0.5, 0, 1, -26)
	numRule.Size = UDim2.new(1, -40, 0, 1)
	numRule.BackgroundColor3 = Colors.LedgerRule
	numRule.BorderSizePixel = 0
	numRule.ZIndex = 15
	numRule.Parent = page

	if isRight then
		rightFooterHairline = numRule
	else
		leftFooterHairline = numRule
	end

	local pageNumBadge = Instance.new("Frame")
	pageNumBadge.Name = "PageNumberBadge"
	pageNumBadge.AnchorPoint = Vector2.new(0.5, 1)
	pageNumBadge.Position = UDim2.new(0.5, 0, 1, -4)
	pageNumBadge.AutomaticSize = Enum.AutomaticSize.X
	pageNumBadge.Size = UDim2.fromOffset(58, 20)
	pageNumBadge.BackgroundColor3 = Color3.fromRGB(246, 238, 220)
	pageNumBadge.BorderSizePixel = 0
	pageNumBadge.ZIndex = 15
	addCorner(pageNumBadge, 10)
	addStroke(pageNumBadge, Colors.GoldLine, 1, 0.4)
	addPadding(pageNumBadge, 0, 8, 0, 8)
	pageNumBadge.Parent = page

	local pageNum = makeLabel(
		pageNumBadge,
		"—  1  —",
		11,
		Colors.SepiaMuted,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Center
	)
	pageNum.Name = "PageNumber"
	pageNum.AutomaticSize = Enum.AutomaticSize.X
	pageNum.Size = UDim2.fromScale(0, 1)
	pageNum.ZIndex = 16

	local ribbon = createBookmarkRibbon(page, 18)

	if isRight then
		rightPageFrame = page
	end

	return scroll, runningHeader, chapterLbl, bodyLbl, pageNum, ribbon
end

local function buildModal(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.Name = "ModalRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 10
	root.Parent = gui
	modalRoot = root

	-- Translucent backdrop without BlurEffect
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.26
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 10
	backdrop.Parent = root

	backdrop.Activated:Connect(function()
		playClick()
		BookReaderUI.close()
	end)

	-- Responsive modal window centered inside Roblox's safe area (IgnoreGuiInset = false)
	local card = Instance.new("Frame")
	card.Name = "ReaderWindow"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.94, 0.92)
	card.BackgroundColor3 = Colors.ShelfBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 11
	addCorner(card, 16)
	addStroke(card, Colors.ShelfBorder, 1.5)
	card.Parent = root
	modalWindow = card

	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(1080, 740)
	maxSize.MinSize = Vector2.new(280, 240)
	maxSize.Parent = card
	modalSizeConstraint = maxSize

	-- Dark-green school header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 52)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.ZIndex = 20
	header.Parent = card
	headerFrame = header

	local titleGroup = Instance.new("Frame")
	titleGroup.Name = "TitleGroup"
	titleGroup.BackgroundTransparency = 1
	titleGroup.Position = UDim2.fromOffset(16, 6)
	titleGroup.Size = UDim2.new(1, -124, 1, -12)
	titleGroup.ZIndex = 21
	titleGroup.Parent = header
	headerTitleGroup = titleGroup

	local titleLbl = makeLabel(
		titleGroup,
		"Perpustakaan Tunas Ilmu",
		17,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLbl.Size = UDim2.new(1, 0, 0, 22)
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 21
	headerTitleLabel = titleLbl

	local subLbl = makeLabel(
		titleGroup,
		"Rak Buku & Cerpen Pilihan Siswa • " .. Config.SCHOOL_NAME,
		11,
		Colors.HeaderSub,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	subLbl.Position = UDim2.fromOffset(0, 22)
	subLbl.Size = UDim2.new(1, 0, 0, 16)
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	subLbl.ZIndex = 21
	headerSubtitleLabel = subLbl

	-- Padded inward so it clears edge cleanly
	local closeBtn = makeButton(header, "Tutup", Colors.CloseBg, Colors.CloseText, 14)
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(88, MIN_TOUCH_SIZE)
	closeBtn.ZIndex = 21
	addCorner(closeBtn, 10)
	closeBtn.Activated:Connect(function()
		playClick()
		BookReaderUI.close()
	end)
	closeButtonRef = closeBtn

	-- Inline status toast pill (inside modal, no blur)
	local inlineToast =
		makeLabel(card, "", 13, Colors.White, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
	inlineToast.Name = "InlineNotice"
	inlineToast.AnchorPoint = Vector2.new(0.5, 0)
	inlineToast.Position = UDim2.new(0.5, 0, 0, 58)
	inlineToast.AutomaticSize = Enum.AutomaticSize.X
	inlineToast.Size = UDim2.fromOffset(0, 34)
	inlineToast.BackgroundTransparency = 0.08
	inlineToast.BackgroundColor3 = Colors.HeaderBg
	inlineToast.Visible = false
	inlineToast.ZIndex = 40
	addCorner(inlineToast, 10)
	addPadding(inlineToast, 0, 16, 0, 16)
	toastBanner = inlineToast
	inlineToastRef = inlineToast

	local contentArea = Instance.new("Frame")
	contentArea.Name = "ContentArea"
	contentArea.Position = UDim2.fromOffset(0, 52)
	contentArea.Size = UDim2.new(1, 0, 1, -52)
	contentArea.BackgroundTransparency = 1
	contentArea.ZIndex = 12
	contentArea.Parent = card
	contentAreaFrame = contentArea

	-- =========================================================================
	-- VIEW 1: Shelf / Library Catalog with Illustrated Portrait Books & Tabs
	-- =========================================================================
	local shelf = Instance.new("Frame")
	shelf.Name = "ShelfView"
	shelf.Size = UDim2.fromScale(1, 1)
	shelf.BackgroundTransparency = 1
	shelf.Parent = contentArea
	shelfPaddingRef = addPadding(shelf, 10, 14, 10, 14)
	shelfView = shelf

	-- Sleek responsive hero strip above category tabs & grid
	local signsTable = (AssetIds :: any).LibrarySigns
	local bannerAssetId = if type(signsTable) == "table"
		then normalizeAssetId(signsTable.banner_perpustakaan_tunas_ilmu)
		else ""
	hasShelfBanner = (bannerAssetId ~= "")
	shelfBannerFrame = nil
	shelfBannerTextGroup = nil
	local bannerOffset = 0
	if hasShelfBanner then
		local bannerHeight = 64
		bannerOffset = bannerHeight + 6

		local bannerFrame = Instance.new("Frame")
		bannerFrame.Name = "ShelfBanner"
		bannerFrame.Position = UDim2.fromOffset(0, 0)
		bannerFrame.Size = UDim2.new(1, 0, 0, bannerHeight)
		bannerFrame.BackgroundColor3 = Color3.fromRGB(224, 240, 228)
		bannerFrame.BorderSizePixel = 0
		bannerFrame.ClipsDescendants = true
		addCorner(bannerFrame, 10)
		addStroke(bannerFrame, Colors.ShelfBorder, 1, 0.3)
		addGradient(bannerFrame, Color3.fromRGB(224, 240, 228), Color3.fromRGB(246, 241, 228), 0)
		bannerFrame.Parent = shelf
		shelfBannerFrame = bannerFrame

		-- Left: banner art locked to natural 2.7:1 aspect ratio so no empty sidebars appear
		local bannerImageBox = Instance.new("Frame")
		bannerImageBox.Name = "BannerImageBox"
		bannerImageBox.Position = UDim2.fromOffset(0, 0)
		bannerImageBox.Size = UDim2.fromOffset(172, bannerHeight)
		bannerImageBox.BackgroundTransparency = 1
		bannerImageBox.BorderSizePixel = 0
		bannerImageBox.ClipsDescendants = true
		addCorner(bannerImageBox, 10)
		bannerImageBox.Parent = bannerFrame

		local bannerImg = Instance.new("ImageLabel")
		bannerImg.Name = "BannerImage"
		bannerImg.Size = UDim2.fromScale(1, 1)
		bannerImg.BackgroundTransparency = 1
		bannerImg.Image = bannerAssetId
		bannerImg.ScaleType = Enum.ScaleType.Fit
		bannerImg.Parent = bannerImageBox

		-- Right: crisp school reading room copy (hidden on narrow widths < 520px)
		local bannerText = Instance.new("Frame")
		bannerText.Name = "BannerTextGroup"
		bannerText.Position = UDim2.fromOffset(186, 0)
		bannerText.Size = UDim2.new(1, -198, 1, 0)
		bannerText.BackgroundTransparency = 1
		bannerText.Parent = bannerFrame
		shelfBannerTextGroup = bannerText

		local bTitle = makeLabel(
			bannerText,
			"Ruang Baca SD Negeri Cimpon",
			15,
			Colors.HeaderBg,
			Enum.Font.Merriweather,
			Enum.TextXAlignment.Left
		)
		bTitle.Name = "BannerTitle"
		bTitle.Position = UDim2.fromOffset(0, 10)
		bTitle.Size = UDim2.new(1, 0, 0, 20)
		bTitle.TextTruncate = Enum.TextTruncate.AtEnd

		local bDivider = Instance.new("Frame")
		bDivider.Name = "BannerAccentDivider"
		bDivider.Position = UDim2.fromOffset(0, 32)
		bDivider.Size = UDim2.fromOffset(64, 2)
		bDivider.BackgroundColor3 = Colors.GoldLine
		bDivider.BorderSizePixel = 0
		bDivider.Parent = bannerText

		local bSub = makeLabel(
			bannerText,
			"Pilih buku untuk membaca atau pegang di tangan",
			11,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		bSub.Name = "BannerSubtitle"
		bSub.Position = UDim2.fromOffset(0, 37)
		bSub.Size = UDim2.new(1, 0, 0, 16)
		bSub.TextTruncate = Enum.TextTruncate.AtEnd
	end

	-- Horizontally scrollable category tab strip (includes "Pelajaran", all >= 44px touch target)
	local tabScroll = Instance.new("ScrollingFrame")
	tabScroll.Name = "CategoryTabs"
	tabScroll.Position = UDim2.fromOffset(0, bannerOffset)
	tabScroll.Size = UDim2.new(1, -112, 0, MIN_TOUCH_SIZE + 4)
	tabScroll.BackgroundTransparency = 1
	tabScroll.BorderSizePixel = 0
	tabScroll.ScrollingDirection = Enum.ScrollingDirection.X
	tabScroll.ScrollBarThickness = 2
	tabScroll.ScrollBarImageColor3 = Colors.ShelfBorder
	tabScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabScroll.CanvasSize = UDim2.fromScale(0, 0)
	tabScroll.Parent = shelf
	shelfCategoryTabs = tabScroll

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabScroll

	table.clear(shelfTabButtons)
	for i, tab in ipairs(CATEGORY_TABS) do
		local btn = makeButton(
			tabScroll,
			tab.label,
			Colors.TabInactiveBg,
			Colors.TabInactiveText,
			13,
			Enum.Font.GothamBold
		)
		btn.Name = "Tab_" .. tab.key
		btn.LayoutOrder = i
		btn.AutomaticSize = Enum.AutomaticSize.X
		btn.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
		addCorner(btn, 10)
		addStroke(btn, Colors.TabInactiveBorder, 1)
		addPadding(btn, 0, 14, 0, 14)
		btn.Activated:Connect(function()
			playClick()
			activeShelfCategory = tab.key
			buildShelfCards()
		end)
		shelfTabButtons[tab.key] = btn
	end

	local guestbookShortcut =
		makeButton(shelf, "Buku Tamu", Colors.IvoryPaper, Colors.SepiaTitle, 12)
	guestbookShortcut.Name = "OpenGuestbookButton"
	guestbookShortcut.AnchorPoint = Vector2.new(1, 0)
	guestbookShortcut.Position = UDim2.new(1, 0, 0, bannerOffset + 1)
	guestbookShortcut.Size = UDim2.fromOffset(104, MIN_TOUCH_SIZE)
	addCorner(guestbookShortcut, 10)
	addStroke(guestbookShortcut, Colors.PaperBorder, 1.5)
	guestbookShortcut.Activated:Connect(function()
		playClick()
		showView("guestbook")
		fetchLibraryStateAsync()
	end)
	shelfGuestbookButton = guestbookShortcut

	local countBar = makeLabel(
		shelf,
		"Memuat koleksi buku...",
		12,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	countBar.Name = "CountLabel"
	countBar.Position = UDim2.fromOffset(0, bannerOffset + MIN_TOUCH_SIZE + 4)
	countBar.Size = UDim2.new(1, 0, 0, 18)
	countBar.TextTruncate = Enum.TextTruncate.AtEnd
	shelfCountLabel = countBar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "BookGridScroll"
	scroll.Position = UDim2.fromOffset(0, bannerOffset + MIN_TOUCH_SIZE + 26)
	scroll.Size = UDim2.new(1, 0, 1, -(bannerOffset + MIN_TOUCH_SIZE + 26))
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.Primary
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.Parent = shelf
	addPadding(scroll, 6, 8, 16, 6)
	shelfScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(14, 18)
	grid.CellSize = UDim2.fromOffset(165, 250)
	grid.Parent = scroll
	shelfGridLayout = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateShelfGridCellSize)
	)

	-- =========================================================================
	-- VIEW 2: Real Physical Open Hardcover Book on a Warm Walnut Wooden Desk
	-- =========================================================================
	local reader = Instance.new("Frame")
	reader.Name = "ReaderView"
	reader.Size = UDim2.fromScale(1, 1)
	reader.BackgroundTransparency = 1
	reader.Visible = false
	reader.Parent = contentArea
	readerView = reader

	local topBar = Instance.new("Frame")
	topBar.Name = "ReaderTopBar"
	topBar.Size = UDim2.new(1, 0, 0, 50)
	topBar.BackgroundColor3 = Colors.FooterBg
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 16
	topBar.Parent = reader
	readerTopBar = topBar

	local actionScroll = Instance.new("ScrollingFrame")
	actionScroll.Name = "ReaderActionBar"
	actionScroll.Size = UDim2.fromScale(1, 1)
	actionScroll.BackgroundTransparency = 1
	actionScroll.BorderSizePixel = 0
	actionScroll.ScrollingDirection = Enum.ScrollingDirection.X
	actionScroll.ScrollBarThickness = 0
	actionScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	actionScroll.CanvasSize = UDim2.fromScale(0, 0)
	actionScroll.ZIndex = 17
	actionScroll.Parent = topBar
	readerActionBarPadding = addPadding(actionScroll, 3, 12, 3, 12)

	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.Padding = UDim.new(0, 8)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = actionScroll

	local backBtn = makeButton(actionScroll, "‹ Rak Buku", Colors.White, Colors.PrimaryText, 13)
	backBtn.Name = "BackToShelfButton"
	backBtn.LayoutOrder = 1
	backBtn.Size = UDim2.fromOffset(112, MIN_TOUCH_SIZE)
	backBtn.ZIndex = 17
	addCorner(backBtn, 10)
	addStroke(backBtn, Colors.Primary, 1.5)
	backBtn.Activated:Connect(function()
		playClick()
		showView("shelf")
	end)

	local pUpBtn =
		makeButton(actionScroll, "Ambil & Pegang Buku", Colors.GoldAction, Colors.White, 13)
	pUpBtn.Name = "PickupBookButton"
	pUpBtn.LayoutOrder = 2
	pUpBtn.AutomaticSize = Enum.AutomaticSize.X
	pUpBtn.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
	pUpBtn.ZIndex = 17
	addCorner(pUpBtn, 10)
	addStroke(pUpBtn, Colors.GoldAction, 1.5)
	addPadding(pUpBtn, 0, 14, 0, 14)
	pUpBtn.Activated:Connect(handlePickupBook)
	pickupButton = pUpBtn

	local bmBtn =
		makeButton(actionScroll, "Tandai Halaman", Colors.White, Colors.BookmarkSoftText, 13)
	bmBtn.Name = "BookmarkButton"
	bmBtn.LayoutOrder = 3
	bmBtn.AutomaticSize = Enum.AutomaticSize.X
	bmBtn.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
	bmBtn.ZIndex = 17
	addCorner(bmBtn, 10)
	addStroke(bmBtn, Colors.BookmarkRed, 1.5)
	addPadding(bmBtn, 0, 14, 0, 14)
	bmBtn.Activated:Connect(handleToggleBookmark)
	bookmarkButton = bmBtn

	-- Warm dark-walnut wooden library desk backdrop with subtle plank stripes
	local pageOuter = Instance.new("Frame")
	pageOuter.Name = "WoodenDeskStage"
	pageOuter.Position = UDim2.fromOffset(0, 50)
	pageOuter.Size = UDim2.new(1, 0, 1, -102)
	pageOuter.BackgroundColor3 = Colors.DeskWalnut
	pageOuter.BorderSizePixel = 0
	pageOuter.ClipsDescendants = true
	pageOuter.Parent = reader
	readerDeskStage = pageOuter
	readerDeskPadding = addPadding(pageOuter, 8, 14, 10, 14)

	local plankLayer = Instance.new("Frame")
	plankLayer.Name = "WoodPlankStripes"
	plankLayer.Position = UDim2.fromOffset(-14, -8)
	plankLayer.Size = UDim2.new(1, 28, 1, 18)
	plankLayer.BackgroundTransparency = 1
	plankLayer.ZIndex = 11
	plankLayer.Parent = pageOuter
	readerPlankLayer = plankLayer

	local plankCount = 7
	for i = 1, plankCount do
		local plank = Instance.new("Frame")
		plank.Name = "Plank_" .. tostring(i)
		plank.Position = UDim2.fromScale(0, (i - 1) / plankCount)
		plank.Size = UDim2.fromScale(1, 1 / plankCount)
		plank.BackgroundColor3 = if i % 2 == 0
			then Colors.DeskWalnutLight
			else Colors.DeskWalnutDark
		plank.BackgroundTransparency = 0.55
		plank.BorderSizePixel = 0
		plank.ZIndex = 11
		plank.Parent = plankLayer

		local seam = Instance.new("Frame")
		seam.AnchorPoint = Vector2.new(0, 1)
		seam.Position = UDim2.fromScale(0, 1)
		seam.Size = UDim2.new(1, 0, 0, 1)
		seam.BackgroundColor3 = Colors.DeskPlankSeam
		seam.BackgroundTransparency = 0.45
		seam.BorderSizePixel = 0
		seam.ZIndex = 11
		seam.Parent = plank
	end

	-- Outer colored hardcover binding board (dynamically tinted with book.coverColor!)
	local shell = Instance.new("Frame")
	shell.Name = "OpenBookShell"
	shell.AnchorPoint = Vector2.new(0.5, 0.5)
	shell.Position = UDim2.fromScale(0.5, 0.5)
	shell.Size = UDim2.fromScale(1, 1)
	shell.BackgroundColor3 = Colors.BookCoverBack
	shell.BorderSizePixel = 0
	shell.ZIndex = 12
	addCorner(shell, 12)
	local sStroke = addStroke(shell, Colors.BookCoverTrim, 2.5)
	bookShellPadding = addPadding(shell, 5, 10, 7, 10)
	shell.Parent = pageOuter
	bookShell = shell
	bookShellStroke = sStroke

	local shellMax = Instance.new("UISizeConstraint")
	shellMax.MaxSize = Vector2.new(980, 1000)
	shellMax.Parent = shell

	-- Desk drop shadow beneath the open hardcover book
	local bookShadow = Instance.new("Frame")
	bookShadow.Name = "BookDeskShadow"
	bookShadow.Position = UDim2.fromOffset(-10, 6)
	bookShadow.Size = UDim2.new(1, 20, 1, 12)
	bookShadow.BackgroundColor3 = Color3.new(0, 0, 0)
	bookShadow.BackgroundTransparency = 0.62
	bookShadow.BorderSizePixel = 0
	bookShadow.ZIndex = 11
	addCorner(bookShadow, 14)
	bookShadow.Parent = shell

	-- 3 stepped crisp ivory paper-edge layers peeking out on LEFT
	local lStack = Instance.new("Frame")
	lStack.Name = "LeftPageEdges"
	lStack.Position = UDim2.fromOffset(-9, 3)
	lStack.Size = UDim2.new(0, 10, 1, -4)
	lStack.BackgroundColor3 = Colors.PaperEdge3
	lStack.BorderSizePixel = 0
	lStack.ZIndex = 13
	addStroke(lStack, Colors.PaperEdgeLine, 1, 0.45)
	lStack.Parent = shell
	leftEdgeStack = lStack

	local lEdgeMid = Instance.new("Frame")
	lEdgeMid.Position = UDim2.fromOffset(3, -1.5)
	lEdgeMid.Size = UDim2.new(0, 7, 1, 3)
	lEdgeMid.BackgroundColor3 = Colors.PaperEdge2
	lEdgeMid.BorderSizePixel = 0
	lEdgeMid.ZIndex = 13
	addStroke(lEdgeMid, Colors.PaperEdgeLine, 1, 0.5)
	lEdgeMid.Parent = lStack

	local lEdgeInner = Instance.new("Frame")
	lEdgeInner.Position = UDim2.fromOffset(6, -3)
	lEdgeInner.Size = UDim2.new(0, 4, 1, 6)
	lEdgeInner.BackgroundColor3 = Colors.PaperEdge1
	lEdgeInner.BorderSizePixel = 0
	lEdgeInner.ZIndex = 13
	addStroke(lEdgeInner, Colors.PaperEdgeLine, 1, 0.55)
	lEdgeInner.Parent = lStack

	-- 3 stepped crisp ivory paper-edge layers peeking out on RIGHT
	local rStack = Instance.new("Frame")
	rStack.Name = "RightPageEdges"
	rStack.AnchorPoint = Vector2.new(1, 0)
	rStack.Position = UDim2.new(1, 9, 0, 3)
	rStack.Size = UDim2.new(0, 10, 1, -4)
	rStack.BackgroundColor3 = Colors.PaperEdge3
	rStack.BorderSizePixel = 0
	rStack.ZIndex = 13
	addStroke(rStack, Colors.PaperEdgeLine, 1, 0.45)
	rStack.Parent = shell
	rightEdgeStack = rStack

	local rEdgeMid = Instance.new("Frame")
	rEdgeMid.Position = UDim2.fromOffset(0, -1.5)
	rEdgeMid.Size = UDim2.new(0, 7, 1, 3)
	rEdgeMid.BackgroundColor3 = Colors.PaperEdge2
	rEdgeMid.BorderSizePixel = 0
	rEdgeMid.ZIndex = 13
	addStroke(rEdgeMid, Colors.PaperEdgeLine, 1, 0.5)
	rEdgeMid.Parent = rStack

	local rEdgeInner = Instance.new("Frame")
	rEdgeInner.Position = UDim2.fromOffset(0, -3)
	rEdgeInner.Size = UDim2.new(0, 4, 1, 6)
	rEdgeInner.BackgroundColor3 = Colors.PaperEdge1
	rEdgeInner.BorderSizePixel = 0
	rEdgeInner.ZIndex = 13
	addStroke(rEdgeInner, Colors.PaperEdgeLine, 1, 0.55)
	rEdgeInner.Parent = rStack

	-- Subtle satin red bookmark ribbon peeking out top and bottom of center spine gutter
	local ribbonTop = Instance.new("Frame")
	ribbonTop.Name = "SpineRibbonTop"
	ribbonTop.AnchorPoint = Vector2.new(0.5, 1)
	ribbonTop.Position = UDim2.new(0.5, 0, 0, 2)
	ribbonTop.Size = UDim2.fromOffset(14, 14)
	ribbonTop.BackgroundColor3 = Colors.BookmarkRed
	ribbonTop.BorderSizePixel = 0
	ribbonTop.ZIndex = 12
	addCorner(ribbonTop, 2)
	ribbonTop.Parent = shell
	centerRibbonTop = ribbonTop

	local ribbonBot = Instance.new("Frame")
	ribbonBot.Name = "SpineRibbonBottom"
	ribbonBot.AnchorPoint = Vector2.new(0.5, 0)
	ribbonBot.Position = UDim2.new(0.5, 0, 1, -2)
	ribbonBot.Size = UDim2.fromOffset(14, 24)
	ribbonBot.BackgroundColor3 = Colors.BookmarkRed
	ribbonBot.BorderSizePixel = 0
	ribbonBot.ClipsDescendants = true
	ribbonBot.ZIndex = 12
	ribbonBot.Parent = shell
	centerRibbonBottom = ribbonBot

	local ribbonBotNotch = Instance.new("Frame")
	ribbonBotNotch.AnchorPoint = Vector2.new(0.5, 0.5)
	ribbonBotNotch.Position = UDim2.new(0.5, 0, 1, 1)
	ribbonBotNotch.Size = UDim2.fromOffset(12, 12)
	ribbonBotNotch.Rotation = 45
	ribbonBotNotch.BackgroundColor3 = Colors.DeskWalnut
	ribbonBotNotch.BorderSizePixel = 0
	ribbonBotNotch.ZIndex = 13
	ribbonBotNotch.Parent = ribbonBot

	-- Inner open-page canvas
	local pagesHost = Instance.new("Frame")
	pagesHost.Name = "PagesHost"
	pagesHost.Size = UDim2.fromScale(1, 1)
	pagesHost.BackgroundColor3 = Colors.IvoryPaper
	pagesHost.BorderSizePixel = 0
	pagesHost.ClipsDescendants = true
	pagesHost.ZIndex = 13
	addCorner(pagesHost, 5)
	addStroke(pagesHost, Colors.PaperBorder, 1)
	pagesHost.Parent = shell

	leftScroll, leftRunningHeaderLabel, leftChapterLabel, leftBodyLabel, leftPageNumLabel, leftRibbon =
		buildSinglePageColumn(pagesHost, "LeftPage", false)
	rightScroll, rightRunningHeaderLabel, rightChapterLabel, rightBodyLabel, rightPageNumLabel, rightRibbon =
		buildSinglePageColumn(pagesHost, "RightPage", true)

	-- Decorative End-of-Book Leaf on final spread when total pages is odd
	if rightPageFrame then
		local endPlate = Instance.new("Frame")
		endPlate.Name = "EndOfBookPlate"
		endPlate.Position = UDim2.fromOffset(0, 22)
		endPlate.Size = UDim2.new(1, 0, 1, -50)
		endPlate.BackgroundColor3 = Colors.IvoryPaper
		endPlate.BorderSizePixel = 0
		endPlate.Visible = false
		endPlate.ZIndex = 15
		endPlate.Parent = rightPageFrame
		rightEndPlatePadding = addPadding(endPlate, 20, 24, 18, 24)
		rightEndPlate = endPlate

		local innerFrame = Instance.new("Frame")
		innerFrame.Size = UDim2.fromScale(1, 1)
		innerFrame.BackgroundTransparency = 1
		innerFrame.ZIndex = 15
		addCorner(innerFrame, 10)
		addStroke(innerFrame, Colors.PageRule, 1.5)
		innerFrame.Parent = endPlate

		local endLayout = Instance.new("UIListLayout")
		endLayout.FillDirection = Enum.FillDirection.Vertical
		endLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		endLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		endLayout.Padding = UDim.new(0, 10)
		endLayout.Parent = innerFrame

		local endBadge = makeLabel(
			innerFrame,
			"✦  AKHIR BUKU  ✦",
			11,
			Colors.PrimaryText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		endBadge.BackgroundTransparency = 0
		endBadge.BackgroundColor3 = Colors.CompleteBg
		endBadge.AutomaticSize = Enum.AutomaticSize.X
		endBadge.Size = UDim2.fromOffset(0, 26)
		endBadge.ZIndex = 16
		addCorner(endBadge, 8)
		addPadding(endBadge, 0, 14, 0, 14)

		local endTitle = makeLabel(
			innerFrame,
			"Tamat",
			20,
			Colors.SepiaTitle,
			Enum.Font.Merriweather,
			Enum.TextXAlignment.Center
		)
		endTitle.Size = UDim2.fromScale(0.86, 0)
		endTitle.AutomaticSize = Enum.AutomaticSize.Y
		endTitle.TextWrapped = true
		endTitle.ZIndex = 16
		rightEndTitleLabel = endTitle

		local endAuthor = makeLabel(
			innerFrame,
			"",
			13,
			Colors.SepiaMuted,
			Enum.Font.Merriweather,
			Enum.TextXAlignment.Center
		)
		endAuthor.Size = UDim2.new(0.86, 0, 0, 22)
		endAuthor.TextTruncate = Enum.TextTruncate.AtEnd
		endAuthor.ZIndex = 16
		rightEndAuthorLabel = endAuthor

		local endNote = makeLabel(
			innerFrame,
			"Hebat! Kamu telah membaca hingga halaman terakhir.\nKembali ke rak untuk memilih buku berikutnya.",
			13,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		endNote.Size = UDim2.fromScale(0.82, 0)
		endNote.AutomaticSize = Enum.AutomaticSize.Y
		endNote.TextWrapped = true
		endNote.ZIndex = 16
	end

	-- Deeper, softer vertical center spine gutter shadow (two-page spread only)
	local spineShadow = Instance.new("Frame")
	spineShadow.Name = "CenterSpineShadow"
	spineShadow.AnchorPoint = Vector2.new(0.5, 0)
	spineShadow.Position = UDim2.fromScale(0.5, 0)
	spineShadow.Size = UDim2.new(0, 58, 1, 0)
	spineShadow.BackgroundColor3 = Colors.SpineCreaseDark
	spineShadow.BackgroundTransparency = 0
	spineShadow.BorderSizePixel = 0
	spineShadow.ZIndex = 16
	spineShadow.Parent = pagesHost
	spineShadowFrame = spineShadow

	local spineGrad = Instance.new("UIGradient")
	spineGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.28, 0.86),
		NumberSequenceKeypoint.new(0.46, 0.56),
		NumberSequenceKeypoint.new(0.50, 0.42),
		NumberSequenceKeypoint.new(0.54, 0.56),
		NumberSequenceKeypoint.new(0.72, 0.86),
		NumberSequenceKeypoint.new(1, 1),
	})
	spineGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Colors.SpineCreaseSoft),
		ColorSequenceKeypoint.new(0.5, Colors.SpineCreaseDark),
		ColorSequenceKeypoint.new(1, Colors.SpineCreaseSoft),
	})
	spineGrad.Parent = spineShadow

	local centerLine = Instance.new("Frame")
	centerLine.Name = "CenterCreaseLine"
	centerLine.AnchorPoint = Vector2.new(0.5, 0)
	centerLine.Position = UDim2.fromScale(0.5, 0)
	centerLine.Size = UDim2.new(0, 1, 1, 0)
	centerLine.BackgroundColor3 = Colors.SpineCreaseDark
	centerLine.BackgroundTransparency = 0.4
	centerLine.BorderSizePixel = 0
	centerLine.ZIndex = 17
	centerLine.Parent = spineShadow

	-- Left spine shadow strip for single-page mobile mode
	local mobileSpine = Instance.new("Frame")
	mobileSpine.Name = "MobileLeftSpine"
	mobileSpine.Size = UDim2.new(0, 16, 1, 0)
	mobileSpine.BackgroundColor3 = Colors.SpineCreaseDark
	mobileSpine.BorderSizePixel = 0
	mobileSpine.Visible = false
	mobileSpine.ZIndex = 16
	mobileSpine.Parent = pagesHost
	singleSpineEdge = mobileSpine

	local mobileGrad = Instance.new("UIGradient")
	mobileGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	mobileGrad.Parent = mobileSpine

	-- Bottom navigation bar
	local footer = Instance.new("Frame")
	footer.Name = "ReaderFooter"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 52)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.ZIndex = 16
	footer.Parent = reader
	readerFooterFrame = footer

	local pBtn = makeButton(footer, "‹ Sebelumnya", Colors.Primary, Colors.White, 13)
	pBtn.Name = "PrevPageButton"
	pBtn.AnchorPoint = Vector2.new(0, 0.5)
	pBtn.Position = UDim2.new(0, 12, 0.5, 0)
	pBtn.Size = UDim2.fromOffset(124, MIN_TOUCH_SIZE)
	pBtn.ZIndex = 17
	addCorner(pBtn, 10)
	pBtn.Activated:Connect(function()
		stepPage(-1)
	end)
	prevButton = pBtn

	local centerStatus = Instance.new("Frame")
	centerStatus.Name = "CenterStatus"
	centerStatus.AnchorPoint = Vector2.new(0.5, 0.5)
	centerStatus.Position = UDim2.fromScale(0.5, 0.5)
	centerStatus.AutomaticSize = Enum.AutomaticSize.X
	centerStatus.Size = UDim2.fromOffset(0, 44)
	centerStatus.BackgroundTransparency = 1
	centerStatus.ZIndex = 17
	centerStatus.Parent = footer

	local centerLayout = Instance.new("UIListLayout")
	centerLayout.FillDirection = Enum.FillDirection.Vertical
	centerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	centerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	centerLayout.Padding = UDim.new(0, 2)
	centerLayout.Parent = centerStatus

	local pageCounter = makeLabel(
		centerStatus,
		"Hal. 1 / 1",
		14,
		Colors.SepiaTitle,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	pageCounter.Name = "PageCounter"
	pageCounter.AutomaticSize = Enum.AutomaticSize.X
	pageCounter.Size = UDim2.fromOffset(0, 20)
	pageCounter.ZIndex = 17
	readerFooterLabel = pageCounter

	local doneBadge = Instance.new("Frame")
	doneBadge.Name = "CompleteBadge"
	doneBadge.AutomaticSize = Enum.AutomaticSize.X
	doneBadge.Size = UDim2.fromOffset(0, 22)
	doneBadge.BackgroundColor3 = Colors.CompleteBg
	doneBadge.BorderSizePixel = 0
	doneBadge.Visible = false
	doneBadge.ZIndex = 17
	addCorner(doneBadge, 6)
	addStroke(doneBadge, Colors.CompleteBorder, 1)
	addPadding(doneBadge, 0, 10, 0, 10)
	doneBadge.Parent = centerStatus
	readerCompleteBadge = doneBadge

	local doneLbl = makeLabel(
		doneBadge,
		"Sudah Dibaca ✓",
		11,
		Colors.CompleteText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	doneLbl.AutomaticSize = Enum.AutomaticSize.X
	doneLbl.Size = UDim2.fromScale(0, 1)
	doneLbl.ZIndex = 18

	local nBtn = makeButton(footer, "Berikutnya ›", Colors.Primary, Colors.White, 13)
	nBtn.Name = "NextPageButton"
	nBtn.AnchorPoint = Vector2.new(1, 0.5)
	nBtn.Position = UDim2.new(1, -12, 0.5, 0)
	nBtn.Size = UDim2.fromOffset(124, MIN_TOUCH_SIZE)
	nBtn.ZIndex = 17
	addCorner(nBtn, 10)
	nBtn.Activated:Connect(function()
		stepPage(1)
	end)
	nextButton = nBtn

	-- =========================================================================
	-- VIEW 3: Guestbook / Circulation Ledger View
	-- =========================================================================
	local guestbook = Instance.new("Frame")
	guestbook.Name = "GuestbookView"
	guestbook.Size = UDim2.fromScale(1, 1)
	guestbook.BackgroundTransparency = 1
	guestbook.Visible = false
	guestbook.Parent = contentArea
	guestbookPaddingRef = addPadding(guestbook, 12, 16, 12, 16)
	guestbookView = guestbook

	local gbTop = Instance.new("Frame")
	gbTop.Name = "GuestbookTop"
	gbTop.Size = UDim2.new(1, 0, 0, 48)
	gbTop.BackgroundTransparency = 1
	gbTop.Parent = guestbook
	guestbookTopFrame = gbTop

	local gbBackBtn = makeButton(gbTop, "‹ Ke Rak Buku", Colors.White, Colors.PrimaryText, 13)
	gbBackBtn.Name = "BackFromGuestbookButton"
	gbBackBtn.Size = UDim2.fromOffset(132, MIN_TOUCH_SIZE)
	addCorner(gbBackBtn, 10)
	addStroke(gbBackBtn, Colors.Primary, 1.5)
	gbBackBtn.Activated:Connect(function()
		playClick()
		showView("shelf")
	end)

	local signBtn = makeButton(gbTop, "Catat Kunjungan Hari Ini", Colors.Primary, Colors.White, 13)
	signBtn.Name = "SignGuestbookButton"
	signBtn.AnchorPoint = Vector2.new(1, 0)
	signBtn.Position = UDim2.fromScale(1, 0)
	signBtn.AutomaticSize = Enum.AutomaticSize.X
	signBtn.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
	addCorner(signBtn, 10)
	addPadding(signBtn, 0, 16, 0, 16)
	signBtn.Activated:Connect(handleSignGuestbook)
	guestbookSignButton = signBtn

	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.Position = UDim2.fromOffset(0, 56)
	statsRow.Size = UDim2.new(1, 0, 0, 80)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = guestbook
	guestbookStatsRow = statsRow

	local readCard = Instance.new("Frame")
	readCard.Name = "ReadStatCard"
	readCard.Size = UDim2.new(0.5, -6, 1, 0)
	readCard.BackgroundColor3 = Colors.IvoryPaper
	readCard.BorderSizePixel = 0
	addCorner(readCard, 12)
	addStroke(readCard, Colors.PaperBorder, 1.5)
	guestbookReadCardPadding = addPadding(readCard, 10, 14, 10, 14)
	readCard.Parent = statsRow

	local rcTitle = makeLabel(readCard, "Buku Dibaca", 12, Colors.SepiaMuted, Enum.Font.GothamBold)
	rcTitle.Size = UDim2.new(1, 0, 0, 18)

	local rcNum = makeLabel(readCard, "0", 30, Colors.PrimaryText, Enum.Font.Merriweather)
	rcNum.Position = UDim2.fromOffset(0, 20)
	rcNum.Size = UDim2.new(1, 0, 0, 38)
	guestbookReadCountLabel = rcNum

	local borrowCard = Instance.new("Frame")
	borrowCard.Name = "BorrowedStatCard"
	borrowCard.Position = UDim2.new(0.5, 6, 0, 0)
	borrowCard.Size = UDim2.new(0.5, -6, 1, 0)
	borrowCard.BackgroundColor3 = Colors.IvoryPaper
	borrowCard.BorderSizePixel = 0
	addCorner(borrowCard, 12)
	addStroke(borrowCard, Colors.PaperBorder, 1.5)
	guestbookBorrowCardPadding = addPadding(borrowCard, 10, 14, 10, 14)
	borrowCard.Parent = statsRow

	local bcTitle =
		makeLabel(borrowCard, "Sedang Dipinjam", 12, Colors.SepiaMuted, Enum.Font.GothamBold)
	bcTitle.Size = UDim2.new(1, 0, 0, 18)

	local bcNum = makeLabel(borrowCard, "0", 26, Colors.GoldText, Enum.Font.Merriweather)
	bcNum.Position = UDim2.fromOffset(0, 18)
	bcNum.Size = UDim2.new(1, 0, 0, 30)
	guestbookBorrowedCountLabel = bcNum

	local bcSub = makeLabel(
		borrowCard,
		"Belum ada buku yang sedang dipegang",
		10,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium
	)
	bcSub.Position = UDim2.fromOffset(0, 48)
	bcSub.Size = UDim2.new(1, 0, 0, 16)
	bcSub.TextTruncate = Enum.TextTruncate.AtEnd
	guestbookHeldTitleLabel = bcSub

	local ledgerCard = Instance.new("Frame")
	ledgerCard.Name = "VisitorLedger"
	ledgerCard.Position = UDim2.fromOffset(0, 148)
	ledgerCard.Size = UDim2.new(1, 0, 1, -148)
	ledgerCard.BackgroundColor3 = Colors.White
	ledgerCard.BorderSizePixel = 0
	ledgerCard.ClipsDescendants = true
	addCorner(ledgerCard, 12)
	addStroke(ledgerCard, Colors.PaperBorder, 1.5)
	ledgerCard.Parent = guestbook
	guestbookLedgerCard = ledgerCard

	local ledgerHeader = Instance.new("Frame")
	ledgerHeader.Name = "LedgerHeader"
	ledgerHeader.Size = UDim2.new(1, 0, 0, 38)
	ledgerHeader.BackgroundColor3 = Colors.FooterBg
	ledgerHeader.BorderSizePixel = 0
	ledgerHeader.Parent = ledgerCard
	addPadding(ledgerHeader, 0, 14, 0, 14)

	local lhLabel = makeLabel(
		ledgerHeader,
		"Daftar Pengunjung Terbaru",
		13,
		Colors.SepiaTitle,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Left
	)
	lhLabel.Size = UDim2.fromScale(1, 1)

	local ledgerScroll = Instance.new("ScrollingFrame")
	ledgerScroll.Name = "VisitorLogScroll"
	ledgerScroll.Position = UDim2.fromOffset(0, 38)
	ledgerScroll.Size = UDim2.new(1, 0, 1, -38)
	ledgerScroll.BackgroundTransparency = 1
	ledgerScroll.BorderSizePixel = 0
	ledgerScroll.ScrollBarThickness = 6
	ledgerScroll.ScrollBarImageColor3 = Colors.Primary
	ledgerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	ledgerScroll.CanvasSize = UDim2.fromScale(0, 0)
	ledgerScroll.Parent = ledgerCard
	guestbookLogScroll = ledgerScroll

	local ledgerLayout = Instance.new("UIListLayout")
	ledgerLayout.FillDirection = Enum.FillDirection.Vertical
	ledgerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	ledgerLayout.Parent = ledgerScroll

	updateResponsiveChrome()
	table.insert(
		connections,
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			updateResponsiveChrome()
			if isOpenState and currentMode == "reader" then
				renderReaderPage()
			elseif isOpenState and currentMode == "shelf" then
				updateShelfGridCellSize()
			end
		end)
	)
end

local function cleanupConnections()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

function BookReaderUI.init(): ()
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	cleanupConnections()
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 40
	gui.Parent = playerGui
	rootGui = gui
	table.insert(connections, gui.Destroying:Connect(cleanupConnections))

	buildModal(gui)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpenState then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				playClick()
				BookReaderUI.close()
			elseif currentMode == "reader" then
				if input.KeyCode == Enum.KeyCode.Left then
					stepPage(-1)
				elseif input.KeyCode == Enum.KeyCode.Right then
					stepPage(1)
				elseif input.KeyCode == Enum.KeyCode.B then
					handleToggleBookmark()
				end
			end
		end)
	)

	initialized = true
	task.spawn(loadBooksFromStorage)
	fetchLibraryStateAsync()
end

function BookReaderUI.setTextScale(scale: number): ()
	if scale ~= scale then
		return
	end
	textScale = math.clamp(scale, 0.85, 1.4)
	applyTextScaleToReader()
	if isOpenState and currentMode == "shelf" then
		buildShelfCards()
	end
end

function BookReaderUI.open(shelfCategory: string?): ()
	if not initialized or not modalRoot then
		return
	end

	loadBooksFromStorage()
	if type(shelfCategory) == "string" and shelfCategory ~= "" then
		activeShelfCategory = normalizeShelfCategoryKey(shelfCategory, nil)
	else
		activeShelfCategory = "all"
	end

	updateResponsiveChrome()
	isOpenState = true
	modalRoot.Visible = true
	showView("shelf")
	fetchLibraryStateAsync()
end

function BookReaderUI.openGuestbook(): ()
	if not initialized or not modalRoot then
		return
	end

	loadBooksFromStorage()
	updateResponsiveChrome()
	isOpenState = true
	modalRoot.Visible = true
	showView("guestbook")
	fetchLibraryStateAsync()
end

function BookReaderUI.setOnClose(cb: (() -> ())?): ()
	onCloseCallback = cb
end

function BookReaderUI.close(): ()
	local wasOpen = isOpenState
	isOpenState = false
	if modalRoot then
		modalRoot.Visible = false
	end
	if wasOpen and onCloseCallback then
		onCloseCallback()
	end
end

function BookReaderUI.isOpen(): boolean
	return isOpenState
end

return BookReaderUI
