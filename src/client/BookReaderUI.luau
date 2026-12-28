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

type BookPage = {
	title: string,
	content: string,
}

type BookEntry = {
	id: string,
	title: string,
	author: string,
	gradeRange: string,
	category: string,
	shelfCategory: string,
	coverKey: string,
	coverColor: Color3,
	pages: { BookPage },
}

type GuestbookEntry = {
	name: string,
	timeLabel: string,
	note: string,
}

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
	{ key = "cerita_rakyat", label = "Cerita Rakyat" },
	{ key = "fiksi", label = "Fiksi" },
	{ key = "sains", label = "Sains" },
	{ key = "sejarah_budaya", label = "Sejarah" },
	{ key = "bahasa_jawa", label = "B. Jawa" },
}

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(16, 22, 18),
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSub = Color3.fromRGB(210, 236, 218),
	ShelfBg = Color3.fromRGB(245, 241, 231),
	ShelfBorder = Color3.fromRGB(204, 194, 174),
	CardBg = Color3.fromRGB(255, 253, 248),
	CardBorder = Color3.fromRGB(214, 206, 188),
	TabInactiveBg = Color3.fromRGB(236, 228, 212),
	TabInactiveText = Color3.fromRGB(84, 68, 52),
	TabInactiveBorder = Color3.fromRGB(208, 196, 174),
	IvoryPaper = Color3.fromRGB(250, 244, 230),
	PaperEdge1 = Color3.fromRGB(236, 226, 206),
	PaperEdge2 = Color3.fromRGB(222, 210, 188),
	PaperEdge3 = Color3.fromRGB(206, 192, 168),
	BookCoverBack = Color3.fromRGB(78, 52, 36),
	BookCoverTrim = Color3.fromRGB(112, 76, 52),
	PaperBorder = Color3.fromRGB(212, 198, 170),
	PageRule = Color3.fromRGB(212, 194, 164),
	SpineCreaseDark = Color3.fromRGB(132, 108, 82),
	SpineCreaseSoft = Color3.fromRGB(192, 172, 142),
	SepiaTitle = Color3.fromRGB(48, 36, 24),
	SepiaBody = Color3.fromRGB(58, 46, 34),
	SepiaMuted = Color3.fromRGB(116, 98, 78),
	Primary = Color3.fromRGB(38, 118, 72),
	PrimarySoft = Color3.fromRGB(220, 242, 226),
	PrimaryText = Color3.fromRGB(22, 101, 52),
	GoldBg = Color3.fromRGB(254, 243, 199),
	GoldText = Color3.fromRGB(146, 64, 14),
	GoldAction = Color3.fromRGB(180, 116, 24),
	BookmarkRed = Color3.fromRGB(185, 28, 28),
	BookmarkRedDark = Color3.fromRGB(136, 20, 20),
	BookmarkSoftBg = Color3.fromRGB(254, 226, 226),
	BookmarkSoftText = Color3.fromRGB(153, 27, 27),
	BookmarkGoldLine = Color3.fromRGB(246, 208, 128),
	ButtonMutedBg = Color3.fromRGB(222, 216, 204),
	ButtonMutedText = Color3.fromRGB(128, 118, 104),
	GradeBadgeBg = Color3.fromRGB(255, 244, 214),
	GradeBadgeText = Color3.fromRGB(132, 86, 18),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	White = Color3.fromRGB(255, 255, 255),
	FooterBg = Color3.fromRGB(240, 233, 218),
	LedgerRule = Color3.fromRGB(224, 214, 196),
	LedgerAlt = Color3.fromRGB(248, 243, 232),
	CompleteBg = Color3.fromRGB(220, 252, 231),
	CompleteText = Color3.fromRGB(22, 101, 52),
	CompleteBorder = Color3.fromRGB(134, 239, 172),
})

local FALLBACK_COVER_COLORS: { Color3 } = {
	Color3.fromRGB(46, 116, 82),
	Color3.fromRGB(168, 86, 56),
	Color3.fromRGB(52, 98, 146),
	Color3.fromRGB(142, 98, 48),
	Color3.fromRGB(102, 78, 134),
	Color3.fromRGB(44, 122, 126),
	Color3.fromRGB(162, 72, 82),
	Color3.fromRGB(88, 126, 62),
	Color3.fromRGB(64, 88, 128),
	Color3.fromRGB(174, 122, 42),
	Color3.fromRGB(116, 82, 64),
	Color3.fromRGB(58, 112, 98),
}

local BookReaderUI = {}

local initialized = false
local isOpenState = false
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
local headerTitleLabel: TextLabel? = nil
local headerSubtitleLabel: TextLabel? = nil

-- Shelf view refs
local shelfView: Frame? = nil
local shelfTabButtons: { [string]: TextButton } = {}
local shelfCountLabel: TextLabel? = nil
local shelfScroll: ScrollingFrame? = nil
local shelfGridLayout: UIGridLayout? = nil

-- Reader view refs
local readerView: Frame? = nil
local pickupButton: TextButton? = nil
local bookmarkButton: TextButton? = nil
local bookShell: Frame? = nil
local leftEdgeStack: Frame? = nil
local rightEdgeStack: Frame? = nil
local leftPageFrame: Frame? = nil
local rightPageFrame: Frame? = nil
local spineShadowFrame: Frame? = nil
local singleSpineEdge: Frame? = nil
local leftScroll: ScrollingFrame? = nil
local leftChapterLabel: TextLabel? = nil
local leftBodyLabel: TextLabel? = nil
local leftPageNumLabel: TextLabel? = nil
local leftRibbon: Frame? = nil
local rightScroll: ScrollingFrame? = nil
local rightChapterLabel: TextLabel? = nil
local rightBodyLabel: TextLabel? = nil
local rightPageNumLabel: TextLabel? = nil
local rightRibbon: Frame? = nil
local rightEndPlate: Frame? = nil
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
local guestbookReadCountLabel: TextLabel? = nil
local guestbookBorrowedCountLabel: TextLabel? = nil
local guestbookHeldTitleLabel: TextLabel? = nil
local guestbookSignButton: TextButton? = nil
local guestbookLogScroll: ScrollingFrame? = nil

local connections: { RBXScriptConnection } = {}
local markedReadSentForSession: { [string]: boolean } = {}

local function addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.Parent = parent
	return padding
end

