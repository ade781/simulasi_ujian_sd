--!strict

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local InteractiveHighlightService = {}

local TAG_INTERACTIVE = "CimponInteractive"
local TAG_DIALOG_NPC = "CimponDialogNpc"
local TAG_QUEST_TARGET = "CimponQuestTarget"

local PROMPT_NAME = "DialogPrompt"
local PROMPT_DISTANCE = 12
local MAX_SCAN_DESCENDANTS = 20000

-- Hex hints mirror SchoolPalette.UIv4 (teal, amber, indigo) so clients pool 1-2 Highlights.
local COLOR_TEAL = "#0D9488"
local COLOR_AMBER = "#EAB308"
local COLOR_INDIGO = "#4338CA"

local HIGHLIGHT_POOL_CONFIG = table.freeze({
	maxPooledHighlights = 2,
	fillTransparency = 0.85,
	outlineTransparency = 0.15,
})

local KNOWN_NPC_NAMES: { [string]: boolean } = table.freeze({
	GuruPiket = true,
	Ibu_Kantin = true,
	Warga_SuroGarage = true,
	Pekerja_Proyek_01 = true,
	Pekerja_Proyek_02 = true,
	Warga_NanaPancing = true,
	Marbot_MasjidDarussalam = true,
	Warga_MieAyamMerapi = true,
	Pembina_Upacara_Pramuka = true,
	Guru_Olahraga = true,
	Petugas_Perpus = true,
	Guru_Kelas = true,
	Penjaga_Sekolah = true,
	Pak_Kartono = true,
	Bu_Marni = true,
	Sinta_K4 = true,
	Dika_K2 = true,
	Pak_Gunawan = true,
	Bu_Wulan = true,
	Nando_K6 = true,
	Kak_Danu = true,
	Mbak_Lilis = true,
	Rere_K3 = true,
	Bu_Yanti = true,
	Pak_Eko = true,
	Gilang_K5 = true,
	Mas_Raka = true,
	Mbak_Dewi = true,
	Tio_K1 = true,
})

local INTERACTIVE_PROMPT_NAMES: { [string]: boolean } = table.freeze({
	VillageHallPrompt = true,
	MailboxPrompt = true,
	PlaygroundPrompt = true,
	BigRiceFieldPrompt = true,
	SawahPlotPrompt = true,
	SchoolGardenPrompt = true,
	KoperasiPrompt = true,
	KitchenPrompt = true,
})

local MODEL_NAME_TO_DIALOG_NPC_ID: { [string]: string } = table.freeze({
	GuruPiket = "kepala_sekolah",
	Ibu_Kantin = "ibu_kantin",
	Marbot_MasjidDarussalam = "penjaga_masjid",
	Pekerja_Proyek_01 = "mandor_proyek",
	Pekerja_Proyek_02 = "mandor_proyek",
	Warga_NanaPancing = "pemilik_nana_pancing",
	Pembina_Upacara_Pramuka = "pembina_pramuka",
	Guru_Olahraga = "guru_olahraga",
	Petugas_Perpus = "petugas_perpus",
	Guru_Kelas = "guru_kelas",
	Penjaga_Sekolah = "penjaga_sekolah",
	Pak_Kartono = "petani_senior",
	Bu_Marni = "bu_marni",
	Sinta_K4 = "sinta_k4",
	Dika_K2 = "dika_k2",
	Pak_Gunawan = "kades_gunawan",
	Bu_Wulan = "bu_wulan",
	Nando_K6 = "nando_k6",
	Kak_Danu = "pelatih_voli",
	Mbak_Lilis = "mbak_lilis",
	Rere_K3 = "rere_k3",
	Bu_Yanti = "penjaga_koperasi",
	Pak_Eko = "pak_eko",
	Gilang_K5 = "gilang_k5",
	Mas_Raka = "wartawan_raka",
	Mbak_Dewi = "mbak_dewi",
	Tio_K1 = "tio_k1",
})

export type TaggedCount = {
	interactive: number,
	dialogNpcs: number,
	questTargets: number,
}

export type HighlightPoolConfig = {
	maxPooledHighlights: number,
	fillTransparency: number,
	outlineTransparency: number,
}

InteractiveHighlightService.TAG_INTERACTIVE = TAG_INTERACTIVE
InteractiveHighlightService.TAG_DIALOG_NPC = TAG_DIALOG_NPC
InteractiveHighlightService.TAG_QUEST_TARGET = TAG_QUEST_TARGET

local function getDefaultColorHex(kind: string): string
	if kind == "npc" or kind == "dialog" then
		return COLOR_TEAL
	elseif kind == "tournament" or kind == "quest" then
		return COLOR_AMBER
	end
	return COLOR_INDIGO
end

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and value ~= ""
end

local function mapModelNameToDialogNpcId(name: string): string?
	local mapped = MODEL_NAME_TO_DIALOG_NPC_ID[name]
	if mapped ~= nil then
		return mapped
	end
	if string.match(name, "^Teacher_K%d+$") ~= nil then
		return "guru_kelas"
	end
	return nil
end

local function resolveNpcId(inst: Instance, explicitNpcId: string?): string
	if isNonEmptyString(explicitNpcId) then
		local explicit = explicitNpcId :: string
		return mapModelNameToDialogNpcId(explicit) or explicit
	end
	local attrNpcId = inst:GetAttribute("NpcId")
	if isNonEmptyString(attrNpcId) then
		local attr = attrNpcId :: string
		return mapModelNameToDialogNpcId(attr) or attr
	end
	local attrDialogId = inst:GetAttribute("DialogNpcId")
	if isNonEmptyString(attrDialogId) then
		local dialogId = attrDialogId :: string
		return mapModelNameToDialogNpcId(dialogId) or dialogId
	end
	return mapModelNameToDialogNpcId(inst.Name) or inst.Name
