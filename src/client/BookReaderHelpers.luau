--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))

export type BookPage = {
	title: string,
	content: string,
}

export type BookEntry = {
	id: string,
	title: string,
	author: string,
	gradeRange: string,
	category: string,
	shelfCategory: string,
	illustration: string,
	coverKey: string,
	coverColor: Color3,
	pages: { BookPage },
}

export type GuestbookEntry = {
	name: string,
	timeLabel: string,
	note: string,
}

local WHITE = Color3.fromRGB(255, 255, 255)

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

local KNOWN_ILLUSTRATIONS: { [string]: boolean } = {
	math = true,
	geometry = true,
	science = true,
	biology = true,
	flag = true,
	temple = true,
	ocean = true,
	lake = true,
	space = true,
	tata_surya = true,
	rain = true,
	food = true,
	batik = true,
	music = true,
	sport = true,
	crescent = true,
	camp = true,
	forest = true,
	tree = true,
	nature = true,
	english = true,
	animal = true,
	reading = true,
	school = true,
	hero = true,
	default = true,
}

local function darkenColor(color: Color3, factor: number): Color3
	return Color3.new(
		math.clamp(color.R * factor, 0, 1),
		math.clamp(color.G * factor, 0, 1),
		math.clamp(color.B * factor, 0, 1)
	)
end

local function lightenColor(color: Color3, amount: number): Color3
	return Color3.new(
		math.clamp(color.R + (1 - color.R) * amount, 0, 1),
		math.clamp(color.G + (1 - color.G) * amount, 0, 1),
		math.clamp(color.B + (1 - color.B) * amount, 0, 1)
	)
end

local function addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

local function addRoundCorner(parent: GuiObject): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
	return corner
end

local function addStroke(
	parent: GuiObject,
	color: Color3,
	thickness: number?,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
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

local function addGradient(
	parent: GuiObject,
	topColor: Color3,
	bottomColor: Color3,
	rotation: number?
): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topColor),
		ColorSequenceKeypoint.new(1, bottomColor),
	})
	grad.Rotation = rotation or 90
	grad.Parent = parent
	return grad
end

local function addShape(
	parent: Instance,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	zIndex: number,
	rotation: number?,
	transparency: number?,
	anchor: Vector2?
): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = anchor or Vector2.new(0.5, 0.5)
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Rotation = rotation or 0
	f.ZIndex = zIndex
	f.Parent = parent
	return f
end

local function addCircle(
	parent: Instance,
	pos: UDim2,
	size: UDim2,
	color: Color3,
	zIndex: number,
	transparency: number?
): Frame
	local c = addShape(parent, pos, size, color, zIndex, 0, transparency, Vector2.new(0.5, 0.5))
	addRoundCorner(c)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = c
	return c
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

local function clearChildren(container: GuiObject)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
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
			key == "pelajaran"
			or string.find(key, "pelajaran")
			or string.find(key, "matematika")
			or string.find(key, "bahasa indonesia")
			or string.find(key, "b%. indonesia")
			or string.find(key, "pancasila")
			or string.find(key, "ppkn")
			or string.find(key, "pkn")
			or string.find(key, "pai")
			or string.find(key, "agama")
			or string.find(key, "sbdp")
			or string.find(key, "seni")
			or string.find(key, "pjok")
			or string.find(key, "olahraga")
			or string.find(key, "modul")
			or string.find(key, "materi")
		then
			return "pelajaran"
		end
		if key == "bahasa_jawa" or string.find(key, "jawa") or string.find(key, "b%. jawa") then
			return "bahasa_jawa"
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
			key == "sains"
			or string.find(key, "sains")
			or string.find(key, "kesehatan")
			or string.find(key, "ipas")
			or string.find(key, "ipa")
		then
			return "sains"
		end
		if key == "sejarah_budaya" or string.find(key, "sejarah") or string.find(key, "budaya") then
			return "sejarah_budaya"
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
	end

	return "fiksi"
end

local function resolveIllustrationKey(book: BookEntry): string
	local explicit = string.lower(string.gsub(book.illustration, "^%s*(.-)%s*$", "%1"))
	if explicit ~= "" then
		if explicit == "tata_surya" then
			return "space"
		elseif explicit == "tree" or explicit == "nature" then
			return "forest"
		elseif explicit == "school" then
			return "reading"
		elseif KNOWN_ILLUSTRATIONS[explicit] then
			return explicit
		end
	end

	local haystack = string.lower(
		table.concat(
			{ book.illustration, book.id, book.title, book.category, book.shelfCategory },
			" "
		)
	)

	local function has(pattern: string): boolean
		return string.find(haystack, pattern) ~= nil
	end

	if has("pecahan") or has("geometri") or has("bangun") or has("sudut") or has("segitiga") then
		return "geometry"
	end
	if
		has("matematika")
		or has("math")
		or has("hitung")
		or has("perkalian")
		or has("pembagian")
		or has("bilangan")
		or has("pengukuran")
		or has("uang")
	then
		return "math"
	end
	if
		has("tata_surya")
		or has("tata surya")
		or has("planet")
		or has("space")
		or has("bintang")
		or has("angkasa")
	then
		return "space"
	end
	if has("hujan") or has("rain") or has("cuaca") or has("awan") or has("siklus air") then
		return "rain"
	end
	if
		has("gizi")
		or has("makan")
		or has("nutrisi")
		or has("kesehatan")
		or has("sehat")
		or has("food")
	then
		return "food"
	end
	if
		has("biologi")
		or has("biology")
		or has("fotosintesis")
		or has("organ")
		or has("ekosistem")
		or has("tumbuhan")
		or has("daun")
		or has("rantai makanan")
	then
		return "biology"
	end
	if
		has("sains")
		or has("science")
		or has("energi")
		or has("listrik")
		or has("magnet")
		or has("cahaya")
		or has("bunyi")
		or has("gaya")
		or has("ipas")
		or has("ipa")
	then
		return "science"
	end
	if
		has("pancasila")
		or has("ppkn")
		or has("pkn")
		or has("bendera")
		or has("flag")
		or has("merdeka")
		or has("garuda")
		or has("proklamasi")
		or has("nkri")
		or has("hak")
	then
		return "flag"
	end
	if
		has("diponegoro")
		or has("pahlawan")
		or has("hero")
		or has("kartini")
		or has("soedirman")
		or has("ki hajar")
		or has("pemuda")
	then
		return "hero"
	end
	if
		has("candi")
		or has("prambanan")
		or has("borobudur")
		or has("temple")
		or has("kerajaan")
		or has("majapahit")
		or has("mataram")
		or has("sejarah")
	then
		return "temple"
	end
	if
		has("batik")
		or has("kawung")
		or has("parang")
		or has("wayang")
		or has("budaya")
		or has("tradisi")
	then
		return "batik"
	end
	if
		has("gamelan")
		or has("musik")
		or has("music")
		or has("sbdp")
		or has("lagu")
		or has("seni")
		or has("angklung")
		or has("nada")
	then
		return "music"
	end
	if
		has("pjok")
		or has("olahraga")
		or has("sport")
		or has("bola")
		or has("lari")
		or has("senam")
		or has("renang")
	then
		return "sport"
	end
	if
		has("pai")
		or has("agama")
		or has("islam")
		or has("akhlak")
		or has("crescent")
		or has("salat")
		or has("ramadan")
		or has("doa")
		or has("nabi")
		or has("puasa")
		or has("masjid")
	then
		return "crescent"
	end
	if has("rawa_pening") or has("rawa") or has("danau") or has("telaga") or has("lake") then
		return "lake"
	end
	if
		has("parangtritis")
		or has("pantai")
		or has("laut")
		or has("ocean")
		or has("ombak")
		or has("ikan")
		or has("lumba")
		or has("samudra")
	then
		return "ocean"
	end
	if
		has("kemah")
		or has("camp")
		or has("pramuka")
		or has("tenda")
		or has("api unggun")
		or has("gunung")
	then
		return "camp"
	end
	if
		has("kancil")
		or has("buaya")
		or has("animal")
		or has("hewan")
		or has("fabel")
		or has("satwa")
		or has("burung")
		or has("kelinci")
		or has("gajah")
		or has("komodo")
		or has("semut")
		or has("lebah")
	then
		return "animal"
	end
	if
		has("mangga")
		or has("sawah")
		or has("rara")
		or has("hutan")
		or has("pohon")
		or has("forest")
		or has("tree")
		or has("alam")
		or has("desa")
		or has("taman")
	then
		return "forest"
	end
	if
		has("unggah")
		or has("kamus")
		or has("kelas")
		or has("sekolah")
		or has("reading")
		or has("school")
		or has("baca")
		or has("tulis")
		or has("bahasa")
		or has("puisi")
		or has("pantun")
		or has("aksara")
		or has("perpustakaan")
		or has("cerpen")
	then
		return "reading"
	end

	return "default"
