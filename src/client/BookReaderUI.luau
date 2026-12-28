--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))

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
	coverKey: string,
	coverColor: Color3,
	pages: { BookPage },
}

local GUI_NAME = "BookReaderUI"
local MIN_TOUCH_SIZE = 44

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(16, 22, 18),
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSub = Color3.fromRGB(210, 236, 218),
	ShelfBg = Color3.fromRGB(245, 241, 231),
	ShelfBorder = Color3.fromRGB(204, 194, 174),
	CardBg = Color3.fromRGB(255, 253, 248),
	CardBorder = Color3.fromRGB(214, 206, 188),
	CreamPage = Color3.fromRGB(251, 246, 236),
	CreamPageBorder = Color3.fromRGB(218, 204, 178),
	PageRule = Color3.fromRGB(214, 198, 170),
	SpineShadow = Color3.fromRGB(224, 212, 190),
	SepiaTitle = Color3.fromRGB(54, 40, 28),
	SepiaBody = Color3.fromRGB(68, 54, 40),
	SepiaMuted = Color3.fromRGB(118, 100, 80),
	Primary = Color3.fromRGB(38, 118, 72),
	PrimarySoft = Color3.fromRGB(222, 242, 226),
	PrimaryText = Color3.fromRGB(28, 92, 54),
	ButtonMutedBg = Color3.fromRGB(222, 216, 204),
	ButtonMutedText = Color3.fromRGB(128, 118, 104),
	GradeBadgeBg = Color3.fromRGB(255, 244, 214),
	GradeBadgeText = Color3.fromRGB(132, 86, 18),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	White = Color3.fromRGB(255, 255, 255),
	FooterBg = Color3.fromRGB(242, 236, 222),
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
local currentMode: "shelf" | "reader" = "shelf"
local textScale = Config.DEFAULT_PREFERENCES.textScale or 1.0
local booksLoaded = false
local books: { BookEntry } = {}
local selectedBook: BookEntry? = nil
local currentPageIndex = 1

local modalRoot: Frame? = nil
local headerTitleLabel: TextLabel? = nil
local headerSubtitleLabel: TextLabel? = nil
local shelfView: Frame? = nil
local shelfCountLabel: TextLabel? = nil
local shelfScroll: ScrollingFrame? = nil
local shelfGridLayout: UIGridLayout? = nil
local readerView: Frame? = nil
local readerGradeChip: TextLabel? = nil
local readerCategoryChip: TextLabel? = nil
local readerPageScroll: ScrollingFrame? = nil
local readerChapterLabel: TextLabel? = nil
local readerBodyLabel: TextLabel? = nil
local readerFooterLabel: TextLabel? = nil
local prevButton: TextButton? = nil
local nextButton: TextButton? = nil

local connections: { RBXScriptConnection } = {}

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
	local cellHeight = math.clamp(math.floor(194 * math.max(textScale, 0.95)), 188, 224)
	grid.CellSize = UDim2.fromOffset(math.max(cellWidth, 150), cellHeight)
	grid.CellPadding = UDim2.fromOffset(gap, gap)
end

local function clearChildren(container: GuiObject)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function applyTextScaleToReader()
	local scale = math.clamp(textScale, 0.85, 1.4)
	if readerChapterLabel then
		readerChapterLabel.TextSize = math.floor(20 * scale + 0.5)
	end
	if readerBodyLabel then
		readerBodyLabel.TextSize = math.floor(16 * scale + 0.5)
	end
end