local function makeLabel(
	parent: Instance,
	text: string,
	textSize: number,
	color: Color3,
	font: Enum.Font,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = font
	label.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

local function makeButton(
	parent: Instance,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	textSize: number,
	font: Enum.Font?
): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Text = text
	button.TextColor3 = textColor
	button.TextSize = textSize
	button.Font = font or Enum.Font.GothamBold
	button.Parent = parent
	return button
end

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

local function getViewportWidth(): number
	if rootGui and rootGui.AbsoluteSize.X > 0 then
		return rootGui.AbsoluteSize.X
	end
	local cam = Workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 0 then
		return cam.ViewportSize.X
	end
	return 1024
end

local function isSpreadMode(): boolean
	return getViewportWidth() >= SPREAD_BREAKPOINT_PX
end

local function normalizeShelfCategoryKey(raw: string?, fallbackCategory: string?): string
	local candidates: { string } = {}
	if type(raw) == "string" and raw ~= "" then
		table.insert(candidates, raw)
	end
	if type(fallbackCategory) == "string" and fallbackCategory ~= "" then
		table.insert(candidates, fallbackCategory)
	end

	for _, candidate in ipairs(candidates) do
		local key = string.lower(string.gsub(candidate, "^%s*(.-)%s*$", "%1"))
		if key == "all" or key == "semua" then
			return "all"
		end
		if
			key == "cerita_rakyat"
			or string.find(key, "cerita rakyat")
			or string.find(key, "fabel")
			or string.find(key, "dongeng")
			or string.find(key, "legenda")
		then
			return "cerita_rakyat"
		end
		if
			key == "fiksi"
			or string.find(key, "petualangan")
			or string.find(key, "kehidupan sekolah")
			or string.find(key, "cerpen")
			or string.find(key, "fiksi")
		then
			return "fiksi"
		end
		if
			key == "sains"
			or string.find(key, "sains")
			or string.find(key, "kesehatan")
			or string.find(key, "ipa")
		then
			return "sains"
		end
		if key == "sejarah_budaya" or string.find(key, "sejarah") or string.find(key, "budaya") then
			return "sejarah_budaya"
		end
		if key == "bahasa_jawa" or string.find(key, "jawa") or string.find(key, "b. jawa") then
			return "bahasa_jawa"
		end
	end

	return "fiksi"
end

local function normalizeAssetId(raw: any): string
	if type(raw) == "number" and raw > 0 then
		return "rbxassetid://" .. tostring(math.floor(raw))
	end
	if type(raw) == "string" then
		local trimmed = string.gsub(raw, "^%s*(.-)%s*$", "%1")
		if trimmed == "" then
			return ""
		end
		if string.match(trimmed, "^%d+$") then
			return "rbxassetid://" .. trimmed
		end
		return trimmed
	end
	return ""
end

local function getBookCoverAssetId(coverKey: string): string
	local coverTable = (AssetIds :: any).BookCovers
	if type(coverTable) == "table" and coverKey ~= "" then
		return normalizeAssetId(coverTable[coverKey])
	end
	return ""
end

local function parseColor(raw: any, fallbackIndex: number): Color3
	if typeof(raw) == "Color3" then
		return raw
	end
	if type(raw) == "string" then
		local hex = string.gsub(raw, "^#", "")
		if #hex == 6 then
			local r = tonumber(string.sub(hex, 1, 2), 16)
			local g = tonumber(string.sub(hex, 3, 4), 16)
			local b = tonumber(string.sub(hex, 5, 6), 16)
			if r and g and b then
				return Color3.fromRGB(r, g, b)
			end
		end
	elseif type(raw) == "table" then
		local r = tonumber(raw[1] or raw.r)
		local g = tonumber(raw[2] or raw.g)
		local b = tonumber(raw[3] or raw.b)
		if r and g and b then
			return Color3.fromRGB(
				math.clamp(r, 0, 255),
				math.clamp(g, 0, 255),
				math.clamp(b, 0, 255)
			)
		end
	end
	local idx = ((fallbackIndex - 1) % #FALLBACK_COVER_COLORS) + 1
	return FALLBACK_COVER_COLORS[idx]
end

local function formatGradeRange(raw: any): string
	if type(raw) == "string" and raw ~= "" then
		if string.find(string.lower(raw), "kelas") then
			return raw
		end
		return "Kelas " .. raw
	end
	if type(raw) == "number" then
		return "Kelas " .. tostring(math.floor(raw))
	end
	return "Semua Kelas"
end

local function normalizePages(rawPages: any): { BookPage }
	local result: { BookPage } = {}
	if type(rawPages) == "string" and rawPages ~= "" then
		table.insert(result, {
			title = "Halaman 1",
			content = rawPages,
		})
		return result
	end
	if type(rawPages) ~= "table" then
		return result
	end

	for i, pageItem in ipairs(rawPages) do
		if type(pageItem) == "string" then
			table.insert(result, {
				title = string.format("Halaman %d", i),
				content = pageItem,
			})
		elseif type(pageItem) == "table" then
			local rawTitle = pageItem.title
				or pageItem.chapter
				or pageItem.heading
				or pageItem.judul
			local pageTitle = if type(rawTitle) == "string" and rawTitle ~= ""
				then rawTitle
				else string.format("Halaman %d", i)

			local content = ""
			local rawContent = pageItem.content or pageItem.text or pageItem.body or pageItem.isi
			if type(rawContent) == "string" then
				content = rawContent
			elseif type(pageItem.paragraphs) == "table" then
				local parts: { string } = {}
				for _, p in ipairs(pageItem.paragraphs) do
					if type(p) == "string" and p ~= "" then
						table.insert(parts, p)
					end
				end
				content = table.concat(parts, "\n\n")
			elseif type(rawContent) == "table" then
				local parts: { string } = {}
				for _, p in ipairs(rawContent) do
					if type(p) == "string" and p ~= "" then
						table.insert(parts, p)
					end
				end
				content = table.concat(parts, "\n\n")
			end

			table.insert(result, {
				title = pageTitle,
				content = content,
			})
		end
	end

	return result
end

local function normalizeBookList(decoded: any): { BookEntry }
	local listSource: any = decoded
	if type(decoded) == "table" and type(decoded.books) == "table" then
		listSource = decoded.books
	end
	if type(listSource) ~= "table" then
		return {}
	end

	local entries: { BookEntry } = {}
	for index, item in ipairs(listSource) do
		if type(item) == "table" then
			local rawId = item.id
			local id = if type(rawId) == "string" and rawId ~= ""
				then rawId
				else string.format("book_%02d", index)
			local rawTitle = item.title or item.judul
			local title = if type(rawTitle) == "string" and rawTitle ~= ""
				then rawTitle
				else "Buku " .. tostring(index)
			local rawAuthor = item.author or item.penulis
			local author = if type(rawAuthor) == "string" and rawAuthor ~= ""
				then rawAuthor
				else "Tim Perpustakaan"
			local rawCategory = item.category or item.kategori
			local category = if type(rawCategory) == "string" and rawCategory ~= ""
				then rawCategory
				else "Bacaan"
			local rawShelfCat = item.shelf_category or item.shelfCategory
			local shelfCategory = normalizeShelfCategoryKey(
				if type(rawShelfCat) == "string" then rawShelfCat else nil,
				category
			)
			local rawCoverKey = item.cover_key or item.coverKey or id
			local coverKey = if type(rawCoverKey) == "string" then rawCoverKey else id
			local pages = normalizePages(item.pages or item.halaman or item.chapters)
			if #pages == 0 then
				local summary = item.summary or item.ringkasan or ""
				table.insert(pages, {
					title = title,
					content = if type(summary) == "string" and summary ~= ""
						then summary
						else "Isi buku sedang disiapkan oleh petugas perpustakaan.",
				})
			end

			table.insert(entries, {
				id = id,
				title = title,
				author = author,
				gradeRange = formatGradeRange(item.grade_range or item.gradeRange or item.kelas),
				category = category,
				shelfCategory = shelfCategory,
				coverKey = coverKey,
				coverColor = parseColor(
					item.accent_color
						or item.cover_color
						or item.coverColor
						or item.color
						or item.warna_sampul,
					index
				),
				pages = pages,
			})
		end
	end

	return entries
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

	local dataNode = booksFolder:FindFirstChild("library_books")
		or booksFolder:WaitForChild("library_books", 5)
	if not dataNode then
		return
	end

	local rawData: any = nil
	if dataNode:IsA("ModuleScript") then
		local ok, result = pcall(require, dataNode)
		if ok then
			rawData = result
		else
			warn("[BookReaderUI] Gagal memuat ModuleScript library_books: " .. tostring(result))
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
			warn("[BookReaderUI] Gagal decode JSON library_books: " .. tostring(decoded))
			rawData = nil
		end
	end

	if rawData ~= nil then
		books = normalizeBookList(rawData)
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

local function formatTimestamp(rawTime: any): string
	if type(rawTime) == "string" and rawTime ~= "" then
		return rawTime
	end
	if type(rawTime) == "number" and rawTime > 0 then
		local ok, formatted = pcall(function()
			return os.date("%d/%m %H:%M", math.floor(rawTime))
		end)
		if ok and type(formatted) == "string" then
			return formatted
		end
	end
	return "Hari ini"
end

local function applyServerGuestbook(rawList: any): { GuestbookEntry }
	local entries: { GuestbookEntry } = {}
	if type(rawList) ~= "table" then
		return entries
	end
	for _, item in ipairs(rawList) do
		if type(item) == "table" then
			local rawName = item.name or item.displayName or item.playerName or item.nama or "Siswa"
			local name = if type(rawName) == "string" and rawName ~= "" then rawName else "Siswa"
			local rawNote = item.note
				or item.message
				or item.action
				or item.catatan
				or "Berkunjung ke perpustakaan"
			local note = if type(rawNote) == "string" and rawNote ~= ""
				then rawNote
				else "Berkunjung ke perpustakaan"
			local timeLabel =
				formatTimestamp(item.timeLabel or item.time or item.timestamp or item.date)
			table.insert(entries, {
				name = name,
				timeLabel = timeLabel,
				note = note,
			})
		elseif type(item) == "string" and item ~= "" then
			table.insert(entries, {
				name = item,
				timeLabel = "Hari ini",
				note = "Berkunjung ke perpustakaan",
			})
		end
	end
	return entries
end

local function mergeLibraryStatePayload(payload: any): ()
	if type(payload) ~= "table" then
		return
	end

	local rawRead = payload.readBooks or payload.read_books or payload.completedBooks
	if type(rawRead) == "table" then
		local mergedRead: { [string]: boolean } = {}
		for k, v in pairs(rawRead) do
			if type(k) == "number" and type(v) == "string" then
				mergedRead[v] = true
			elseif type(k) == "string" and v then
				mergedRead[k] = true
			end
		end
		-- Keep optimistic reads if server hasn't flushed yet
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

	local rawTotalRead = payload.totalRead or payload.total_read or payload.booksRead
	if type(rawTotalRead) == "number" then
		libraryState.totalReadOverride = math.max(0, math.floor(rawTotalRead))
	end

	local rawGuestbook = payload.guestbook
		or payload.guestbookEntries
		or payload.recentVisitors
		or payload.visitors
	if type(rawGuestbook) == "table" then
		libraryState.guestbook = applyServerGuestbook(rawGuestbook)
	end

	if type(payload.signedToday) == "boolean" then
		libraryState.signedToday = payload.signedToday
	end
end

local function clearChildren(container: GuiObject)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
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

	local availableWidth = scroll.AbsoluteSize.X - 12
	if availableWidth <= 0 then
		return
	end

	local gap = 12
	local cols = 1
	if availableWidth >= 820 then
		cols = 4
	elseif availableWidth >= 560 then
		cols = 3
	elseif availableWidth >= 340 then
		cols = 2
	end

	local cellWidth = math.floor((availableWidth - gap * (cols - 1)) / cols)
	local cellHeight = math.clamp(math.floor(228 * math.max(textScale, 0.95)), 222, 258)
	grid.CellSize = UDim2.fromOffset(math.max(cellWidth, 150), cellHeight)
	grid.CellPadding = UDim2.fromOffset(gap, gap)
end

local function createBookmarkRibbon(parent: GuiObject, zIndex: number): Frame
	local ribbon = Instance.new("Frame")
	ribbon.Name = "BookmarkRibbon"
	ribbon.AnchorPoint = Vector2.new(1, 0)
	ribbon.Position = UDim2.new(1, -22, 0, -2)
	ribbon.Size = UDim2.fromOffset(24, 52)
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
	goldThread.BackgroundTransparency = 0.55
	goldThread.BorderSizePixel = 0
	goldThread.ZIndex = zIndex + 1
	goldThread.Parent = ribbon

	-- V-notch cutout matching the ivory paper behind the ribbon tail
	local notch = Instance.new("Frame")
	notch.Name = "SwallowtailNotch"
	notch.AnchorPoint = Vector2.new(0.5, 0.5)
	notch.Position = UDim2.new(0.5, 0, 1, 1)
	notch.Size = UDim2.fromOffset(18, 18)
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
		-- Keep spread aligned on odd left-page indices (1-2, 3-4, 5-end)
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

	-- Responsive two-page spread vs single page phone layout
	if bookShell then
		local maxConstraint = bookShell:FindFirstChildOfClass("UISizeConstraint")
		if maxConstraint then
			maxConstraint.MaxSize = if spread
				then Vector2.new(920, 1000)
				else Vector2.new(640, 1000)
		end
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

	-- Populate left page
	if leftChapterLabel then
		leftChapterLabel.Text = leftPage.title
	end
	if leftBodyLabel then
		leftBodyLabel.Text = leftPage.content
	end
	if leftPageNumLabel then
		leftPageNumLabel.Text = string.format("Hal. %d", currentPageIndex)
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
				rightPageNumLabel.Text = string.format("Hal. %d", rightPageIdx)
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
				rightPageNumLabel.Text = "Selesai"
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

	-- Mark book read when player reaches the final page
	maybeMarkBookRead(book, highestVisible)

	-- Footer status & page range indicator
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

	-- Page turn buttons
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
		row.BackgroundColor3 = if i % 2 == 0 then Colors.LedgerAlt else Colors.CardBg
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

		local card = Instance.new("TextButton")
		card.Name = "BookCard_" .. book.id
		card.LayoutOrder = index
		card.AutoButtonColor = true
		card.BackgroundColor3 = Colors.CardBg
		card.BorderSizePixel = 0
		card.Text = ""
		card.ClipsDescendants = true
		addCorner(card, 12)
		addStroke(
			card,
			if isHeld then Colors.GoldAction else Colors.CardBorder,
			if isHeld then 2 else 1.5
		)
		card.Parent = scroll

		-- Top colored cover area
		local cover = Instance.new("Frame")
		cover.Name = "Cover"
		cover.Size = UDim2.new(1, 0, 0, 86)
		cover.BackgroundColor3 = book.coverColor
		cover.BorderSizePixel = 0
		cover.ClipsDescendants = true
		cover.Parent = card

		local spine = Instance.new("Frame")
		spine.Name = "Spine"
		spine.Size = UDim2.new(0, 10, 1, 0)
		spine.BackgroundColor3 = Color3.new(0, 0, 0)
		spine.BackgroundTransparency = 0.78
		spine.BorderSizePixel = 0
		spine.ZIndex = 2
		spine.Parent = cover

		local coverAssetId = getBookCoverAssetId(book.coverKey)
		if coverAssetId ~= "" then
			local coverImg = Instance.new("ImageLabel")
			coverImg.Name = "CoverImage"
			coverImg.Size = UDim2.fromScale(1, 1)
			coverImg.BackgroundTransparency = 1
			coverImg.Image = coverAssetId
			coverImg.ScaleType = Enum.ScaleType.Crop
			coverImg.ZIndex = 1
			coverImg.Parent = cover
		else
			local monogramBox = Instance.new("Frame")
			monogramBox.Name = "MonogramBadge"
			monogramBox.AnchorPoint = Vector2.new(0.5, 0.5)
			monogramBox.Position = UDim2.new(0.5, 4, 0.5, 0)
			monogramBox.Size = UDim2.fromOffset(46, 46)
			monogramBox.BackgroundColor3 = Colors.White
			monogramBox.BackgroundTransparency = 0.82
			monogramBox.BorderSizePixel = 0
			addCorner(monogramBox, 12)
			addStroke(monogramBox, Colors.White, 1)
			monogramBox.Parent = cover

			local initials = string.upper(string.sub(book.title, 1, 2))
			local monogramText = makeLabel(
				monogramBox,
				initials,
				17,
				Colors.White,
				Enum.Font.Merriweather,
				Enum.TextXAlignment.Center
			)
			monogramText.Size = UDim2.fromScale(1, 1)
		end

		local pagesChip = Instance.new("Frame")
		pagesChip.Name = "PageCountChip"
		pagesChip.AnchorPoint = Vector2.new(1, 1)
		pagesChip.Position = UDim2.new(1, -8, 1, -8)
		pagesChip.AutomaticSize = Enum.AutomaticSize.X
		pagesChip.Size = UDim2.fromOffset(0, 20)
		pagesChip.BackgroundColor3 = Color3.new(0, 0, 0)
		pagesChip.BackgroundTransparency = 0.52
		pagesChip.BorderSizePixel = 0
		pagesChip.ZIndex = 3
		addCorner(pagesChip, 6)
		addPadding(pagesChip, 0, 7, 0, 7)
		pagesChip.Parent = cover

		local pagesLbl = makeLabel(
			pagesChip,
			string.format("%d hal.", #book.pages),
			10,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		pagesLbl.AutomaticSize = Enum.AutomaticSize.X
		pagesLbl.Size = UDim2.fromScale(0, 1)

		-- Miniature crimson bookmark notch on cover if bookmarked
		if bmPage ~= nil then
			local miniRibbon = Instance.new("Frame")
			miniRibbon.Name = "CoverBookmark"
			miniRibbon.AnchorPoint = Vector2.new(1, 0)
			miniRibbon.Position = UDim2.new(1, -12, 0, 0)
			miniRibbon.Size = UDim2.fromOffset(12, 24)
			miniRibbon.BackgroundColor3 = Colors.BookmarkRed
			miniRibbon.BorderSizePixel = 0
			miniRibbon.ZIndex = 4
			miniRibbon.Parent = cover

			local miniNotch = Instance.new("Frame")
			miniNotch.AnchorPoint = Vector2.new(0.5, 0.5)
			miniNotch.Position = UDim2.new(0.5, 0, 1, 1)
			miniNotch.Size = UDim2.fromOffset(9, 9)
			miniNotch.Rotation = 45
			miniNotch.BackgroundColor3 = book.coverColor
			miniNotch.BorderSizePixel = 0
			miniNotch.ZIndex = 5
			miniNotch.Parent = miniRibbon
		end

		-- Bottom metadata body
		local body = Instance.new("Frame")
		body.Name = "Info"
		body.Position = UDim2.fromOffset(0, 86)
		body.Size = UDim2.new(1, 0, 1, -86)
		body.BackgroundTransparency = 1
		body.Parent = card
		addPadding(body, 8, 10, 8, 10)

		local bodyLayout = Instance.new("UIListLayout")
		bodyLayout.FillDirection = Enum.FillDirection.Vertical
		bodyLayout.Padding = UDim.new(0, 4)
		bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
		bodyLayout.Parent = body

		-- Grade & category row
		local badgeRow = Instance.new("Frame")
		badgeRow.Name = "Badges"
		badgeRow.LayoutOrder = 1
		badgeRow.Size = UDim2.new(1, 0, 0, 18)
		badgeRow.BackgroundTransparency = 1
		badgeRow.Parent = body

		local badgeLayout = Instance.new("UIListLayout")
		badgeLayout.FillDirection = Enum.FillDirection.Horizontal
		badgeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		badgeLayout.Padding = UDim.new(0, 5)
		badgeLayout.Parent = badgeRow

		local gradeTag = Instance.new("Frame")
		gradeTag.Name = "GradeTag"
		gradeTag.AutomaticSize = Enum.AutomaticSize.X
		gradeTag.Size = UDim2.fromOffset(0, 18)
		gradeTag.BackgroundColor3 = Colors.GradeBadgeBg
		gradeTag.BorderSizePixel = 0
		addCorner(gradeTag, 5)
		addPadding(gradeTag, 0, 6, 0, 6)
		gradeTag.Parent = badgeRow

		local gradeLbl = makeLabel(
			gradeTag,
			book.gradeRange,
			10,
			Colors.GradeBadgeText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		gradeLbl.AutomaticSize = Enum.AutomaticSize.X
		gradeLbl.Size = UDim2.fromScale(0, 1)

		local catTag = Instance.new("Frame")
		catTag.Name = "CategoryTag"
		catTag.AutomaticSize = Enum.AutomaticSize.X
		catTag.Size = UDim2.fromOffset(0, 18)
		catTag.BackgroundColor3 = Colors.PrimarySoft
		catTag.BorderSizePixel = 0
		addCorner(catTag, 5)
		addPadding(catTag, 0, 6, 0, 6)
		catTag.Parent = badgeRow

		local catLbl = makeLabel(
			catTag,
			book.category,
			10,
			Colors.PrimaryText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		catLbl.AutomaticSize = Enum.AutomaticSize.X
		catLbl.Size = UDim2.fromScale(0, 1)

		-- Title
		local titleLbl = makeLabel(
			body,
			book.title,
			math.floor(13 * math.clamp(textScale, 0.9, 1.15) + 0.5),
			Colors.SepiaTitle,
			Enum.Font.Merriweather,
			Enum.TextXAlignment.Left
		)
		titleLbl.LayoutOrder = 2
		titleLbl.Size = UDim2.new(1, 0, 0, 38)
		titleLbl.TextWrapped = true
		titleLbl.TextYAlignment = Enum.TextYAlignment.Top
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

		-- Author
		local authorLbl = makeLabel(
			body,
			book.author,
			11,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		authorLbl.LayoutOrder = 3
		authorLbl.Size = UDim2.new(1, 0, 0, 16)
		authorLbl.TextTruncate = Enum.TextTruncate.AtEnd

		-- Reading Status Badges row (Sudah Dibaca / Bookmark Hal. X / Sedang Dipegang)
		local statusRow = Instance.new("Frame")
		statusRow.Name = "StatusBadges"
		statusRow.LayoutOrder = 4
		statusRow.Size = UDim2.new(1, 0, 0, 36)
		statusRow.BackgroundTransparency = 1
		statusRow.Parent = body

		local statusLayout = Instance.new("UIListLayout")
		statusLayout.FillDirection = Enum.FillDirection.Horizontal
		statusLayout.Wraps = true
		statusLayout.VerticalAlignment = Enum.VerticalAlignment.Top
		statusLayout.Padding = UDim.new(0, 4)
		statusLayout.Parent = statusRow

		if isRead then
			local readPill = Instance.new("Frame")
			readPill.Name = "ReadBadge"
			readPill.AutomaticSize = Enum.AutomaticSize.X
			readPill.Size = UDim2.fromOffset(0, 17)
			readPill.BackgroundColor3 = Colors.CompleteBg
			readPill.BorderSizePixel = 0
			addCorner(readPill, 5)
			addPadding(readPill, 0, 6, 0, 6)
			readPill.Parent = statusRow

			local rLbl = makeLabel(
				readPill,
				"Sudah Dibaca ✓",
				9,
				Colors.CompleteText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			rLbl.AutomaticSize = Enum.AutomaticSize.X
			rLbl.Size = UDim2.fromScale(0, 1)
		end

		if bmPage ~= nil then
			local bmPill = Instance.new("Frame")
			bmPill.Name = "BookmarkBadge"
			bmPill.AutomaticSize = Enum.AutomaticSize.X
			bmPill.Size = UDim2.fromOffset(0, 17)
			bmPill.BackgroundColor3 = Colors.BookmarkSoftBg
			bmPill.BorderSizePixel = 0
			addCorner(bmPill, 5)
			addPadding(bmPill, 0, 6, 0, 5)
			bmPill.Parent = statusRow

			local bmLayout = Instance.new("UIListLayout")
			bmLayout.FillDirection = Enum.FillDirection.Horizontal
			bmLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			bmLayout.Padding = UDim.new(0, 4)
			bmLayout.Parent = bmPill

			local dot = Instance.new("Frame")
			dot.Size = UDim2.fromOffset(6, 6)
			dot.BackgroundColor3 = Colors.BookmarkRed
			dot.BorderSizePixel = 0
			addCorner(dot, 3)
			dot.Parent = bmPill

			local bLbl = makeLabel(
				bmPill,
				string.format("Bookmark Hal. %d", bmPage),
				9,
				Colors.BookmarkSoftText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Left
			)
			bLbl.AutomaticSize = Enum.AutomaticSize.X
			bLbl.Size = UDim2.fromScale(0, 1)
		end

		if isHeld then
			local heldPill = Instance.new("Frame")
			heldPill.Name = "HeldBadge"
			heldPill.AutomaticSize = Enum.AutomaticSize.X
			heldPill.Size = UDim2.fromOffset(0, 17)
			heldPill.BackgroundColor3 = Colors.GoldBg
			heldPill.BorderSizePixel = 0
			addCorner(heldPill, 5)
			addPadding(heldPill, 0, 6, 0, 6)
			heldPill.Parent = statusRow

			local hLbl = makeLabel(
				heldPill,
				"Sedang Dipegang",
				9,
				Colors.GoldText,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			hLbl.AutomaticSize = Enum.AutomaticSize.X
			hLbl.Size = UDim2.fromScale(0, 1)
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
): (ScrollingFrame, TextLabel, TextLabel, TextLabel, Frame)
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

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name .. "Scroll"
	scroll.Position = UDim2.fromOffset(0, 0)
	scroll.Size = UDim2.new(1, 0, 1, -34)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.PaperBorder
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.ZIndex = 15
	scroll.Parent = page
	addPadding(scroll, 24, 24, 16, 26)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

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
	rule.Size = UDim2.new(1, 0, 0, 1)
	rule.BackgroundColor3 = Colors.PageRule
	rule.BorderSizePixel = 0
	rule.ZIndex = 15
	rule.Parent = scroll

	local bodyLbl = makeLabel(
		scroll,
		"",
		15,
		Colors.SepiaBody,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Left
	)
	bodyLbl.Name = "BodyText"
	bodyLbl.LayoutOrder = 3
	bodyLbl.Size = UDim2.fromScale(1, 0)
	bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
	bodyLbl.TextWrapped = true
	bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
	bodyLbl.LineHeight = 1.48
	bodyLbl.ZIndex = 15

	-- Bottom page number strip
	local numRule = Instance.new("Frame")
	numRule.Name = "FooterHairline"
	numRule.AnchorPoint = Vector2.new(0.5, 1)
	numRule.Position = UDim2.new(0.5, 0, 1, -30)
	numRule.Size = UDim2.new(1, -52, 0, 1)
	numRule.BackgroundColor3 = Colors.LedgerRule
	numRule.BorderSizePixel = 0
	numRule.ZIndex = 15
	numRule.Parent = page

	local pageNum = makeLabel(
		page,
		"Hal. 1",
		11,
		Colors.SepiaMuted,
		Enum.Font.Merriweather,
		Enum.TextXAlignment.Center
	)
	pageNum.Name = "PageNumber"
	pageNum.AnchorPoint = Vector2.new(0.5, 1)
	pageNum.Position = UDim2.new(0.5, 0, 1, -8)
	pageNum.Size = UDim2.new(1, -32, 0, 18)
	pageNum.ZIndex = 15

	local ribbon = createBookmarkRibbon(page, 18)

	if isRight then
		rightPageFrame = page
	end

	return scroll, chapterLbl, bodyLbl, pageNum, ribbon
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
	backdrop.BackgroundTransparency = 0.45
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 10
	backdrop.Parent = root

	backdrop.Activated:Connect(function()
		playClick()
		BookReaderUI.close()
	end)

	-- Centered responsive window
	local card = Instance.new("Frame")
	card.Name = "ReaderWindow"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.95, 0.91)
	card.BackgroundColor3 = Colors.ShelfBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 11
	addCorner(card, 16)
	addStroke(card, Colors.ShelfBorder, 1.5)
	card.Parent = root

	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(1020, 700)
	maxSize.MinSize = Vector2.new(300, 340)
	maxSize.Parent = card

	-- Dark-green school header matching ReportUI
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 66)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.ZIndex = 20
	header.Parent = card

	local headerTitleGroup = Instance.new("Frame")
	headerTitleGroup.Name = "TitleGroup"
	headerTitleGroup.BackgroundTransparency = 1
	headerTitleGroup.Position = UDim2.fromOffset(16, 10)
	headerTitleGroup.Size = UDim2.new(1, -124, 1, -20)
	headerTitleGroup.ZIndex = 21
	headerTitleGroup.Parent = header

	local titleLbl = makeLabel(
		headerTitleGroup,
		"Perpustakaan Tunas Ilmu",
		19,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLbl.Size = UDim2.new(1, 0, 0, 26)
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.ZIndex = 21
	headerTitleLabel = titleLbl

	local subLbl = makeLabel(
		headerTitleGroup,
		"Rak Buku & Cerpen Pilihan Siswa • " .. Config.SCHOOL_NAME,
		12,
		Colors.HeaderSub,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	subLbl.Position = UDim2.fromOffset(0, 25)
	subLbl.Size = UDim2.new(1, 0, 0, 18)
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	subLbl.ZIndex = 21
	headerSubtitleLabel = subLbl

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

	-- Inline status toast pill (inside modal, no blur)
	local inlineToast =
		makeLabel(card, "", 13, Colors.White, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
	inlineToast.Name = "InlineNotice"
	inlineToast.AnchorPoint = Vector2.new(0.5, 0)
	inlineToast.Position = UDim2.new(0.5, 0, 0, 74)
	inlineToast.AutomaticSize = Enum.AutomaticSize.X
	inlineToast.Size = UDim2.fromOffset(0, 34)
	inlineToast.BackgroundTransparency = 0.08
	inlineToast.BackgroundColor3 = Colors.HeaderBg
	inlineToast.Visible = false
	inlineToast.ZIndex = 40
	addCorner(inlineToast, 10)
	addPadding(inlineToast, 0, 16, 0, 16)
	toastBanner = inlineToast

	-- Body container below header
	local contentArea = Instance.new("Frame")
	contentArea.Name = "ContentArea"
	contentArea.Position = UDim2.fromOffset(0, 66)
	contentArea.Size = UDim2.new(1, 0, 1, -66)
	contentArea.BackgroundTransparency = 1
	contentArea.ZIndex = 12
	contentArea.Parent = card

	-- =========================================================================
	-- VIEW 1: Shelf / Library Catalog with Category Tabs & Reading Badges
	-- =========================================================================
	local shelf = Instance.new("Frame")
	shelf.Name = "ShelfView"
	shelf.Size = UDim2.fromScale(1, 1)
	shelf.BackgroundTransparency = 1
	shelf.Parent = contentArea
	addPadding(shelf, 10, 14, 12, 14)
	shelfView = shelf

	-- Horizontal category tab strip (>= 44px touch targets)
	local tabScroll = Instance.new("ScrollingFrame")
	tabScroll.Name = "CategoryTabs"
	tabScroll.Size = UDim2.new(1, -118, 0, MIN_TOUCH_SIZE + 4)
	tabScroll.BackgroundTransparency = 1
	tabScroll.BorderSizePixel = 0
	tabScroll.ScrollingDirection = Enum.ScrollingDirection.X
	tabScroll.ScrollBarThickness = 0
	tabScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabScroll.CanvasSize = UDim2.fromScale(0, 0)
	tabScroll.Parent = shelf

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
	guestbookShortcut.Position = UDim2.new(1, 0, 0, 2)
	guestbookShortcut.Size = UDim2.fromOffset(108, MIN_TOUCH_SIZE)
	addCorner(guestbookShortcut, 10)
	addStroke(guestbookShortcut, Colors.PaperBorder, 1.5)
	guestbookShortcut.Activated:Connect(function()
		playClick()
		showView("guestbook")
		fetchLibraryStateAsync()
	end)

	local countBar = makeLabel(
		shelf,
		"Memuat koleksi buku...",
		12,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	countBar.Name = "CountLabel"
	countBar.Position = UDim2.fromOffset(0, MIN_TOUCH_SIZE + 8)
	countBar.Size = UDim2.new(1, 0, 0, 22)
	countBar.TextTruncate = Enum.TextTruncate.AtEnd
	shelfCountLabel = countBar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "BookGridScroll"
	scroll.Position = UDim2.fromOffset(0, MIN_TOUCH_SIZE + 34)
	scroll.Size = UDim2.new(1, 0, 1, -(MIN_TOUCH_SIZE + 34))
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.Primary
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.Parent = shelf
	addPadding(scroll, 4, 4, 12, 4)
	shelfScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(12, 12)
	grid.CellSize = UDim2.fromOffset(200, 228)
	grid.Parent = scroll
	shelfGridLayout = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateShelfGridCellSize)
	)

	-- =========================================================================
	-- VIEW 2: Realistic Two-Page Open Book Spread Reader
	-- =========================================================================
	local reader = Instance.new("Frame")
	reader.Name = "ReaderView"
	reader.Size = UDim2.fromScale(1, 1)
	reader.BackgroundTransparency = 1
	reader.Visible = false
	reader.Parent = contentArea
	readerView = reader

	-- Top utility bar with Back, Pickup & Bookmark controls (all >= 44px)
	local topBar = Instance.new("Frame")
	topBar.Name = "ReaderTopBar"
	topBar.Size = UDim2.new(1, 0, 0, 60)
	topBar.BackgroundColor3 = Colors.FooterBg
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 16
	topBar.Parent = reader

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
	addPadding(actionScroll, 8, 14, 8, 14)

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

	-- Open-book stage area
	local pageOuter = Instance.new("Frame")
	pageOuter.Name = "PageOuter"
	pageOuter.Position = UDim2.fromOffset(0, 60)
	pageOuter.Size = UDim2.new(1, 0, 1, -128)
	pageOuter.BackgroundTransparency = 1
	pageOuter.Parent = reader
	addPadding(pageOuter, 12, 16, 12, 16)

	-- Outer hardcover leather binding shell
	local shell = Instance.new("Frame")
	shell.Name = "OpenBookShell"
	shell.AnchorPoint = Vector2.new(0.5, 0.5)
	shell.Position = UDim2.fromScale(0.5, 0.5)
	shell.Size = UDim2.fromScale(1, 1)
	shell.BackgroundColor3 = Colors.BookCoverBack
	shell.BorderSizePixel = 0
	shell.ZIndex = 12
	addCorner(shell, 12)
	addStroke(shell, Colors.BookCoverTrim, 2)
	addPadding(shell, 7, 10, 9, 10)
	shell.Parent = pageOuter
	bookShell = shell

	local shellMax = Instance.new("UISizeConstraint")
	shellMax.MaxSize = Vector2.new(920, 1000)
	shellMax.Parent = shell

	-- Stacked outer paper edges on left
	local lStack = Instance.new("Frame")
	lStack.Name = "LeftPageEdges"
	lStack.Position = UDim2.fromOffset(-5, 2)
	lStack.Size = UDim2.new(0, 6, 1, -4)
	lStack.BackgroundColor3 = Colors.PaperEdge3
	lStack.BorderSizePixel = 0
	lStack.ZIndex = 13
	lStack.Parent = shell
	leftEdgeStack = lStack

	local lEdgeMid = Instance.new("Frame")
	lEdgeMid.Position = UDim2.fromOffset(2, -1)
	lEdgeMid.Size = UDim2.new(0, 4, 1, 2)
	lEdgeMid.BackgroundColor3 = Colors.PaperEdge2
	lEdgeMid.BorderSizePixel = 0
	lEdgeMid.ZIndex = 13
	lEdgeMid.Parent = lStack

	local lEdgeInner = Instance.new("Frame")
	lEdgeInner.Position = UDim2.fromOffset(4, -2)
	lEdgeInner.Size = UDim2.new(0, 2, 1, 4)
	lEdgeInner.BackgroundColor3 = Colors.PaperEdge1
	lEdgeInner.BorderSizePixel = 0
	lEdgeInner.ZIndex = 13
	lEdgeInner.Parent = lStack

	-- Stacked outer paper edges on right
	local rStack = Instance.new("Frame")
	rStack.Name = "RightPageEdges"
	rStack.AnchorPoint = Vector2.new(1, 0)
	rStack.Position = UDim2.new(1, 5, 0, 2)
	rStack.Size = UDim2.new(0, 6, 1, -4)
	rStack.BackgroundColor3 = Colors.PaperEdge3
	rStack.BorderSizePixel = 0
	rStack.ZIndex = 13
	rStack.Parent = shell
	rightEdgeStack = rStack

	local rEdgeMid = Instance.new("Frame")
	rEdgeMid.Position = UDim2.fromOffset(0, -1)
	rEdgeMid.Size = UDim2.new(0, 4, 1, 2)
	rEdgeMid.BackgroundColor3 = Colors.PaperEdge2
	rEdgeMid.BorderSizePixel = 0
	rEdgeMid.ZIndex = 13
	rEdgeMid.Parent = rStack

	local rEdgeInner = Instance.new("Frame")
	rEdgeInner.Position = UDim2.fromOffset(0, -2)
	rEdgeInner.Size = UDim2.new(0, 2, 1, 4)
	rEdgeInner.BackgroundColor3 = Colors.PaperEdge1
	rEdgeInner.BorderSizePixel = 0
	rEdgeInner.ZIndex = 13
	rEdgeInner.Parent = rStack

	-- Inner open-page canvas
	local pagesHost = Instance.new("Frame")
	pagesHost.Name = "PagesHost"
	pagesHost.Size = UDim2.fromScale(1, 1)
	pagesHost.BackgroundColor3 = Colors.IvoryPaper
	pagesHost.BorderSizePixel = 0
	pagesHost.ClipsDescendants = true
	pagesHost.ZIndex = 13
	addCorner(pagesHost, 6)
	addStroke(pagesHost, Colors.PaperBorder, 1)
	pagesHost.Parent = shell

	leftScroll, leftChapterLabel, leftBodyLabel, leftPageNumLabel, leftRibbon =
		buildSinglePageColumn(pagesHost, "LeftPage", false)
	rightScroll, rightChapterLabel, rightBodyLabel, rightPageNumLabel, rightRibbon =
		buildSinglePageColumn(pagesHost, "RightPage", true)

	-- Decorative End-of-Book Leaf on final spread when total pages is odd
	if rightPageFrame then
		local endPlate = Instance.new("Frame")
		endPlate.Name = "EndOfBookPlate"
		endPlate.Size = UDim2.new(1, 0, 1, -34)
		endPlate.BackgroundColor3 = Colors.IvoryPaper
		endPlate.BorderSizePixel = 0
		endPlate.Visible = false
		endPlate.ZIndex = 15
		endPlate.Parent = rightPageFrame
		addPadding(endPlate, 32, 32, 32, 32)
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
			"AKHIR BUKU",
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

	-- Soft vertical center spine crease shadow (two-page spread only)
	local spineShadow = Instance.new("Frame")
	spineShadow.Name = "CenterSpineShadow"
	spineShadow.AnchorPoint = Vector2.new(0.5, 0)
	spineShadow.Position = UDim2.fromScale(0.5, 0)
	spineShadow.Size = UDim2.new(0, 44, 1, 0)
	spineShadow.BackgroundColor3 = Colors.SpineCreaseDark
	spineShadow.BackgroundTransparency = 0
	spineShadow.BorderSizePixel = 0
	spineShadow.ZIndex = 16
	spineShadow.Parent = pagesHost
	spineShadowFrame = spineShadow

	local spineGrad = Instance.new("UIGradient")
	spineGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.32, 0.86),
		NumberSequenceKeypoint.new(0.49, 0.62),
		NumberSequenceKeypoint.new(0.51, 0.62),
		NumberSequenceKeypoint.new(0.68, 0.86),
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
	centerLine.BackgroundTransparency = 0.55
	centerLine.BorderSizePixel = 0
	centerLine.ZIndex = 17
	centerLine.Parent = spineShadow

	-- Left spine shadow strip for single-page mobile mode
	local mobileSpine = Instance.new("Frame")
	mobileSpine.Name = "MobileLeftSpine"
	mobileSpine.Size = UDim2.new(0, 14, 1, 0)
	mobileSpine.BackgroundColor3 = Colors.SpineCreaseDark
	mobileSpine.BorderSizePixel = 0
	mobileSpine.Visible = false
	mobileSpine.ZIndex = 16
	mobileSpine.Parent = pagesHost
	singleSpineEdge = mobileSpine

	local mobileGrad = Instance.new("UIGradient")
	mobileGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(1, 1),
	})
	mobileGrad.Parent = mobileSpine

	-- Bottom navigation bar
	local footer = Instance.new("Frame")
	footer.Name = "ReaderFooter"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 68)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.ZIndex = 16
	footer.Parent = reader

	local pBtn = makeButton(footer, "‹ Sebelumnya", Colors.Primary, Colors.White, 13)
	pBtn.Name = "PrevPageButton"
	pBtn.AnchorPoint = Vector2.new(0, 0.5)
	pBtn.Position = UDim2.new(0, 14, 0.5, 0)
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
	centerStatus.Size = UDim2.fromOffset(0, 50)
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
		"Buku Selesai Dibaca!",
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
	nBtn.Position = UDim2.new(1, -14, 0.5, 0)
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
	addPadding(guestbook, 14, 16, 14, 16)
	guestbookView = guestbook

	local gbTop = Instance.new("Frame")
	gbTop.Name = "GuestbookTop"
	gbTop.Size = UDim2.new(1, 0, 0, 48)
	gbTop.BackgroundTransparency = 1
	gbTop.Parent = guestbook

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

	-- Summary stat cards row
	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.Position = UDim2.fromOffset(0, 58)
	statsRow.Size = UDim2.new(1, 0, 0, 82)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = guestbook

	local readCard = Instance.new("Frame")
	readCard.Name = "ReadStatCard"
	readCard.Size = UDim2.new(0.5, -6, 1, 0)
	readCard.BackgroundColor3 = Colors.IvoryPaper
	readCard.BorderSizePixel = 0
	addCorner(readCard, 12)
	addStroke(readCard, Colors.PaperBorder, 1.5)
	addPadding(readCard, 10, 14, 10, 14)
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
	addPadding(borrowCard, 10, 14, 10, 14)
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

	-- Visitor ledger panel
	local ledgerCard = Instance.new("Frame")
	ledgerCard.Name = "VisitorLedger"
	ledgerCard.Position = UDim2.fromOffset(0, 154)
	ledgerCard.Size = UDim2.new(1, 0, 1, -154)
	ledgerCard.BackgroundColor3 = Colors.CardBg
	ledgerCard.BorderSizePixel = 0
	ledgerCard.ClipsDescendants = true
	addCorner(ledgerCard, 12)
	addStroke(ledgerCard, Colors.PaperBorder, 1.5)
	ledgerCard.Parent = guestbook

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

	table.insert(
		connections,
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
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
	gui.DisplayOrder = 30
	gui.Parent = playerGui
	rootGui = gui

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
	isOpenState = true
	modalRoot.Visible = true
	showView("guestbook")
	fetchLibraryStateAsync()
end

function BookReaderUI.close(): ()
	isOpenState = false
	if modalRoot then
		modalRoot.Visible = false
	end
end

function BookReaderUI.isOpen(): boolean
	return isOpenState
end

return BookReaderUI