end

local function buildProceduralCoverArt(
	parent: GuiObject,
	book: BookEntry,
	baseZ: number,
	isMini: boolean?
): ()
	local theme = resolveIllustrationKey(book)
	local art = Instance.new("Frame")
	art.Name = "ProceduralArt_" .. theme
	art.Size = UDim2.fromScale(1, 1)
	art.BorderSizePixel = 0
	art.ClipsDescendants = true
	art.ZIndex = baseZ
	art.Parent = parent

	-- Center stage offset shifts art slightly up on full portrait covers so bottom title breathes
	local cy = if isMini then 0.50 else 0.43
	local s = if isMini then 1.05 else 1.0

	if theme == "math" then
		addGradient(art, Color3.fromRGB(37, 99, 235), Color3.fromRGB(15, 118, 110), 135)
		-- Decorative ruler bar at bottom of illustration band
		local ruler = addShape(
			art,
			UDim2.fromScale(0.54, cy + 0.19),
			UDim2.fromScale(0.76, 0.08),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1,
			-6
		)
		addCorner(ruler, if isMini then 2 else 4)
		for i = 1, 7 do
			addShape(
				ruler,
				UDim2.fromScale(i * 0.125, 0.2),
				UDim2.fromScale(0.025, if i % 2 == 0 then 0.45 else 0.28),
				Color3.fromRGB(146, 64, 14),
				baseZ + 2,
				0,
				0.2
			)
		end
		-- 4 colorful operator cards
		local tiles = {
			{ x = 0.36, y = cy - 0.08, rot = -10, col = Color3.fromRGB(244, 63, 94), sym = "+" },
			{ x = 0.67, y = cy - 0.09, rot = 9, col = Color3.fromRGB(245, 158, 11), sym = "×" },
			{ x = 0.39, y = cy + 0.08, rot = 7, col = Color3.fromRGB(16, 185, 129), sym = "−" },
			{ x = 0.69, y = cy + 0.06, rot = -8, col = Color3.fromRGB(139, 92, 246), sym = "÷" },
		}
		for _, t in ipairs(tiles) do
			local card = addShape(
				art,
				UDim2.fromScale(t.x, t.y),
				UDim2.fromScale(0.24 * s, 0.16 * s),
				t.col,
				baseZ + 2,
				t.rot
			)
			addCorner(card, if isMini then 3 else 7)
			addStroke(card, WHITE, if isMini then 1 else 1.5, 0.25)
			local lbl = makeLabel(
				card,
				t.sym,
				if isMini then 9 else 22,
				WHITE,
				Enum.Font.GothamBlack,
				Enum.TextXAlignment.Center
			)
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.ZIndex = baseZ + 3
		end
	elseif theme == "geometry" then
		addGradient(art, Color3.fromRGB(234, 88, 12), Color3.fromRGB(217, 119, 6), 140)
		addCircle(
			art,
			UDim2.fromScale(0.28, cy - 0.12),
			UDim2.fromScale(0.45, 0.3),
			WHITE,
			baseZ + 1,
			0.85
		)
		-- Pie fraction disk
		local pie = addCircle(
			art,
			UDim2.fromScale(0.38, cy - 0.02),
			UDim2.fromScale(0.40 * s, 0.40 * s),
			Color3.fromRGB(254, 243, 199),
			baseZ + 2
		)
		addStroke(pie, WHITE, if isMini then 1 else 2, 0.1)
		local sliceDot = addCircle(
			pie,
			UDim2.fromScale(0.68, 0.32),
			UDim2.fromScale(0.36, 0.36),
			Color3.fromRGB(14, 165, 233),
			baseZ + 3
		)
		addStroke(sliceDot, Color3.fromRGB(3, 105, 161), 1, 0.35)
		addShape(
			pie,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.94, 0.045),
			Color3.fromRGB(120, 53, 15),
			baseZ + 4
		)
		addShape(
			pie,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.045, 0.94),
			Color3.fromRGB(120, 53, 15),
			baseZ + 4
		)
		-- Diamond & triangle
		local diam = addShape(
			art,
			UDim2.fromScale(0.72, cy + 0.07),
			UDim2.fromScale(0.26 * s, 0.19 * s),
			Color3.fromRGB(16, 185, 129),
			baseZ + 3,
			45
		)
		addCorner(diam, if isMini then 2 else 4)
		addStroke(diam, WHITE, if isMini then 1 else 1.5, 0.2)
		local tri = addShape(
			art,
			UDim2.fromScale(0.70, cy - 0.12),
			UDim2.fromScale(0.24 * s, 0.16 * s),
			Color3.fromRGB(253, 224, 71),
			baseZ + 2,
			12
		)
		addCorner(tri, if isMini then 2 else 5)
		addStroke(tri, WHITE, 1, 0.25)
	elseif theme == "science" then
		addGradient(art, Color3.fromRGB(30, 58, 138), Color3.fromRGB(14, 116, 144), 145)
		-- Soft glow halo behind bulb
		addCircle(
			art,
			UDim2.fromScale(0.46, cy - 0.03),
			UDim2.fromScale(0.56, 0.56),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1,
			0.78
		)
		-- Radiating light rays
		for _, angle in ipairs({ -55, -20, 20, 55, 90 }) do
			local ray = addShape(
				art,
				UDim2.fromScale(0.46, cy - 0.03),
				UDim2.fromScale(0.035, 0.42),
				Color3.fromRGB(254, 240, 138),
				baseZ + 1,
				angle,
				0.35
			)
			addRoundCorner(ray)
		end
		-- Bulb glass
		local bulb = addCircle(
			art,
			UDim2.fromScale(0.46, cy - 0.05),
			UDim2.fromScale(0.32 * s, 0.32 * s),
			Color3.fromRGB(253, 224, 71),
			baseZ + 2
		)
		addStroke(bulb, WHITE, if isMini then 1 else 2, 0.15)
		addCircle(
			bulb,
			UDim2.fromScale(0.35, 0.32),
			UDim2.fromScale(0.24, 0.24),
			WHITE,
			baseZ + 3,
			0.35
		)
		-- Bulb base
		local base = addShape(
			art,
			UDim2.fromScale(0.46, cy + 0.11),
			UDim2.fromScale(0.16, 0.08),
			Color3.fromRGB(203, 213, 225),
			baseZ + 3
		)
		addCorner(base, if isMini then 1 else 3)
		-- Mini magnet on right
		local mag = addShape(
			art,
			UDim2.fromScale(0.76, cy + 0.08),
			UDim2.fromScale(0.18, 0.15),
			Color3.fromRGB(239, 68, 68),
			baseZ + 3,
			-18
		)
		addCorner(mag, if isMini then 3 else 7)
		addShape(
			mag,
			UDim2.fromScale(0.5, 0.3),
			UDim2.fromScale(0.42, 0.65),
			Color3.fromRGB(14, 116, 144),
			baseZ + 4
		)
		addShape(
			mag,
			UDim2.fromScale(0.22, 0.14),
			UDim2.fromScale(0.28, 0.22),
			Color3.fromRGB(226, 232, 240),
			baseZ + 5
		)
		addShape(
			mag,
			UDim2.fromScale(0.78, 0.14),
			UDim2.fromScale(0.28, 0.22),
			Color3.fromRGB(226, 232, 240),
			baseZ + 5
		)
	elseif theme == "biology" then
		addGradient(art, Color3.fromRGB(56, 189, 248), Color3.fromRGB(22, 163, 74), 160)
		addCircle(
			art,
			UDim2.fromScale(0.76, cy - 0.16),
			UDim2.fromScale(0.24, 0.24),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1
		)
		-- Layered green leaves
		local l1 = addShape(
			art,
			UDim2.fromScale(0.36, cy + 0.04),
			UDim2.fromScale(0.34, 0.15),
			Color3.fromRGB(21, 128, 61),
			baseZ + 2,
			-34
		)
		addRoundCorner(l1)
		local l2 = addShape(
			art,
			UDim2.fromScale(0.64, cy + 0.05),
			UDim2.fromScale(0.34, 0.15),
			Color3.fromRGB(34, 197, 94),
			baseZ + 2,
			32
		)
		addRoundCorner(l2)
		local stem = addShape(
			art,
			UDim2.fromScale(0.5, cy + 0.08),
			UDim2.fromScale(0.04, 0.26),
			Color3.fromRGB(22, 101, 52),
			baseZ + 2
		)
		addRoundCorner(stem)
		-- Cheerful coral heart badge
		local heartCol = Color3.fromRGB(244, 63, 94)
		addCircle(
			art,
			UDim2.fromScale(0.45, cy - 0.08),
			UDim2.fromScale(0.18, 0.18),
			heartCol,
			baseZ + 3
		)
		addCircle(
			art,
			UDim2.fromScale(0.57, cy - 0.08),
			UDim2.fromScale(0.18, 0.18),
			heartCol,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.51, cy - 0.03),
			UDim2.fromScale(0.18, 0.12),
			heartCol,
			baseZ + 3,
			45
		)
	elseif theme == "flag" then
		addGradient(art, Color3.fromRGB(56, 189, 248), Color3.fromRGB(29, 78, 216), 170)
		addCircle(
			art,
			UDim2.fromScale(0.54, cy + 0.18),
			UDim2.fromScale(0.75, 0.75),
			Color3.fromRGB(254, 240, 138),
			baseZ + 1,
			0.75
		)
		-- Gold pole
		local pole = addShape(
			art,
			UDim2.fromScale(0.28, cy + 0.03),
			UDim2.fromScale(0.04, 0.48),
			Color3.fromRGB(251, 191, 36),
			baseZ + 2
		)
		addRoundCorner(pole)
		addCircle(
			art,
			UDim2.fromScale(0.28, cy - 0.21),
			UDim2.fromScale(0.09, 0.09),
			Color3.fromRGB(253, 224, 71),
			baseZ + 3
		)
		-- Merah Putih banner
		local redBand = addShape(
			art,
			UDim2.fromScale(0.55, cy - 0.10),
			UDim2.fromScale(0.50, 0.13),
			Color3.fromRGB(220, 38, 38),
			baseZ + 3,
			-4
		)
		addCorner(redBand, if isMini then 1 else 3)
		local whiteBand = addShape(
			art,
			UDim2.fromScale(0.55, cy + 0.02),
			UDim2.fromScale(0.50, 0.13),
			WHITE,
			baseZ + 3,
			-4
		)
		addCorner(whiteBand, if isMini then 1 else 3)
		-- Gold star diamond crest
		local star = addShape(
			art,
			UDim2.fromScale(0.76, cy - 0.16),
			UDim2.fromScale(0.14, 0.095),
			Color3.fromRGB(253, 224, 71),
			baseZ + 4,
			45
		)
		addCorner(star, 2)
		addStroke(star, Color3.fromRGB(180, 83, 9), 1, 0.3)
	elseif theme == "temple" then
		addGradient(art, Color3.fromRGB(245, 158, 11), Color3.fromRGB(124, 45, 18), 180)
		addCircle(
			art,
			UDim2.fromScale(0.54, cy - 0.04),
			UDim2.fromScale(0.46, 0.46),
			Color3.fromRGB(254, 240, 138),
			baseZ + 1,
			0.25
		)
		-- Rolling hills
		local hill = addCircle(
			art,
			UDim2.fromScale(0.5, cy + 0.44),
			UDim2.fromScale(1.1, 0.7),
			Color3.fromRGB(87, 42, 26),
			baseZ + 2
		)
		hill.ZIndex = baseZ + 2
		-- Tiered Prambanan silhouette
		local stone = Color3.fromRGB(58, 34, 28)
		addShape(
			art,
			UDim2.fromScale(0.52, cy + 0.15),
			UDim2.fromScale(0.68, 0.06),
			stone,
			baseZ + 3
		)
		-- Left spire
		addShape(
			art,
			UDim2.fromScale(0.32, cy + 0.06),
			UDim2.fromScale(0.14, 0.14),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.32, cy - 0.04),
			UDim2.fromScale(0.08, 0.08),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.32, cy - 0.10),
			UDim2.fromScale(0.035, 0.08),
			stone,
			baseZ + 3
		)
		-- Center tall spire
		addShape(
			art,
			UDim2.fromScale(0.52, cy + 0.04),
			UDim2.fromScale(0.20, 0.20),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.52, cy - 0.08),
			UDim2.fromScale(0.13, 0.10),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.52, cy - 0.15),
			UDim2.fromScale(0.075, 0.09),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.52, cy - 0.21),
			UDim2.fromScale(0.035, 0.08),
			stone,
			baseZ + 3
		)
		-- Right spire
		addShape(
			art,
			UDim2.fromScale(0.72, cy + 0.06),
			UDim2.fromScale(0.14, 0.14),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.72, cy - 0.04),
			UDim2.fromScale(0.08, 0.08),
			stone,
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.72, cy - 0.10),
			UDim2.fromScale(0.035, 0.08),
			stone,
			baseZ + 3
		)
	elseif theme == "ocean" then
		addGradient(art, Color3.fromRGB(56, 189, 248), Color3.fromRGB(3, 105, 161), 175)
		addCircle(
			art,
			UDim2.fromScale(0.74, cy - 0.16),
			UDim2.fromScale(0.24, 0.24),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1
		)
		-- Jumping teal/white dolphin/fish
		local fish = addShape(
			art,
			UDim2.fromScale(0.50, cy - 0.04),
			UDim2.fromScale(0.32, 0.11),
			Color3.fromRGB(224, 242, 254),
			baseZ + 2,
			-22
		)
		addRoundCorner(fish)
		local tail = addShape(
			art,
			UDim2.fromScale(0.35, cy + 0.03),
			UDim2.fromScale(0.11, 0.09),
			Color3.fromRGB(186, 230, 253),
			baseZ + 2,
			40
		)
		addCorner(tail, 2)
		-- Layered ocean waves
		addShape(
			art,
			UDim2.fromScale(0.5, cy + 0.14),
			UDim2.fromScale(1.1, 0.16),
			Color3.fromRGB(14, 165, 233),
			baseZ + 3
		)
		for i = 0, 3 do
			addCircle(
				art,
				UDim2.fromScale(0.15 + i * 0.26, cy + 0.08),
				UDim2.fromScale(0.34, 0.34),
				Color3.fromRGB(224, 242, 254),
				baseZ + 2,
				0.2
			)
			addCircle(
				art,
				UDim2.fromScale(0.15 + i * 0.26, cy + 0.11),
				UDim2.fromScale(0.34, 0.34),
				Color3.fromRGB(2, 132, 199),
				baseZ + 3
			)
		end
		addShape(
			art,
			UDim2.fromScale(0.5, cy + 0.26),
			UDim2.fromScale(1.1, 0.22),
			Color3.fromRGB(7, 89, 133),
			baseZ + 4
		)
	elseif theme == "lake" then
		addGradient(art, Color3.fromRGB(45, 212, 191), Color3.fromRGB(15, 118, 110), 175)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy - 0.10),
			UDim2.fromScale(0.30, 0.30),
			Color3.fromRGB(254, 249, 195),
			baseZ + 1,
			0.2
		)
		-- Twin misty hills
		addCircle(
			art,
			UDim2.fromScale(0.28, cy + 0.18),
			UDim2.fromScale(0.68, 0.68),
			Color3.fromRGB(17, 94, 89),
			baseZ + 2
		)
		addCircle(
			art,
			UDim2.fromScale(0.76, cy + 0.20),
			UDim2.fromScale(0.70, 0.70),
			Color3.fromRGB(19, 78, 74),
			baseZ + 2
		)
		-- Lake surface
		addShape(
			art,
			UDim2.fromScale(0.5, cy + 0.22),
			UDim2.fromScale(1.1, 0.28),
			Color3.fromRGB(13, 148, 136),
			baseZ + 3
		)
		-- Lotus lily pad + pink bloom
		local pad = addShape(
			art,
			UDim2.fromScale(0.54, cy + 0.14),
			UDim2.fromScale(0.34, 0.08),
			Color3.fromRGB(34, 197, 94),
			baseZ + 4
		)
		addRoundCorner(pad)
		addCircle(
			art,
			UDim2.fromScale(0.49, cy + 0.09),
			UDim2.fromScale(0.11, 0.11),
			Color3.fromRGB(249, 168, 212),
			baseZ + 5
		)
		addCircle(
			art,
			UDim2.fromScale(0.59, cy + 0.09),
			UDim2.fromScale(0.11, 0.11),
			Color3.fromRGB(249, 168, 212),
			baseZ + 5
		)
		addCircle(
			art,
			UDim2.fromScale(0.54, cy + 0.06),
			UDim2.fromScale(0.13, 0.13),
			Color3.fromRGB(253, 224, 241),
			baseZ + 6
		)
	elseif theme == "space" then
		addGradient(art, Color3.fromRGB(15, 23, 42), Color3.fromRGB(67, 56, 202), 145)
		-- Stars
		local stars = {
			{ 0.22, cy - 0.18, 0.05 },
			{ 0.78, cy - 0.16, 0.06 },
			{ 0.36, cy - 0.12, 0.035 },
			{ 0.82, cy + 0.06, 0.045 },
			{ 0.24, cy + 0.10, 0.04 },
			{ 0.62, cy - 0.20, 0.035 },
		}
		for _, st in ipairs(stars) do
			addCircle(
				art,
				UDim2.fromScale(st[1], st[2]),
				UDim2.fromScale(st[3], st[3]),
				Color3.fromRGB(254, 249, 195),
				baseZ + 1
			)
		end
		-- Ringed planet
		local ring = addShape(
			art,
			UDim2.fromScale(0.52, cy + 0.01),
			UDim2.fromScale(0.68, 0.12),
			Color3.fromRGB(253, 230, 138),
			baseZ + 2,
			-18,
			0.2
		)
		addRoundCorner(ring)
		addStroke(ring, Color3.fromRGB(245, 158, 11), if isMini then 1 else 2, 0.3)
		local planet = addCircle(
			art,
			UDim2.fromScale(0.52, cy + 0.01),
			UDim2.fromScale(0.36 * s, 0.36 * s),
			Color3.fromRGB(249, 115, 22),
			baseZ + 3
		)
		addGradient(planet, Color3.fromRGB(251, 191, 36), Color3.fromRGB(194, 65, 12), 130)
		addShape(
			planet,
			UDim2.fromScale(0.5, 0.42),
			UDim2.fromScale(0.95, 0.14),
			Color3.fromRGB(254, 243, 199),
			baseZ + 4,
			-12,
			0.55
		)
		-- Small moon
		addCircle(
			art,
			UDim2.fromScale(0.80, cy - 0.11),
			UDim2.fromScale(0.11, 0.11),
			Color3.fromRGB(226, 232, 240),
			baseZ + 2
		)
	elseif theme == "rain" then
		addGradient(art, Color3.fromRGB(29, 78, 216), Color3.fromRGB(96, 165, 250), 175)
		-- Peeking sun
		addCircle(
			art,
			UDim2.fromScale(0.68, cy - 0.12),
			UDim2.fromScale(0.24, 0.24),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1
		)
		-- Fluffy layered cloud
		local cCol = Color3.fromRGB(241, 245, 249)
		addCircle(
			art,
			UDim2.fromScale(0.36, cy - 0.04),
			UDim2.fromScale(0.26, 0.26),
			cCol,
			baseZ + 2
		)
		addCircle(
			art,
			UDim2.fromScale(0.54, cy - 0.09),
			UDim2.fromScale(0.32, 0.32),
			cCol,
			baseZ + 2
		)
		addCircle(
			art,
			UDim2.fromScale(0.68, cy - 0.03),
			UDim2.fromScale(0.24, 0.24),
			cCol,
			baseZ + 2
		)
		local cBase = addShape(
			art,
			UDim2.fromScale(0.52, cy + 0.01),
			UDim2.fromScale(0.52, 0.11),
			cCol,
			baseZ + 2
		)
		addRoundCorner(cBase)
		-- Raindrops
		for _, dx in ipairs({ 0.34, 0.46, 0.58, 0.69 }) do
			local drop1 = addShape(
				art,
				UDim2.fromScale(dx, cy + 0.12),
				UDim2.fromScale(0.035, 0.075),
				Color3.fromRGB(186, 230, 253),
				baseZ + 3,
				18
			)
			addRoundCorner(drop1)
			local drop2 = addShape(
				art,
				UDim2.fromScale(dx - 0.04, cy + 0.20),
				UDim2.fromScale(0.035, 0.065),
				Color3.fromRGB(224, 242, 254),
				baseZ + 3,
				18
			)
			addRoundCorner(drop2)
		end
	elseif theme == "food" then
		addGradient(art, Color3.fromRGB(225, 29, 72), Color3.fromRGB(190, 18, 60), 145)
		-- Crisp white plate
		local plate = addCircle(
			art,
			UDim2.fromScale(0.52, cy + 0.02),
			UDim2.fromScale(0.54, 0.54),
			WHITE,
			baseZ + 1
		)
		addStroke(plate, Color3.fromRGB(254, 226, 226), if isMini then 1 else 3, 0.15)
		addCircle(
			plate,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.76, 0.76),
			Color3.fromRGB(241, 245, 249),
			baseZ + 2
		)
		-- Cheerful red apple + green leaf
		addCircle(
			art,
			UDim2.fromScale(0.45, cy + 0.01),
			UDim2.fromScale(0.24, 0.24),
			Color3.fromRGB(239, 68, 68),
			baseZ + 3
		)
		addShape(
			art,
			UDim2.fromScale(0.45, cy - 0.09),
			UDim2.fromScale(0.03, 0.06),
			Color3.fromRGB(120, 53, 15),
			baseZ + 4,
			10
		)
		local leaf = addShape(
			art,
			UDim2.fromScale(0.51, cy - 0.10),
			UDim2.fromScale(0.11, 0.045),
			Color3.fromRGB(34, 197, 94),
			baseZ + 4,
			-28
		)
		addRoundCorner(leaf)
		-- Bright orange citrus slice
		local orange = addCircle(
			art,
			UDim2.fromScale(0.62, cy + 0.06),
			UDim2.fromScale(0.18, 0.18),
			Color3.fromRGB(251, 146, 60),
			baseZ + 4
		)
		addStroke(orange, Color3.fromRGB(254, 243, 199), 1.5, 0.1)
	elseif theme == "batik" then
		addGradient(art, Color3.fromRGB(67, 56, 202), Color3.fromRGB(49, 46, 129), 145)
		-- Diagonal Parang ribbon accents
		for i = -1, 2 do
			addShape(
				art,
				UDim2.fromScale(0.5, cy + i * 0.16),
				UDim2.fromScale(1.4, 0.035),
				Color3.fromRGB(253, 230, 138),
				baseZ + 1,
				-32,
				0.65
			)
		end
		-- Symmetric Kawung diamond-petal medallion
		local gold = Color3.fromRGB(251, 191, 36)
		local cream = Color3.fromRGB(254, 243, 199)
		local petalOffsets = {
			{ -0.10, -0.07 },
			{ 0.10, -0.07 },
			{ -0.10, 0.07 },
			{ 0.10, 0.07 },
		}
		for _, off in ipairs(petalOffsets) do
			local petal = addShape(
				art,
				UDim2.fromScale(0.52 + off[1], cy + off[2]),
				UDim2.fromScale(0.18, 0.13),
				cream,
				baseZ + 2,
				45,
				0.1
			)
			addRoundCorner(petal)
			addStroke(petal, gold, if isMini then 1 else 2, 0.15)
		end
		addCircle(art, UDim2.fromScale(0.52, cy), UDim2.fromScale(0.11, 0.11), gold, baseZ + 3)
	elseif theme == "music" then
		addGradient(art, Color3.fromRGB(136, 19, 55), Color3.fromRGB(180, 83, 9), 145)
		-- Golden gamelan gong circles
		local gong = addCircle(
			art,
			UDim2.fromScale(0.50, cy + 0.01),
			UDim2.fromScale(0.46, 0.46),
			Color3.fromRGB(245, 158, 11),
			baseZ + 1
		)
		addStroke(gong, Color3.fromRGB(254, 240, 138), if isMini then 1 else 3, 0.1)
		addCircle(
			gong,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.38, 0.38),
			Color3.fromRGB(253, 224, 71),
			baseZ + 2
		)
		-- Musical notes
		local note = makeLabel(
			art,
			"♪",
			if isMini then 14 else 38,
			WHITE,
			Enum.Font.GothamBlack,
			Enum.TextXAlignment.Center
		)
		note.AnchorPoint = Vector2.new(0.5, 0.5)
		note.Position = UDim2.fromScale(0.74, cy - 0.12)
		note.Size = UDim2.fromScale(0.28, 0.24)
		note.Rotation = 12
		note.ZIndex = baseZ + 3
		local note2 = makeLabel(
			art,
			"♫",
			if isMini then 12 else 30,
			Color3.fromRGB(254, 243, 199),
			Enum.Font.GothamBlack,
			Enum.TextXAlignment.Center
		)
		note2.AnchorPoint = Vector2.new(0.5, 0.5)
		note2.Position = UDim2.fromScale(0.29, cy - 0.10)
		note2.Size = UDim2.fromScale(0.26, 0.22)
		note2.Rotation = -14
		note2.ZIndex = baseZ + 3
	elseif theme == "sport" then
		addGradient(art, Color3.fromRGB(21, 128, 61), Color3.fromRGB(16, 185, 129), 155)
		-- Track lanes
		for i = 0, 2 do
			addShape(
				art,
				UDim2.fromScale(0.5, cy + 0.04 + i * 0.08),
				UDim2.fromScale(1.3, 0.03),
				WHITE,
				baseZ + 1,
				-14,
				0.55
			)
		end
		-- Soccer ball
		local ball = addCircle(
			art,
			UDim2.fromScale(0.52, cy),
			UDim2.fromScale(0.38 * s, 0.38 * s),
			WHITE,
			baseZ + 2
		)
		addStroke(ball, Color3.fromRGB(30, 41, 59), if isMini then 1 else 2, 0.15)
		addCircle(
			ball,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.30, 0.30),
			Color3.fromRGB(30, 41, 59),
			baseZ + 3
		)
		for _, pt in ipairs({
			{ 0.5, 0.16 },
			{ 0.20, 0.42 },
			{ 0.80, 0.42 },
			{ 0.32, 0.78 },
			{ 0.68, 0.78 },
		}) do
			addCircle(
				ball,
				UDim2.fromScale(pt[1], pt[2]),
				UDim2.fromScale(0.19, 0.19),
				Color3.fromRGB(30, 41, 59),
				baseZ + 3
			)
		end
	elseif theme == "crescent" then
		addGradient(art, Color3.fromRGB(6, 78, 59), Color3.fromRGB(17, 94, 89), 160)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy - 0.04),
			UDim2.fromScale(0.50, 0.50),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1,
			0.82
		)
		-- Crescent moon (gold disk + sky cutout circle)
		addCircle(
			art,
			UDim2.fromScale(0.50, cy - 0.03),
			UDim2.fromScale(0.36 * s, 0.36 * s),
			Color3.fromRGB(253, 224, 71),
			baseZ + 2
		)
		addCircle(
			art,
			UDim2.fromScale(0.57, cy - 0.06),
			UDim2.fromScale(0.30 * s, 0.30 * s),
			Color3.fromRGB(10, 84, 68),
			baseZ + 3
		)
		-- Golden stars
		local star1 = addShape(
			art,
			UDim2.fromScale(0.69, cy - 0.10),
			UDim2.fromScale(0.11, 0.075),
			Color3.fromRGB(254, 240, 138),
			baseZ + 4,
			45
		)
		addCorner(star1, 1)
		local star2 = addShape(
			art,
			UDim2.fromScale(0.30, cy - 0.14),
			UDim2.fromScale(0.07, 0.05),
			Color3.fromRGB(254, 249, 195),
			baseZ + 4,
			45
		)
		addCorner(star2, 1)
		-- Soft dome silhouette at bottom
		addCircle(
			art,
			UDim2.fromScale(0.52, cy + 0.28),
			UDim2.fromScale(0.40, 0.40),
			Color3.fromRGB(4, 47, 46),
			baseZ + 2
		)
	elseif theme == "camp" then
		addGradient(art, Color3.fromRGB(30, 58, 138), Color3.fromRGB(22, 101, 52), 165)
		addCircle(
			art,
			UDim2.fromScale(0.76, cy - 0.16),
			UDim2.fromScale(0.16, 0.16),
			Color3.fromRGB(254, 249, 195),
			baseZ + 1
		)
		-- Pine trees
		for _, tx in ipairs({ 0.26, 0.78 }) do
			addShape(
				art,
				UDim2.fromScale(tx, cy + 0.04),
				UDim2.fromScale(0.14, 0.16),
				Color3.fromRGB(20, 83, 45),
				baseZ + 2,
				45
			)
			addShape(
				art,
				UDim2.fromScale(tx, cy - 0.04),
				UDim2.fromScale(0.10, 0.12),
				Color3.fromRGB(22, 101, 52),
				baseZ + 2,
				45
			)
		end
		-- Tent
		local tent = addShape(
			art,
			UDim2.fromScale(0.48, cy + 0.06),
			UDim2.fromScale(0.32, 0.22),
			Color3.fromRGB(245, 158, 11),
			baseZ + 3,
			45
		)
		addCorner(tent, if isMini then 2 else 4)
		addShape(
			art,
			UDim2.fromScale(0.5, cy + 0.16),
			UDim2.fromScale(1.1, 0.16),
			Color3.fromRGB(21, 128, 61),
			baseZ + 4
		)
		-- Warm campfire
		addCircle(
			art,
			UDim2.fromScale(0.68, cy + 0.08),
			UDim2.fromScale(0.13, 0.13),
			Color3.fromRGB(249, 115, 22),
			baseZ + 5
		)
		addCircle(
			art,
			UDim2.fromScale(0.68, cy + 0.09),
			UDim2.fromScale(0.08, 0.08),
			Color3.fromRGB(253, 224, 71),
			baseZ + 6
		)
	elseif theme == "forest" then
		addGradient(art, Color3.fromRGB(56, 189, 248), Color3.fromRGB(21, 128, 61), 165)
		addCircle(
			art,
			UDim2.fromScale(0.76, cy - 0.16),
			UDim2.fromScale(0.24, 0.24),
			Color3.fromRGB(253, 224, 71),
			baseZ + 1
		)
		-- Trunk
		addShape(
			art,
			UDim2.fromScale(0.50, cy + 0.10),
			UDim2.fromScale(0.11, 0.26),
			Color3.fromRGB(120, 53, 15),
			baseZ + 2
		)
		-- Lush layered green canopy
		addCircle(
			art,
			UDim2.fromScale(0.38, cy - 0.02),
			UDim2.fromScale(0.30, 0.30),
			Color3.fromRGB(22, 163, 74),
			baseZ + 3
		)
		addCircle(
			art,
			UDim2.fromScale(0.62, cy - 0.01),
			UDim2.fromScale(0.28, 0.28),
			Color3.fromRGB(21, 128, 61),
			baseZ + 3
		)
		addCircle(
			art,
			UDim2.fromScale(0.50, cy - 0.10),
			UDim2.fromScale(0.34, 0.34),
			Color3.fromRGB(74, 222, 128),
			baseZ + 4
		)
		-- Golden fruits
		for _, pt in ipairs({ { 0.42, cy - 0.06 }, { 0.58, cy - 0.03 }, { 0.50, cy - 0.13 } }) do
			addCircle(
				art,
				UDim2.fromScale(pt[1], pt[2]),
				UDim2.fromScale(0.075, 0.075),
				Color3.fromRGB(251, 191, 36),
				baseZ + 5
			)
		end
	elseif theme == "animal" then
		addGradient(art, Color3.fromRGB(217, 119, 6), Color3.fromRGB(180, 83, 9), 150)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy + 0.01),
			UDim2.fromScale(0.60, 0.60),
			Color3.fromRGB(254, 243, 199),
			baseZ + 1,
			0.75
		)
		-- Cute stylized paw print
		local pawCol = Color3.fromRGB(255, 251, 235)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy + 0.05),
			UDim2.fromScale(0.28, 0.28),
			pawCol,
			baseZ + 2
		)
		local toes = {
			{ 0.36, cy - 0.06 },
			{ 0.47, cy - 0.12 },
			{ 0.59, cy - 0.12 },
			{ 0.69, cy - 0.05 },
		}
		for _, pt in ipairs(toes) do
			addCircle(
				art,
				UDim2.fromScale(pt[1], pt[2]),
				UDim2.fromScale(0.13, 0.13),
				pawCol,
				baseZ + 2
			)
		end
	elseif theme == "hero" then
		addGradient(art, Color3.fromRGB(153, 27, 27), Color3.fromRGB(127, 29, 29), 155)
		-- Golden starburst glow
		for _, angle in ipairs({ 0, 30, 60, 90, 120, 150 }) do
			addShape(
				art,
				UDim2.fromScale(0.52, cy - 0.02),
				UDim2.fromScale(0.05, 0.54),
				Color3.fromRGB(253, 224, 71),
				baseZ + 1,
				angle,
				0.82
			)
		end
		-- Golden laurel medallion
		local crest = addCircle(
			art,
			UDim2.fromScale(0.52, cy - 0.02),
			UDim2.fromScale(0.40 * s, 0.40 * s),
			Color3.fromRGB(245, 158, 11),
			baseZ + 2
		)
		addStroke(crest, Color3.fromRGB(254, 243, 199), if isMini then 1 else 3, 0.1)
		local innerStar = addShape(
			crest,
			UDim2.fromScale(0.5, 0.5),
			UDim2.fromScale(0.42, 0.42),
			Color3.fromRGB(254, 249, 195),
			baseZ + 3,
			45
		)
		addCorner(innerStar, 2)
		-- Banner ribbon
		local banner = addShape(
			art,
			UDim2.fromScale(0.52, cy + 0.15),
			UDim2.fromScale(0.56, 0.08),
			Color3.fromRGB(253, 224, 71),
			baseZ + 4
		)
		addCorner(banner, if isMini then 1 else 4)
	elseif theme == "english" then
		addGradient(art, Color3.fromRGB(79, 70, 229), Color3.fromRGB(124, 58, 237), 145)
		addCircle(
			art,
			UDim2.fromScale(0.28, cy - 0.14),
			UDim2.fromScale(0.26, 0.26),
			Color3.fromRGB(196, 181, 253),
			baseZ + 1,
			0.75
		)
		-- Cute speech bubble card showing "ABC"
		local bubble = addShape(
			art,
			UDim2.fromScale(0.52, cy - 0.01),
			UDim2.fromScale(0.62, 0.30),
			WHITE,
			baseZ + 2,
			-4
		)
		addCorner(bubble, if isMini then 4 else 12)
		addStroke(bubble, Color3.fromRGB(253, 224, 71), if isMini then 1 else 2, 0.1)
		local tail = addShape(
			art,
			UDim2.fromScale(0.36, cy + 0.14),
			UDim2.fromScale(0.14, 0.10),
			WHITE,
			baseZ + 1,
			38
		)
		addCorner(tail, 2)
		local abc = makeLabel(
			bubble,
			"ABC",
			if isMini then 9 else 22,
			Color3.fromRGB(67, 56, 202),
			Enum.Font.GothamBlack,
			Enum.TextXAlignment.Center
		)
		abc.Size = UDim2.fromScale(1, 1)
		abc.ZIndex = baseZ + 3
		-- Tiny "Hi!" badge
		local hi = addShape(
			art,
			UDim2.fromScale(0.72, cy - 0.17),
			UDim2.fromScale(0.24, 0.10),
			Color3.fromRGB(251, 191, 36),
			baseZ + 3,
			8
		)
		addCorner(hi, if isMini then 2 else 6)
		local hiLbl = makeLabel(
			hi,
			"Hi!",
			if isMini then 6 else 11,
			Color3.fromRGB(120, 53, 15),
			Enum.Font.GothamBlack,
			Enum.TextXAlignment.Center
		)
		hiLbl.Size = UDim2.fromScale(1, 1)
		hiLbl.ZIndex = baseZ + 4
	elseif theme == "reading" then
		addGradient(art, Color3.fromRGB(13, 148, 136), Color3.fromRGB(15, 118, 110), 150)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy - 0.02),
			UDim2.fromScale(0.62, 0.62),
			WHITE,
			baseZ + 1,
			0.86
		)
		-- Open golden book
		local lCover = addShape(
			art,
			UDim2.fromScale(0.39, cy + 0.03),
			UDim2.fromScale(0.28, 0.24),
			Color3.fromRGB(255, 251, 235),
			baseZ + 2,
			-6
		)
		addCorner(lCover, if isMini then 1 else 4)
		addStroke(lCover, Color3.fromRGB(245, 158, 11), if isMini then 1 else 2, 0.1)
		local rCover = addShape(
			art,
			UDim2.fromScale(0.64, cy + 0.03),
			UDim2.fromScale(0.28, 0.24),
			Color3.fromRGB(255, 251, 235),
			baseZ + 2,
			6
		)
		addCorner(rCover, if isMini then 1 else 4)
		addStroke(rCover, Color3.fromRGB(245, 158, 11), if isMini then 1 else 2, 0.1)
		-- Faint lines on pages
		for i = 1, 3 do
			addShape(
				lCover,
				UDim2.fromScale(0.5, 0.26 + i * 0.18),
				UDim2.fromScale(0.64, 0.07),
				Color3.fromRGB(148, 163, 184),
				baseZ + 3,
				0,
				0.4
			)
			addShape(
				rCover,
				UDim2.fromScale(0.5, 0.26 + i * 0.18),
				UDim2.fromScale(0.64, 0.07),
				Color3.fromRGB(148, 163, 184),
				baseZ + 3,
				0,
				0.4
			)
		end
		-- Tilted golden pencil
		local pencil = addShape(
			art,
			UDim2.fromScale(0.70, cy - 0.10),
			UDim2.fromScale(0.08, 0.28),
			Color3.fromRGB(251, 191, 36),
			baseZ + 4,
			38
		)
		addCorner(pencil, if isMini then 1 else 3)
		addShape(
			pencil,
			UDim2.fromScale(0.5, 0.08),
			UDim2.fromScale(1, 0.18),
			Color3.fromRGB(244, 114, 182),
			baseZ + 5
		)
	else
		-- Charming default storybook cover (glowing sun, rolling hills, twinkling stars)
		addGradient(
			art,
			lightenColor(book.coverColor, 0.16),
			darkenColor(book.coverColor, 0.72),
			160
		)
		addCircle(
			art,
			UDim2.fromScale(0.52, cy - 0.08),
			UDim2.fromScale(0.32, 0.32),
			Color3.fromRGB(254, 240, 138),
			baseZ + 1
		)
		addCircle(
			art,
			UDim2.fromScale(0.28, cy + 0.22),
			UDim2.fromScale(0.68, 0.68),
			lightenColor(book.coverColor, 0.28),
			baseZ + 2,
			0.2
		)
		addCircle(
			art,
			UDim2.fromScale(0.78, cy + 0.26),
			UDim2.fromScale(0.72, 0.72),
			darkenColor(book.coverColor, 0.65),
			baseZ + 2,
			0.1
		)
		local star = addShape(
			art,
			UDim2.fromScale(0.74, cy - 0.15),
			UDim2.fromScale(0.08, 0.06),
			WHITE,
			baseZ + 3,
			45
		)
		addCorner(star, 1)
	end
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