local function renderReaderPage()
	local book = selectedBook
	if not book then
		return
	end

	local totalPages = math.max(#book.pages, 1)
	currentPageIndex = math.clamp(currentPageIndex, 1, totalPages)
	local page = book.pages[currentPageIndex] or {
		title = book.title,
		content = "",
	}

	if headerTitleLabel then
		headerTitleLabel.Text = book.title
	end
	if headerSubtitleLabel then
		headerSubtitleLabel.Text = string.format("%s  •  %s", book.author, book.gradeRange)
	end
	if readerGradeChip then
		readerGradeChip.Text = book.gradeRange
	end
	if readerCategoryChip then
		readerCategoryChip.Text = string.upper(book.category)
	end
	if readerChapterLabel then
		readerChapterLabel.Text = page.title
	end
	if readerBodyLabel then
		readerBodyLabel.Text = page.content
	end
	if readerPageScroll then
		readerPageScroll.CanvasPosition = Vector2.new(0, 0)
	end
	if readerFooterLabel then
		readerFooterLabel.Text = string.format("Hal. %d / %d", currentPageIndex, totalPages)
	end

	local canPrev = currentPageIndex > 1
	local canNext = currentPageIndex < totalPages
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

	applyTextScaleToReader()
end

local function showView(mode: "shelf" | "reader")
	currentMode = mode
	if shelfView then
		shelfView.Visible = (mode == "shelf")
	end
	if readerView then
		readerView.Visible = (mode == "reader")
	end
	if mode == "shelf" then
		if headerTitleLabel then
			headerTitleLabel.Text = "Perpustakaan Tunas Ilmu"
		end
		if headerSubtitleLabel then
			headerSubtitleLabel.Text = "Rak Buku & Cerpen Pilihan Siswa • " .. Config.SCHOOL_NAME
		end
		updateShelfGridCellSize()
	else
		renderReaderPage()
	end
end

local function openBook(book: BookEntry)
	playClick()
	selectedBook = book
	currentPageIndex = 1
	showView("reader")
end

local function buildShelfCards()
	local scroll = shelfScroll
	if not scroll then
		return
	end
	clearChildren(scroll)

	if #books == 0 then
		if shelfCountLabel then
			shelfCountLabel.Text = "Koleksi buku belum tersedia"
		end
		local emptyBox = Instance.new("Frame")
		emptyBox.Name = "EmptyShelf"
		emptyBox.Size = UDim2.new(1, -8, 0, 140)
		emptyBox.BackgroundColor3 = Colors.CreamPage
		emptyBox.BorderSizePixel = 0
		addCorner(emptyBox, 12)
		addStroke(emptyBox, Colors.CreamPageBorder, 1)
		addPadding(emptyBox, 20, 20, 20, 20)
		emptyBox.Parent = scroll

		local msg = makeLabel(
			emptyBox,
			"Koleksi buku sedang disiapkan oleh petugas perpustakaan.\nSilakan kembali sebentar lagi!",
			15,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		msg.Size = UDim2.fromScale(1, 1)
		msg.TextWrapped = true
		return
	end

	if shelfCountLabel then
		shelfCountLabel.Text = string.format(
			"%d Buku & Cerpen Tersedia  •  Pilih sampul untuk mulai membaca",
			#books
		)
	end

	for index, book in ipairs(books) do
		local card = Instance.new("TextButton")
		card.Name = "BookCard_" .. book.id
		card.LayoutOrder = index
		card.AutoButtonColor = true
		card.BackgroundColor3 = Colors.CardBg
		card.BorderSizePixel = 0
		card.Text = ""
		card.ClipsDescendants = true
		addCorner(card, 12)
		addStroke(card, Colors.CardBorder, 1.5)
		card.Parent = scroll

		-- Top colored cover area
		local cover = Instance.new("Frame")
		cover.Name = "Cover"
		cover.Size = UDim2.new(1, 0, 0, 88)
		cover.BackgroundColor3 = book.coverColor
		cover.BorderSizePixel = 0
		cover.ClipsDescendants = true
		cover.Parent = card

		-- Subtle spine stripe on left edge for book look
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
			-- Crisp decorative book emblem + monogram when PNG isn't uploaded yet
			local monogramBox = Instance.new("Frame")
			monogramBox.Name = "MonogramBadge"
			monogramBox.AnchorPoint = Vector2.new(0.5, 0.5)
			monogramBox.Position = UDim2.new(0.5, 4, 0.5, 0)
			monogramBox.Size = UDim2.fromOffset(48, 48)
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
				18,
				Colors.White,
				Enum.Font.GothamBold,
				Enum.TextXAlignment.Center
			)
			monogramText.Size = UDim2.fromScale(1, 1)

			local pagesChip = Instance.new("Frame")
			pagesChip.Name = "PageCountChip"
			pagesChip.AnchorPoint = Vector2.new(1, 1)
			pagesChip.Position = UDim2.new(1, -8, 1, -8)
			pagesChip.AutomaticSize = Enum.AutomaticSize.X
			pagesChip.Size = UDim2.fromOffset(0, 20)
			pagesChip.BackgroundColor3 = Color3.new(0, 0, 0)
			pagesChip.BackgroundTransparency = 0.55
			pagesChip.BorderSizePixel = 0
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
		end

		-- Bottom metadata body
		local body = Instance.new("Frame")
		body.Name = "Info"
		body.Position = UDim2.fromOffset(0, 88)
		body.Size = UDim2.new(1, 0, 1, -88)
		body.BackgroundTransparency = 1
		body.Parent = card
		addPadding(body, 9, 10, 9, 10)

		local bodyLayout = Instance.new("UIListLayout")
		bodyLayout.FillDirection = Enum.FillDirection.Vertical
		bodyLayout.Padding = UDim.new(0, 4)
		bodyLayout.Parent = body

		-- Badge row (grade + category)
		local badgeRow = Instance.new("Frame")
		badgeRow.Name = "Badges"
		badgeRow.LayoutOrder = 1
		badgeRow.Size = UDim2.new(1, 0, 0, 20)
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
			math.floor(14 * math.clamp(textScale, 0.9, 1.15) + 0.5),
			Colors.SepiaTitle,
			Enum.Font.GothamBold,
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
			12,
			Colors.SepiaMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		authorLbl.LayoutOrder = 3
		authorLbl.Size = UDim2.new(1, 0, 0, 18)
		authorLbl.TextTruncate = Enum.TextTruncate.AtEnd

		card.Activated:Connect(function()
			openBook(book)
		end)
	end

	updateShelfGridCellSize()
end

local function stepPage(delta: number)
	local book = selectedBook
	if not book or currentMode ~= "reader" then
		return
	end
	local target = currentPageIndex + delta
	if target < 1 or target > #book.pages then
		return
	end
	playClick()
	currentPageIndex = target
	renderReaderPage()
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
	card.Size = UDim2.fromScale(0.94, 0.9)
	card.BackgroundColor3 = Colors.ShelfBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 11
	addCorner(card, 16)
	addStroke(card, Colors.ShelfBorder, 1.5)
	card.Parent = root

	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(960, 680)
	maxSize.MinSize = Vector2.new(300, 320)
	maxSize.Parent = card

	-- Dark-green school header matching ReportUI
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 66)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.ZIndex = 12
	header.Parent = card

	local headerTitleGroup = Instance.new("Frame")
	headerTitleGroup.Name = "TitleGroup"
	headerTitleGroup.BackgroundTransparency = 1
	headerTitleGroup.Position = UDim2.fromOffset(16, 10)
	headerTitleGroup.Size = UDim2.new(1, -124, 1, -20)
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
	headerSubtitleLabel = subLbl

	local closeBtn = makeButton(header, "Tutup", Colors.CloseBg, Colors.CloseText, 14)
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(88, MIN_TOUCH_SIZE)
	addCorner(closeBtn, 10)
	closeBtn.Activated:Connect(function()
		playClick()
		BookReaderUI.close()
	end)

	-- Body container below header
	local contentArea = Instance.new("Frame")
	contentArea.Name = "ContentArea"
	contentArea.Position = UDim2.fromOffset(0, 66)
	contentArea.Size = UDim2.new(1, 0, 1, -66)
	contentArea.BackgroundTransparency = 1
	contentArea.ZIndex = 12
	contentArea.Parent = card

	-- =========================================================================
	-- VIEW 1: Shelf / Library Catalog
	-- =========================================================================
	local shelf = Instance.new("Frame")
	shelf.Name = "ShelfView"
	shelf.Size = UDim2.fromScale(1, 1)
	shelf.BackgroundTransparency = 1
	shelf.Parent = contentArea
	addPadding(shelf, 12, 14, 12, 14)
	shelfView = shelf

	local countBar = makeLabel(
		shelf,
		"Memuat koleksi buku...",
		13,
		Colors.SepiaMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	countBar.Name = "CountLabel"
	countBar.Size = UDim2.new(1, 0, 0, 24)
	countBar.TextTruncate = Enum.TextTruncate.AtEnd
	shelfCountLabel = countBar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "BookGridScroll"
	scroll.Position = UDim2.fromOffset(0, 30)
	scroll.Size = UDim2.new(1, 0, 1, -30)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.Primary
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.Parent = shelf
	addPadding(scroll, 4, 4, 10, 4)
	shelfScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(12, 12)
	grid.CellSize = UDim2.fromOffset(200, 198)
	grid.Parent = scroll
	shelfGridLayout = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateShelfGridCellSize)
	)

	-- =========================================================================
	-- VIEW 2: Warm Cream Page Reader
	-- =========================================================================
	local reader = Instance.new("Frame")
	reader.Name = "ReaderView"
	reader.Size = UDim2.fromScale(1, 1)
	reader.BackgroundTransparency = 1
	reader.Visible = false
	reader.Parent = contentArea
	readerView = reader

	-- Top utility bar with Kembali ke Rak & badges
	local topBar = Instance.new("Frame")
	topBar.Name = "ReaderTopBar"
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.BackgroundColor3 = Colors.FooterBg
	topBar.BorderSizePixel = 0
	topBar.Parent = reader

	local backBtn = makeButton(topBar, "‹ Kembali ke Rak", Colors.White, Colors.PrimaryText, 14)
	backBtn.Name = "BackToShelfButton"
	backBtn.AnchorPoint = Vector2.new(0, 0.5)
	backBtn.Position = UDim2.new(0, 14, 0.5, 0)
	backBtn.Size = UDim2.fromOffset(152, MIN_TOUCH_SIZE)
	addCorner(backBtn, 10)
	addStroke(backBtn, Colors.Primary, 1)
	backBtn.Activated:Connect(function()
		playClick()
		showView("shelf")
	end)

	local chipRow = Instance.new("Frame")
	chipRow.Name = "ReaderChips"
	chipRow.AnchorPoint = Vector2.new(1, 0.5)
	chipRow.Position = UDim2.new(1, -14, 0.5, 0)
	chipRow.AutomaticSize = Enum.AutomaticSize.X
	chipRow.Size = UDim2.fromOffset(0, 26)
	chipRow.BackgroundTransparency = 1
	chipRow.Parent = topBar

	local chipLayout = Instance.new("UIListLayout")
	chipLayout.FillDirection = Enum.FillDirection.Horizontal
	chipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	chipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	chipLayout.Padding = UDim.new(0, 6)
	chipLayout.Parent = chipRow

	local gChip = makeLabel(
		chipRow,
		"Kelas 1–6",
		11,
		Colors.GradeBadgeText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	gChip.BackgroundTransparency = 0
	gChip.BackgroundColor3 = Colors.GradeBadgeBg
	gChip.AutomaticSize = Enum.AutomaticSize.X
	gChip.Size = UDim2.fromOffset(0, 24)
	addCorner(gChip, 6)
	addPadding(gChip, 0, 8, 0, 8)
	readerGradeChip = gChip

	local cChip = makeLabel(
		chipRow,
		"CERPEN",
		11,
		Colors.PrimaryText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	cChip.BackgroundTransparency = 0
	cChip.BackgroundColor3 = Colors.PrimarySoft
	cChip.AutomaticSize = Enum.AutomaticSize.X
	cChip.Size = UDim2.fromOffset(0, 24)
	addCorner(cChip, 6)
	addPadding(cChip, 0, 8, 0, 8)
	readerCategoryChip = cChip

	-- Cream page holder
	local pageOuter = Instance.new("Frame")
	pageOuter.Name = "PageOuter"
	pageOuter.Position = UDim2.fromOffset(0, 56)
	pageOuter.Size = UDim2.new(1, 0, 1, -120)
	pageOuter.BackgroundTransparency = 1
	pageOuter.Parent = reader
	addPadding(pageOuter, 12, 16, 12, 16)

	local pageCard = Instance.new("Frame")
	pageCard.Name = "CreamPageCard"
	pageCard.AnchorPoint = Vector2.new(0.5, 0)
	pageCard.Position = UDim2.fromScale(0.5, 0)
	pageCard.Size = UDim2.fromScale(1, 1)
	pageCard.BackgroundColor3 = Colors.CreamPage
	pageCard.BorderSizePixel = 0
	pageCard.ClipsDescendants = true
	addCorner(pageCard, 12)
	addStroke(pageCard, Colors.CreamPageBorder, 1.5)
	pageCard.Parent = pageOuter

	local pageMax = Instance.new("UISizeConstraint")
	pageMax.MaxSize = Vector2.new(760, 1000)
	pageMax.Parent = pageCard

	-- Thin warm spine strip on left side of page
	local spineStrip = Instance.new("Frame")
	spineStrip.Name = "SpineEdge"
	spineStrip.Size = UDim2.new(0, 8, 1, 0)
	spineStrip.BackgroundColor3 = Colors.SpineShadow
	spineStrip.BorderSizePixel = 0
	spineStrip.Parent = pageCard

	local pageScroll = Instance.new("ScrollingFrame")
	pageScroll.Name = "PageTextScroll"
	pageScroll.Position = UDim2.fromOffset(8, 0)
	pageScroll.Size = UDim2.new(1, -8, 1, 0)
	pageScroll.BackgroundTransparency = 1
	pageScroll.BorderSizePixel = 0
	pageScroll.ScrollBarThickness = 6
	pageScroll.ScrollBarImageColor3 = Colors.CreamPageBorder
	pageScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	pageScroll.CanvasSize = UDim2.fromScale(0, 0)
	pageScroll.Parent = pageCard
	addPadding(pageScroll, 22, 26, 26, 26)
	readerPageScroll = pageScroll

	local pageLayout = Instance.new("UIListLayout")
	pageLayout.FillDirection = Enum.FillDirection.Vertical
	pageLayout.Padding = UDim.new(0, 12)
	pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pageLayout.Parent = pageScroll

	local chapterLbl = makeLabel(
		pageScroll,
		"Bab 1",
		20,
		Colors.SepiaTitle,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	chapterLbl.Name = "ChapterTitle"
	chapterLbl.LayoutOrder = 1
	chapterLbl.Size = UDim2.fromScale(1, 0)
	chapterLbl.AutomaticSize = Enum.AutomaticSize.Y
	chapterLbl.TextWrapped = true
	readerChapterLabel = chapterLbl

	local rule = Instance.new("Frame")
	rule.Name = "TitleDivider"
	rule.LayoutOrder = 2
	rule.Size = UDim2.new(1, 0, 0, 2)
	rule.BackgroundColor3 = Colors.PageRule
	rule.BorderSizePixel = 0
	rule.Parent = pageScroll

	local bodyLbl =
		makeLabel(pageScroll, "", 16, Colors.SepiaBody, Enum.Font.Gotham, Enum.TextXAlignment.Left)
	bodyLbl.Name = "BodyText"
	bodyLbl.LayoutOrder = 3
	bodyLbl.Size = UDim2.fromScale(1, 0)
	bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
	bodyLbl.TextWrapped = true
	bodyLbl.TextYAlignment = Enum.TextYAlignment.Top
	bodyLbl.LineHeight = 1.45
	readerBodyLabel = bodyLbl

	-- Bottom navigation bar
	local footer = Instance.new("Frame")
	footer.Name = "ReaderFooter"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 64)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.Parent = reader

	local pBtn = makeButton(footer, "‹ Sebelumnya", Colors.Primary, Colors.White, 14)
	pBtn.Name = "PrevPageButton"
	pBtn.AnchorPoint = Vector2.new(0, 0.5)
	pBtn.Position = UDim2.new(0, 14, 0.5, 0)
	pBtn.Size = UDim2.fromOffset(132, MIN_TOUCH_SIZE)
	addCorner(pBtn, 10)
	pBtn.Activated:Connect(function()
		stepPage(-1)
	end)
	prevButton = pBtn

	local pageCounter = makeLabel(
		footer,
		"Hal. 1 / 1",
		15,
		Colors.SepiaTitle,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	pageCounter.Name = "PageCounter"
	pageCounter.AnchorPoint = Vector2.new(0.5, 0.5)
	pageCounter.Position = UDim2.fromScale(0.5, 0.5)
	pageCounter.Size = UDim2.fromOffset(120, 28)
	readerFooterLabel = pageCounter

	local nBtn = makeButton(footer, "Berikutnya ›", Colors.Primary, Colors.White, 14)
	nBtn.Name = "NextPageButton"
	nBtn.AnchorPoint = Vector2.new(1, 0.5)
	nBtn.Position = UDim2.new(1, -14, 0.5, 0)
	nBtn.Size = UDim2.fromOffset(132, MIN_TOUCH_SIZE)
	addCorner(nBtn, 10)
	nBtn.Activated:Connect(function()
		stepPage(1)
	end)
	nextButton = nBtn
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
			elseif input.KeyCode == Enum.KeyCode.Left and currentMode == "reader" then
				stepPage(-1)
			elseif input.KeyCode == Enum.KeyCode.Right and currentMode == "reader" then
				stepPage(1)
			end
		end)
	)

	initialized = true
	task.spawn(loadBooksFromStorage)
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

function BookReaderUI.open(): ()
	if not initialized or not modalRoot then
		return
	end

	loadBooksFromStorage()
	buildShelfCards()
	isOpenState = true
	modalRoot.Visible = true
	showView("shelf")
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