end

local function getNpcDisplayName(inst: Instance, npcId: string): string
	local role = inst:GetAttribute("NpcRole")
	if isNonEmptyString(role) then
		return role :: string
	end
	local cleaned = string.gsub(inst.Name, "_", " ")
	if cleaned ~= "" then
		return cleaned
	end
	return npcId
end

local function findPromptHost(inst: Instance): Instance?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		local hrp = inst:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp
		end
		if inst.PrimaryPart then
			return inst.PrimaryPart
		end
		return inst:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function ensureDialogPrompt(inst: Instance, npcId: string): ()
	local existing = inst:FindFirstChild(PROMPT_NAME, true)
	if existing and existing:IsA("ProximityPrompt") then
		local existingId = existing:GetAttribute("NpcId")
		if
			not isNonEmptyString(existingId)
			or mapModelNameToDialogNpcId(existingId :: string) ~= nil
		then
			existing:SetAttribute("NpcId", npcId)
		end
		return
	end

	local host = findPromptHost(inst)
	if not host then
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Bicara"
	prompt.ObjectText = getNpcDisplayName(inst, npcId)
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("NpcId", npcId)
	prompt.Parent = host
end

local function isDialogNpcInstance(inst: Instance): boolean
	if
		isNonEmptyString(inst:GetAttribute("NpcId"))
		or isNonEmptyString(inst:GetAttribute("NpcRole"))
		or isNonEmptyString(inst:GetAttribute("DialogNpcId"))
	then
		return true
	end
	if inst:IsA("Model") then
		if KNOWN_NPC_NAMES[inst.Name] then
			return true
		end
		if string.match(inst.Name, "^Teacher_K%d+$") ~= nil then
			return true
		end
	end
	return false
end

function InteractiveHighlightService.tagObject(
	inst: Instance,
	kind: string,
	npcId: string?,
	colorHex: string?
): ()
	local resolvedColor = if isNonEmptyString(colorHex)
		then colorHex :: string
		else getDefaultColorHex(kind)

	inst:SetAttribute("InteractiveKind", kind)
	inst:SetAttribute("HighlightColorHex", resolvedColor)
	inst:SetAttribute("PromptDistance", PROMPT_DISTANCE)

	if not CollectionService:HasTag(inst, TAG_INTERACTIVE) then
		CollectionService:AddTag(inst, TAG_INTERACTIVE)
	end

	if kind == "npc" or kind == "dialog" then
		local resolvedNpcId = resolveNpcId(inst, npcId)
		inst:SetAttribute("NpcId", resolvedNpcId)
		if not CollectionService:HasTag(inst, TAG_DIALOG_NPC) then
			CollectionService:AddTag(inst, TAG_DIALOG_NPC)
		end
		ensureDialogPrompt(inst, resolvedNpcId)
	elseif kind == "quest" then
		if not CollectionService:HasTag(inst, TAG_QUEST_TARGET) then
			CollectionService:AddTag(inst, TAG_QUEST_TARGET)
		end
	end
end

function InteractiveHighlightService.getTaggedCount(): TaggedCount
	return {
		interactive = #CollectionService:GetTagged(TAG_INTERACTIVE),
		dialogNpcs = #CollectionService:GetTagged(TAG_DIALOG_NPC),
		questTargets = #CollectionService:GetTagged(TAG_QUEST_TARGET),
	}
end

function InteractiveHighlightService.getHighlightPoolConfig(): HighlightPoolConfig
	return {
		maxPooledHighlights = HIGHLIGHT_POOL_CONFIG.maxPooledHighlights,
		fillTransparency = HIGHLIGHT_POOL_CONFIG.fillTransparency,
		outlineTransparency = HIGHLIGHT_POOL_CONFIG.outlineTransparency,
	}
end

local function resolvePromptTagTarget(prompt: ProximityPrompt, root: Instance): Instance?
	local parent = prompt.Parent
	if not parent or (not parent:IsA("BasePart") and not parent:IsA("Model")) then
		return nil
	end
	if CollectionService:HasTag(parent, TAG_INTERACTIVE) then
		return parent
	end
	local container = parent.Parent
	if
		parent:IsA("BasePart")
		and container
		and container:IsA("Model")
		and container ~= Workspace
		and container ~= root
	then
		return container
	end
	return parent
end

function InteractiveHighlightService.start(mapRoot: Instance?): ()
	local root = if mapRoot then mapRoot else Workspace
	local descendants = root:GetDescendants()
	local limit = math.min(#descendants, MAX_SCAN_DESCENDANTS)

	for i = 1, limit do
		local desc = descendants[i]
		if desc:IsA("Model") or desc:IsA("BasePart") then
			if desc.Name == "TournamentBoard" then
				InteractiveHighlightService.tagObject(desc, "tournament", nil, COLOR_AMBER)
			elseif isDialogNpcInstance(desc) then
				InteractiveHighlightService.tagObject(desc, "npc", nil, COLOR_TEAL)
			else
				local landmarkInfo = desc:GetAttribute("LandmarkInfo")
				if isNonEmptyString(landmarkInfo) then
					InteractiveHighlightService.tagObject(desc, "landmark", nil, COLOR_INDIGO)
				end
			end
		elseif desc:IsA("ProximityPrompt") and INTERACTIVE_PROMPT_NAMES[desc.Name] then
			local target = resolvePromptTagTarget(desc, root)
			if target and not CollectionService:HasTag(target, TAG_INTERACTIVE) then
				InteractiveHighlightService.tagObject(target, "landmark", nil, COLOR_INDIGO)
			end
		end
	end
end

return InteractiveHighlightService