local BOOK_ILLUSTRATIONS: { [string]: string } = {
	rawa_pening = AssetIds.IlustrasiBuku.ilus_cerita_rawa_pening,
	kancil_opak = AssetIds.IlustrasiBuku.ilus_cerita_kancil_buaya,
	timun_mas = AssetIds.IlustrasiBuku.ilus_cerita_timun_mas,
	roro_jonggrang = AssetIds.IlustrasiBuku.ilus_cerita_prambanan,
	lutung_kasarung = AssetIds.IlustrasiBuku.ilus_cerita_lutung_kasarung,
	diponegoro = AssetIds.IlustrasiBuku.ilus_cerita_diponegoro,
	ki_hajar_dewantara = AssetIds.IlustrasiBuku.ilus_cerita_ki_hajar,
	parangtritis = AssetIds.IlustrasiBuku.ilus_cerita_parangtritis,
	rara_cimpon = AssetIds.IlustrasiBuku.ilus_cerita_sawah_cimpon,
	buku_pecahan_bangun = AssetIds.IlustrasiBuku.ilus_mapel_pecahan_pizza,
	buku_perkalian_pembagian = AssetIds.IlustrasiBuku.ilus_mapel_jam_0730,
	proses_hujan = AssetIds.IlustrasiBuku.ilus_mapel_siklus_air,
	tata_surya = AssetIds.IlustrasiBuku.ilus_mapel_tata_surya,
	buku_energi_magnet = AssetIds.IlustrasiBuku.ilus_mapel_magnet,
	buku_tubuh_kita = AssetIds.IlustrasiBuku.ilus_mapel_pencernaan,
	hewan_endemik = AssetIds.IlustrasiBuku.ilus_mapel_hewan_endemik,
	buku_seni_gamelan = AssetIds.PostersRuangan.poster_budaya_gamelan_jawa,
	batik_parang = AssetIds.PostersRuangan.poster_budaya_batik_parang,
	buku_wudhu_sholat = AssetIds.PostersRuangan.poster_mushola_tata_wudhu,
	buku_aksara_jawa = AssetIds.PostersKelas.poster_k6_aksara_jawa,
	buku_pancasila_bhinneka = AssetIds.PostersKelas.poster_pancasila,
	gizi_seimbang = AssetIds.PostersRuangan.poster_uks_isi_piringku,
	buku_olahraga_pjok = AssetIds.PostersRuangan.poster_pjok_pemanasan,
}

