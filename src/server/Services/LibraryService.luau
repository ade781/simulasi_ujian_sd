--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Types = require(Shared:WaitForChild("Types"))

local LibraryService = {}

type EconomyServiceLike = {
	awardActivity: (
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult,
}

type ReportServiceLike = {
	recordSchoolActivityBadge: ((userId: number, badgeId: string) -> any)?,
}

type QuestServiceLike = {
	recordEvent: (
		userId: number,
		eventType: string,
		filterValue: string?,
		amount: number?
	) -> number,
}

type ClubServiceLike = {
	addPoints: (userId: number, amount: number, reason: string) -> any,
}

type BookMeta = {
	id: string,
	title: string,
	author: string,
	category: string,
	coverKey: string,
	accentColor: Color3,
	pageCount: number,
}

type PlayerLibraryState = {
	booksRead: { [string]: boolean },
	bookmarks: { [string]: number },
	borrowedBookId: string?,
	lastEventAt: { [string]: number },
}

type GuestEntry = {
	userId: number,
	name: string,
	readCount: number,
	borrowedTitle: string?,
}

export type LibraryStatePayload = {
	booksRead: { [string]: boolean },
	bookmarks: { [string]: number },
	borrowedBookId: string?,
	guestCount: number,
	recentGuests: { { name: string, readCount: number, borrowedTitle: string? } },
}

local REMOTES_FOLDER_NAME = "Remotes"
local REMOTE_WAIT_TIMEOUT = 10
local MAX_RECENT_GUESTS = 12
local ACTIVITY_ID = "perpustakaan"
local REWARD_COINS = 10
local REWARD_STARS = 1
local REWARD_COOLDOWN_SECONDS = 45
local CLUB_POINTS_LIBRARY_READ = 8
local BADGE_ID = "kutu_buku"
local DESK_PROMPT_NAME = "LibraryDeskPrompt"

local READING_TIPS: { string } = {
	"Rekomendasi: 'Legenda Roro Jonggrang & Candi Prambanan' — serunya kisah budaya DIY!",
	"Rekomendasi: 'Kriya Gerabah Kasongan Bantul' — yuk kenali kerajinan khas Bantul!",
	"Tips Membaca: Catat 3 kata baru dari buku favoritmu supaya kosakata makin kaya.",
	"Rekomendasi: 'Kisah Pangeran Diponegoro' — belajar semangat pantang menyerah dari pahlawan Yogyakarta.",
	"Tips Membaca: Baca 15 menit setiap hari di perpustakaan agar makin siap menghadapi ujian SD.",
	"Rekomendasi: 'Mengenal Batik Parang & Kawung' — warisan budaya Nusantara kebanggaan Bantul.",
}

local REMOTE_NAMES = table.freeze({
	PickupBook = "PickupBook",
	MarkBookRead = "MarkBookRead",
	ToggleBookmark = "ToggleBookmark",
	GetLibraryState = "GetLibraryState",
	SignGuestbook = "SignGuestbook",
})

local RATE_LIMITS = table.freeze({
	PickupBook = 0.35,
	MarkBookRead = 0.15,
	ToggleBookmark = 0.15,
	GetLibraryState = 0.15,
	SignGuestbook = 0.45,
})

local FALLBACK_COVER_COLORS: { Color3 } = {
	Color3.fromRGB(15, 118, 110),
	Color3.fromRGB(180, 83, 9),
	Color3.fromRGB(3, 105, 161),
	Color3.fromRGB(153, 27, 27),
	Color3.fromRGB(21, 128, 61),
	Color3.fromRGB(29, 78, 216),
	Color3.fromRGB(55, 48, 163),
}

local initialized = false
local booksLoaded = false
local booksById: { [string]: BookMeta } = {}
local playerStates: { [number]: PlayerLibraryState } = {}
local guestCount = 0
local guestSignedByUserId: { [number]: boolean } = {}
local recentGuests: { GuestEntry } = {}
local wiredPrompts: { [Instance]: boolean } = {}
local wiredDeskRoots: { [Instance]: boolean } = {}
local cachedEconomyService: EconomyServiceLike? = nil
local cachedReportService: ReportServiceLike? = nil
local cachedQuestService: QuestServiceLike? = nil
local cachedClubService: ClubServiceLike? = nil

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if not ok or type(loaded) ~= "table" then
		warn(
			string.format("[LibraryService] Failed to require %s: %s", moduleName, tostring(loaded))
		)
		return nil
	end

	return loaded
end

local function getEconomyService(): EconomyServiceLike?
	if cachedEconomyService ~= nil then
		return cachedEconomyService
	end

	local loaded = safeRequireSibling("EconomyService")
	if loaded ~= nil and type(loaded.awardActivity) == "function" then
		cachedEconomyService = loaded :: EconomyServiceLike
		return cachedEconomyService
	end

	return nil
end

local function getReportService(): ReportServiceLike?
	if cachedReportService ~= nil then
		return cachedReportService
	end

	local loaded = safeRequireSibling("ReportService")
	if loaded ~= nil then
		cachedReportService = loaded :: ReportServiceLike
		return cachedReportService
	end

	return nil
end

local function recordQuestEvent(
	userId: number,
	eventType: string,
	filterValue: string?,
	amount: number?
): ()
	local questService = cachedQuestService
	if questService == nil then
		local loaded = safeRequireSibling("QuestService")
		if loaded == nil or type(loaded.recordEvent) ~= "function" then
			return
		end
		questService = loaded :: QuestServiceLike
		cachedQuestService = questService
	end

	local ok, err = pcall(questService.recordEvent, userId, eventType, filterValue, amount)
	if not ok then
		warn(string.format("[LibraryService] recordEvent failed: %s", tostring(err)))
	end
end

local function recordClubPoints(userId: number, amount: number, reason: string): ()
	local clubService = cachedClubService
	if clubService == nil then
		local loaded = safeRequireSibling("ClubService")
		if loaded == nil or type(loaded.addPoints) ~= "function" then
			return
		end
		clubService = loaded :: ClubServiceLike
		cachedClubService = clubService
	end

	local ok, err = pcall(clubService.addPoints, userId, amount, reason)
	if not ok then
		warn(string.format("[LibraryService] ClubService.addPoints failed: %s", tostring(err)))
	end
end

local function sanitizeTopic(bookTopic: any): string?
	if type(bookTopic) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(bookTopic, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	if #trimmed > 64 then
		trimmed = string.sub(trimmed, 1, 64)
	end
	return trimmed
end

local function pickReadingTip(bookTopic: any): string
	local topic = sanitizeTopic(bookTopic)
	if topic ~= nil then
		return string.format(
			"Rekomendasi bacaan topik '%s': catat poin penting dan ceritakan kembali dengan bahasamu sendiri!",
			topic
		)
	end
	return READING_TIPS[math.random(1, #READING_TIPS)]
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

local function darkenColor(color: Color3, factor: number): Color3
	return Color3.new(
		math.clamp(color.R * factor, 0, 1),
		math.clamp(color.G * factor, 0, 1),
		math.clamp(color.B * factor, 0, 1)
	)
end

local function extractBookList(rawData: any): { any }?
	if type(rawData) == "table" and type(rawData.books) == "table" then
		return rawData.books
	end
	if type(rawData) == "table" then
		return rawData
	end
	return nil
end

local function loadBooksMetadata()
	if booksLoaded and next(booksById) ~= nil then
		return
	end

	local booksFolder = ReplicatedStorage:FindFirstChild("BooksData")
		or ReplicatedStorage:WaitForChild("BooksData", 5)
	if not booksFolder then
		warn("[LibraryService] ReplicatedStorage.BooksData not found")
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
		warn("[LibraryService] No book modules found inside ReplicatedStorage.BooksData")
		return
	end

	local seenIds: { [string]: boolean } = {}
	local loadedCount = 0

	for _, dataNode in ipairs(dataNodes) do
		local rawData: any = nil
		if dataNode:IsA("ModuleScript") then
			local ok, result = pcall(require, dataNode)
			if ok then
				rawData = result
			else
				warn(
					string.format(
						"[LibraryService] Failed to require %s: %s",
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
						"[LibraryService] Failed to JSONDecode %s: %s",
						dataNode.Name,
						tostring(decoded)
					)
				)
				rawData = nil
			end
		end

		local listSource = extractBookList(rawData)
		if listSource then
			for index, item in ipairs(listSource) do
				if type(item) == "table" then
					local rawId = item.id
					if type(rawId) == "string" and rawId ~= "" and not seenIds[rawId] then
						seenIds[rawId] = true
						local title = if type(item.title) == "string" and item.title ~= ""
							then item.title
							else "Buku " .. tostring(loadedCount + index)
						local author = if type(item.author) == "string"
								and item.author ~= ""
							then item.author
							else "Tim Perpustakaan"
						local category = if type(item.category) == "string"
								and item.category ~= ""
							then item.category
							else "Bacaan"
						local rawPages = item.pages or item.halaman or item.chapters
						local pageCount = if type(rawPages) == "table"
							then math.max(1, #rawPages)
							else 1

						local rawCoverKey = item.cover_key or item.coverKey or rawId
						local coverKey = if type(rawCoverKey) == "string"
							then rawCoverKey
							else rawId

						booksById[rawId] = {
							id = rawId,
							title = title,
							author = author,
							category = category,
							coverKey = coverKey,
							accentColor = parseColor(
								item.accent_color or item.cover_color or item.coverColor,
								loadedCount + 1
							),
							pageCount = pageCount,
						}
						loadedCount += 1
					end
				end
			end
		end
	end

	booksLoaded = loadedCount > 0
end

local function ensureRemotesFolder(remotesArg: any?): Folder
	if type(remotesArg) == "table" then
		local passedFolder = remotesArg.folder
		if typeof(passedFolder) == "Instance" and passedFolder:IsA("Folder") then
			return passedFolder
		end
	end

	local existing = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER_NAME)
		or ReplicatedStorage:WaitForChild(REMOTES_FOLDER_NAME, REMOTE_WAIT_TIMEOUT)
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = REMOTES_FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

local function resolveRemoteEvent(folder: Folder, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name) or folder:WaitForChild(name, 2)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function resolveRemoteFunction(folder: Folder, name: string): RemoteFunction
	local existing = folder:FindFirstChild(name) or folder:WaitForChild(name, 2)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function getOrCreateState(player: Player): PlayerLibraryState
	local existing = playerStates[player.UserId]
	if existing then
		return existing
	end

	local state: PlayerLibraryState = {
		booksRead = {},
		bookmarks = {},
		borrowedBookId = nil,
		lastEventAt = {},
	}
	playerStates[player.UserId] = state
	return state
end

local function isAllowed(state: PlayerLibraryState, actionKey: string): boolean
	local cooldown = RATE_LIMITS[actionKey] or 0.15
	local now = os.clock()
	local lastTime = state.lastEventAt[actionKey]
	if lastTime and (now - lastTime) < cooldown then
		return false
	end
	state.lastEventAt[actionKey] = now
	return true
end

local function countReadBooks(booksRead: { [string]: boolean }): number
	local total = 0
	for _, isRead in pairs(booksRead) do
		if isRead then
			total += 1
		end
	end
	return total
end

local function getBorrowedTitle(borrowedBookId: string?): string?
	if not borrowedBookId then
		return nil
	end
	local book = booksById[borrowedBookId]
	return if book then book.title else nil
end

local function buildLibraryStatePayload(player: Player): LibraryStatePayload
	local state = getOrCreateState(player)

	local booksReadCopy: { [string]: boolean } = {}
	for bookId, isRead in pairs(state.booksRead) do
		if isRead then
			booksReadCopy[bookId] = true
		end
	end

	local bookmarksCopy: { [string]: number } = table.clone(state.bookmarks)

	local guestsCopy: { { name: string, readCount: number, borrowedTitle: string? } } = {}
	for _, entry in ipairs(recentGuests) do
		table.insert(guestsCopy, {
			name = entry.name,
			readCount = entry.readCount,
			borrowedTitle = entry.borrowedTitle,
		})
	end

	return {
		booksRead = booksReadCopy,
		bookmarks = bookmarksCopy,
		borrowedBookId = state.borrowedBookId,
		guestCount = guestCount,
		recentGuests = guestsCopy,
	}
end

local function refreshGuestbookSnapshot(player: Player)
	local state = getOrCreateState(player)
	for _, entry in ipairs(recentGuests) do
		if entry.userId == player.UserId then
			entry.name = player.DisplayName
			entry.readCount = countReadBooks(state.booksRead)
			entry.borrowedTitle = getBorrowedTitle(state.borrowedBookId)
			return
		end
	end
end

local function removeExistingLibraryTools(player: Player)
	local function purgeContainer(container: Instance?)
		if not container then
			return
		end
		for _, child in ipairs(container:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute("IsLibraryBook") == true then
				child:Destroy()
			end
		end
	end

	purgeContainer(player:FindFirstChildOfClass("Backpack"))
	purgeContainer(player.Character)
end

local function makeBookPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Parent = parent
	return part
end

local function weldToHandle(handle: BasePart, part: BasePart, offset: CFrame)
	part.CFrame = handle.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = part
	weld.Parent = part
end

local function getBookCoverAssetId(coverKey: string): string
	local coverTable = (AssetIds :: any).BookCovers
	if type(coverTable) ~= "table" or coverKey == "" then
		return ""
	end
	local raw = coverTable[coverKey]
	if type(raw) ~= "string" then
		return ""
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return ""
	end
	if string.match(trimmed, "^%d+$") then
		return "rbxassetid://" .. trimmed
	end
	return trimmed
end

local function attachCoverSurfaceGui(cover: BasePart, face: Enum.NormalId, book: BookMeta)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CoverLabel"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.LightInfluence = 0.35
	gui.Parent = cover

	local coverAssetId = getBookCoverAssetId(book.coverKey)
	if coverAssetId ~= "" then
		local coverImg = Instance.new("ImageLabel")
		coverImg.Name = "CoverImage"
		coverImg.Size = UDim2.fromScale(1, 1)
		coverImg.BackgroundTransparency = 1
		coverImg.Image = coverAssetId
		coverImg.ScaleType = Enum.ScaleType.Crop
		coverImg.Parent = gui
		return
	end

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = gui

	local border = Instance.new("Frame")
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.fromScale(0.86, 0.88)
	border.BackgroundTransparency = 1
	border.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(246, 232, 186)
	stroke.Thickness = 2
	stroke.Transparency = 0.25
	stroke.Parent = border

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = border

	local topBand = Instance.new("Frame")
	topBand.AnchorPoint = Vector2.new(0.5, 0)
	topBand.Position = UDim2.fromScale(0.5, 0.08)
	topBand.Size = UDim2.fromScale(0.76, 0.14)
	topBand.BackgroundColor3 = Color3.fromRGB(250, 240, 206)
	topBand.BackgroundTransparency = 0.12
	topBand.BorderSizePixel = 0
	topBand.Parent = frame

	local topCorner = Instance.new("UICorner")
	topCorner.CornerRadius = UDim.new(0, 4)
	topCorner.Parent = topBand

	local categoryLabel = Instance.new("TextLabel")
	categoryLabel.Size = UDim2.fromScale(0.92, 0.9)
	categoryLabel.Position = UDim2.fromScale(0.04, 0.05)
	categoryLabel.BackgroundTransparency = 1
	categoryLabel.Font = Enum.Font.GothamBold
	categoryLabel.Text = string.upper(book.category)
	categoryLabel.TextColor3 = darkenColor(book.accentColor, 0.55)
	categoryLabel.TextScaled = true
	categoryLabel.Parent = topBand

	local titleLabel = Instance.new("TextLabel")
	titleLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	titleLabel.Position = UDim2.fromScale(0.5, 0.52)
	titleLabel.Size = UDim2.fromScale(0.78, 0.44)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.Text = book.title
	titleLabel.TextColor3 = Color3.fromRGB(255, 252, 242)
	titleLabel.TextWrapped = true
	titleLabel.TextScaled = true
	titleLabel.Parent = frame

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MinTextSize = 8
	titleConstraint.MaxTextSize = 20
	titleConstraint.Parent = titleLabel

	local authorLabel = Instance.new("TextLabel")
	authorLabel.AnchorPoint = Vector2.new(0.5, 1)
	authorLabel.Position = UDim2.fromScale(0.5, 0.90)
	authorLabel.Size = UDim2.fromScale(0.78, 0.12)
	authorLabel.BackgroundTransparency = 1
	authorLabel.Font = Enum.Font.GothamMedium
	authorLabel.Text = book.author
	authorLabel.TextColor3 = Color3.fromRGB(246, 236, 206)
	authorLabel.TextScaled = true
	authorLabel.Parent = frame
end

function LibraryService.giveBookTool(player: Player, bookId: string): Tool?
	loadBooksMetadata()
	local book = booksById[bookId]
	if not book then
		return nil
	end

	removeExistingLibraryTools(player)

	local tool = Instance.new("Tool")
	tool.Name = "BookTool"
	tool.ToolTip = book.title
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(-0.22, -0.34, 0.08)
		* CFrame.Angles(math.rad(-18), math.rad(14), math.rad(5))
	tool:SetAttribute("IsLibraryBook", true)
	tool:SetAttribute("BookId", book.id)
	tool:SetAttribute("BookTitle", book.title)

	local ivoryPageColor = Color3.fromRGB(246, 239, 222)
	local spineColor = darkenColor(book.accentColor, 0.72)
	local goldTrimColor = Color3.fromRGB(218, 182, 92)
	local ribbonColor = Color3.fromRGB(168, 42, 42)

	-- Handle is the cream page block inside the hardcover shell
	local handle = makeBookPart(
		tool,
		"Handle",
		Vector3.new(0.86, 1.16, 0.17),
		ivoryPageColor,
		Enum.Material.SmoothPlastic
	)

	-- Subtle horizontal fore-edge page line accent
	local frontCover = makeBookPart(
		tool,
		"FrontCover",
		Vector3.new(0.92, 1.22, 0.032),
		book.accentColor,
		Enum.Material.SmoothPlastic
	)
	weldToHandle(handle, frontCover, CFrame.new(0, 0, -0.10))
	attachCoverSurfaceGui(frontCover, Enum.NormalId.Front, book)

	local backCover = makeBookPart(
		tool,
		"BackCover",
		Vector3.new(0.92, 1.22, 0.032),
		book.accentColor,
		Enum.Material.SmoothPlastic
	)
	weldToHandle(handle, backCover, CFrame.new(0, 0, 0.10))

	local spine = makeBookPart(
		tool,
		"Spine",
		Vector3.new(0.056, 1.22, 0.232),
		spineColor,
		Enum.Material.SmoothPlastic
	)
	weldToHandle(handle, spine, CFrame.new(-0.448, 0, 0))

	local spineBandTop = makeBookPart(
		tool,
		"SpineBandTop",
		Vector3.new(0.062, 0.038, 0.238),
		goldTrimColor,
		Enum.Material.Metal
	)
	weldToHandle(handle, spineBandTop, CFrame.new(-0.448, 0.42, 0))

	local spineBandBot = makeBookPart(
		tool,
		"SpineBandBot",
		Vector3.new(0.062, 0.038, 0.238),
		goldTrimColor,
		Enum.Material.Metal
	)
	weldToHandle(handle, spineBandBot, CFrame.new(-0.448, -0.42, 0))

	local bookmarkRibbon = makeBookPart(
		tool,
		"BookmarkRibbon",
		Vector3.new(0.05, 0.16, 0.018),
		ribbonColor,
		Enum.Material.Fabric
	)
	weldToHandle(handle, bookmarkRibbon, CFrame.new(0.08, -0.62, -0.02))

	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		tool.Parent = backpack
	else
		tool.Parent = player.Character
	end

	local character = player.Character
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			pcall(function()
				humanoid:EquipTool(tool)
			end)
		end
	end

	return tool
end

local function wireSitPrompt(prompt: Instance)
	if wiredPrompts[prompt] then
		return
	end
	if not prompt:IsA("ProximityPrompt") or prompt.Name ~= "SitReadPrompt" then
		return
	end
	local seat = prompt.Parent
	if not seat or not seat:IsA("Seat") then
		return
	end

	wiredPrompts[prompt] = true
	prompt.Triggered:Connect(function(player: Player)
		local character = player.Character
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		if seat.Occupant == nil then
			seat:Sit(humanoid)
		end
	end)
end

local function wireLibrarySeats(root: Instance)
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == "SitReadPrompt" then
			wireSitPrompt(desc)
		end
	end
	root.DescendantAdded:Connect(function(desc: Instance)
		if desc:IsA("ProximityPrompt") and desc.Name == "SitReadPrompt" then
			wireSitPrompt(desc)
		end
	end)
end

function LibraryService.init(remotesArg: any?, mapRoot: Instance?)
	if initialized then
		return
	end
	initialized = true

	loadBooksMetadata()

	local folder = ensureRemotesFolder(remotesArg)
	local pickupBookEvent = resolveRemoteEvent(folder, REMOTE_NAMES.PickupBook)
	local markBookReadEvent = resolveRemoteEvent(folder, REMOTE_NAMES.MarkBookRead)
	local toggleBookmarkEvent = resolveRemoteEvent(folder, REMOTE_NAMES.ToggleBookmark)
	local getLibraryStateFn = resolveRemoteFunction(folder, REMOTE_NAMES.GetLibraryState)
	local signGuestbookFn = resolveRemoteFunction(folder, REMOTE_NAMES.SignGuestbook)

	pickupBookEvent.OnServerEvent:Connect(function(player: Player, bookId: any)
		if type(bookId) ~= "string" or bookId == "" or #bookId > 64 then
			return
		end
		local state = getOrCreateState(player)
		if not isAllowed(state, REMOTE_NAMES.PickupBook) then
			return
		end
		loadBooksMetadata()
		if not booksById[bookId] then
			return
		end

		state.borrowedBookId = bookId
		LibraryService.giveBookTool(player, bookId)
		refreshGuestbookSnapshot(player)
	end)

	markBookReadEvent.OnServerEvent:Connect(function(player: Player, bookId: any)
		if type(bookId) ~= "string" or bookId == "" or #bookId > 64 then
			return
		end
		local state = getOrCreateState(player)
		if not isAllowed(state, REMOTE_NAMES.MarkBookRead) then
			return
		end
		loadBooksMetadata()
		local book = booksById[bookId]
		if not book then
			return
		end

		local wasRead = state.booksRead[bookId] == true
		state.booksRead[bookId] = true
		refreshGuestbookSnapshot(player)
		if not wasRead then
			recordQuestEvent(player.UserId, "book_read", sanitizeTopic(book.category), 1)
			recordClubPoints(player.UserId, CLUB_POINTS_LIBRARY_READ, "library_read")
		end
	end)

	toggleBookmarkEvent.OnServerEvent:Connect(function(player: Player, bookId: any, pageIndex: any)
		if type(bookId) ~= "string" or bookId == "" or #bookId > 64 then
			return
		end
		if type(pageIndex) ~= "number" or pageIndex ~= pageIndex then
			return
		end
		local state = getOrCreateState(player)
		if not isAllowed(state, REMOTE_NAMES.ToggleBookmark) then
			return
		end
		loadBooksMetadata()
		local book = booksById[bookId]
		if not book then
			return
		end

		local clampedPage = math.clamp(math.floor(pageIndex), 1, math.max(1, book.pageCount))
		if state.bookmarks[bookId] == clampedPage then
			state.bookmarks[bookId] = nil
		else
			state.bookmarks[bookId] = clampedPage
		end
	end)

	getLibraryStateFn.OnServerInvoke = function(player: Player): LibraryStatePayload
		local state = getOrCreateState(player)
		if not isAllowed(state, REMOTE_NAMES.GetLibraryState) then
			return buildLibraryStatePayload(player)
		end
		return buildLibraryStatePayload(player)
	end

	signGuestbookFn.OnServerInvoke = function(player: Player): LibraryStatePayload
		local state = getOrCreateState(player)
		if not isAllowed(state, REMOTE_NAMES.SignGuestbook) then
			return buildLibraryStatePayload(player)
		end

		loadBooksMetadata()
		local entry: GuestEntry = {
			userId = player.UserId,
			name = player.DisplayName,
			readCount = countReadBooks(state.booksRead),
			borrowedTitle = getBorrowedTitle(state.borrowedBookId),
		}

		if not guestSignedByUserId[player.UserId] then
			guestSignedByUserId[player.UserId] = true
			guestCount += 1
		end

		-- Move this visitor to the top of recentGuests without duplicating their row
		for idx = #recentGuests, 1, -1 do
			if recentGuests[idx].userId == player.UserId then
				table.remove(recentGuests, idx)
			end
		end
		table.insert(recentGuests, 1, entry)
		while #recentGuests > MAX_RECENT_GUESTS do
			table.remove(recentGuests)
		end

		return buildLibraryStatePayload(player)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		playerStates[player.UserId] = nil
	end)

	wireLibrarySeats(mapRoot or workspace)
end

local function wireDeskPrompt(prompt: Instance)
	if wiredPrompts[prompt] then
		return
	end
	if not prompt:IsA("ProximityPrompt") or prompt.Name ~= DESK_PROMPT_NAME then
		return
	end

	wiredPrompts[prompt] = true
	prompt.Triggered:Connect(function(player: Player)
		LibraryService.borrowOrRead(player, nil)
	end)
end

function LibraryService.borrowOrRead(player: Player, bookTopic: any): Types.ActivityRewardResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local tip = pickReadingTip(bookTopic)
	local economy = getEconomyService()
	if economy == nil then
		return {
			ok = false,
			message = "Layanan ekonomi belum tersedia.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local ok, rawResult = pcall(
		economy.awardActivity,
		player.UserId,
		ACTIVITY_ID,
		REWARD_COINS,
		REWARD_STARS,
		REWARD_COOLDOWN_SECONDS
	)
	if not ok or type(rawResult) ~= "table" then
		warn(string.format("[LibraryService] awardActivity failed: %s", tostring(rawResult)))
		return {
			ok = false,
			message = "Gagal mencatat aktivitas perpustakaan.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local rewardResult = rawResult :: Types.ActivityRewardResult
	if rewardResult.ok then
		local report = getReportService()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			pcall(report.recordSchoolActivityBadge, player.UserId, BADGE_ID)
		end
		recordQuestEvent(player.UserId, "book_read", sanitizeTopic(bookTopic), 1)

		return {
			ok = true,
			message = string.format(
				"%s (+%d Koin, +%d Bintang Disiplin)",
				tip,
				rewardResult.coinsAdded,
				rewardResult.starsAdded
			),
			coinsAdded = rewardResult.coinsAdded,
			starsAdded = rewardResult.starsAdded,
			totalCoins = rewardResult.totalCoins,
			totalStars = rewardResult.totalStars,
		}
	end

	return rewardResult
end

function LibraryService.start(mapRoot: Folder?)
	if typeof(mapRoot) ~= "Instance" then
		return
	end

	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == DESK_PROMPT_NAME then
			wireDeskPrompt(desc)
		end
	end

	if not wiredDeskRoots[mapRoot] then
		wiredDeskRoots[mapRoot] = true
		mapRoot.DescendantAdded:Connect(function(desc: Instance)
			if desc:IsA("ProximityPrompt") and desc.Name == DESK_PROMPT_NAME then
				wireDeskPrompt(desc)
			end
		end)
	end
end

return LibraryService