local function getBookIllustrationAssetId(bookId: string): string
	if bookId == "" then
		return ""
	end
	return normalizeAssetId(BOOK_ILLUSTRATIONS[bookId])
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

local function extractBookList(decoded: any): { any }?
	if type(decoded) == "table" and type(decoded.books) == "table" then
		return decoded.books
	end
	if type(decoded) == "table" then
		return decoded
	end
	return nil
end

local function appendNormalizedBooks(
	entries: { BookEntry },
	seenIds: { [string]: boolean },
	decoded: any
): ()
	local listSource = extractBookList(decoded)
	if not listSource then
		return
	end

	for index, item in ipairs(listSource) do
		if type(item) == "table" then
			local rawId = item.id
			local id = if type(rawId) == "string" and rawId ~= ""
				then rawId
				else string.format("book_%02d", #entries + index)
			if not seenIds[id] then
				seenIds[id] = true
				local rawTitle = item.title or item.judul
				local title = if type(rawTitle) == "string" and rawTitle ~= ""
					then rawTitle
					else "Buku " .. tostring(#entries + 1)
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
				local rawIllustration = item.illustration
				local illustration = if type(rawIllustration) == "string"
					then rawIllustration
					else ""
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
					gradeRange = formatGradeRange(
						item.grade_range or item.gradeRange or item.kelas
					),
					category = category,
					shelfCategory = shelfCategory,
					illustration = illustration,
					coverKey = coverKey,
					coverColor = parseColor(
						item.accent_color
							or item.cover_color
							or item.coverColor
							or item.color
							or item.warna_sampul,
						#entries + 1
					),
					pages = pages,
				})
			end
		end
	end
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
				or (
					if type(item.readCount) == "number"
						then string.format("Sudah membaca %d buku", item.readCount)
						else "Berkunjung ke perpustakaan"
				)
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

local BookReaderHelpers = {
	darkenColor = darkenColor,
	lightenColor = lightenColor,
	addCorner = addCorner,
	addRoundCorner = addRoundCorner,
	addStroke = addStroke,
	addPadding = addPadding,
	addGradient = addGradient,
	addShape = addShape,
	addCircle = addCircle,
	makeLabel = makeLabel,
	makeButton = makeButton,
	clearChildren = clearChildren,
	normalizeShelfCategoryKey = normalizeShelfCategoryKey,
	resolveIllustrationKey = resolveIllustrationKey,
	buildProceduralCoverArt = buildProceduralCoverArt,
	normalizeAssetId = normalizeAssetId,
	getBookCoverAssetId = getBookCoverAssetId,
	getBookIllustrationAssetId = getBookIllustrationAssetId,
	parseColor = parseColor,
	formatGradeRange = formatGradeRange,
	normalizePages = normalizePages,
	extractBookList = extractBookList,
	appendNormalizedBooks = appendNormalizedBooks,
	formatTimestamp = formatTimestamp,
	applyServerGuestbook = applyServerGuestbook,
}

return BookReaderHelpers
