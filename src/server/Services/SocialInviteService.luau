--!strict

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

export type InvitePromptResult = {
	ok: boolean,
	message: string,
}

export type FriendBonusResult = {
	ok: boolean,
	friendCount: number,
	bonusCoins: number,
	bonusXp: number,
	message: string,
}

local INVITE_COOLDOWN_SECONDS = 20
local FRIEND_BONUS_COINS = 5
local FRIEND_BONUS_XP = 10
local MAX_FRIEND_BONUSES_PER_SESSION = 3
local FRIEND_BONUS_ACTIVITY_PREFIX = "mabar_friend_"
local FRIEND_BONUS_XP_REASON = "social_friend_bonus"

local started = false
local removingConn: RBXScriptConnection? = nil
local economyServiceRef: any = nil
local progressionServiceRef: any = nil

local lastInviteAt: { [number]: number } = {}
local invitePromptCounts: { [number]: number } = {}
local awardedFriendPairs: { [number]: { [number]: boolean } } = {}
local friendBonusCounts: { [number]: number } = {}
local checkingBonus: { [number]: boolean } = {}

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function getSiblingService(moduleName: string): any?
	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, result = pcall(require, moduleInst)
	if ok and type(result) == "table" then
		return result
	end

	warn(string.format("[SocialInviteService] Gagal memuat %s: %s", moduleName, tostring(result)))
	return nil
end

local function getEconomyService(): any?
	if economyServiceRef ~= nil then
		return economyServiceRef
	end
	economyServiceRef = getSiblingService("EconomyService")
	return economyServiceRef
end

local function getProgressionService(): any?
	if progressionServiceRef ~= nil then
		return progressionServiceRef
	end
	progressionServiceRef = getSiblingService("ProgressionService")
	return progressionServiceRef
end

local function isFriendWith(player: Player, otherUserId: number): boolean
	local ok, isFriend = pcall(function()
		return player:IsFriendsWith(otherUserId)
	end)
	return ok and isFriend == true
end

local function onPlayerRemoving(player: Player): ()
	local userId = player.UserId
	lastInviteAt[userId] = nil
	invitePromptCounts[userId] = nil
	awardedFriendPairs[userId] = nil
	friendBonusCounts[userId] = nil
	checkingBonus[userId] = nil
end

local function awardSingleFriendBonus(userId: number, friendUserId: number): (number, number)
	local coinsGranted = 0
	local economy = getEconomyService()
	if economy ~= nil and type(economy.awardActivity) == "function" then
		local activityId = FRIEND_BONUS_ACTIVITY_PREFIX .. tostring(friendUserId)
		local okEco, ecoResult = pcall(
			economy.awardActivity,
			userId,
			activityId,
			FRIEND_BONUS_COINS,
			0
		)
		if
			okEco
			and type(ecoResult) == "table"
			and ecoResult.ok == true
			and type(ecoResult.coinsAdded) == "number"
		then
			coinsGranted = math.max(0, math.floor(ecoResult.coinsAdded))
		end
	end

	local xpGranted = 0
	local progression = getProgressionService()
	if progression ~= nil and type(progression.addXp) == "function" then
		local okProg, progResult = pcall(
			progression.addXp,
			userId,
			FRIEND_BONUS_XP,
			FRIEND_BONUS_XP_REASON
		)
		if okProg and type(progResult) == "table" and progResult.ok == true then
			if type(progResult.xpAdded) == "number" then
				xpGranted = math.max(0, math.floor(progResult.xpAdded))
			else
				xpGranted = FRIEND_BONUS_XP
			end
		end
	end

	return coinsGranted, xpGranted
end

local function runCheckFriendBonus(player: Player, userId: number): FriendBonusResult
	local friendCount = 0
	local totalBonusCoins = 0
	local totalBonusXp = 0
	local newBonuses = 0

	for _, other in ipairs(Players:GetPlayers()) do
		if player.Parent ~= Players then
			return {
				ok = false,
				friendCount = friendCount,
				bonusCoins = totalBonusCoins,
				bonusXp = totalBonusXp,
				message = "Pemain sudah keluar dari server.",
			}
		end

		if other == player or other.UserId == userId then
			continue
		end

		local otherUserId = other.UserId
		if not isFriendWith(player, otherUserId) then
			continue
		end

		-- Re-check after IsFriendsWith yields so cleanup on PlayerRemoving stays leak-free.
		if player.Parent ~= Players then
			return {
				ok = false,
				friendCount = friendCount,
				bonusCoins = totalBonusCoins,
				bonusXp = totalBonusXp,
				message = "Pemain sudah keluar dari server.",
			}
		end

		friendCount += 1

		local currentCount = friendBonusCounts[userId] or 0
		local awardedMap = awardedFriendPairs[userId]
		if
			currentCount >= MAX_FRIEND_BONUSES_PER_SESSION
			or (awardedMap ~= nil and awardedMap[otherUserId])
		then
			continue
		end

		if awardedMap == nil then
			awardedMap = {}
			awardedFriendPairs[userId] = awardedMap
		end
		awardedMap[otherUserId] = true
		friendBonusCounts[userId] = currentCount + 1

		local coinsGranted, xpGranted = awardSingleFriendBonus(userId, otherUserId)
		if coinsGranted == 0 and xpGranted == 0 then
			if player.Parent == Players and awardedFriendPairs[userId] == awardedMap then
				awardedMap[otherUserId] = nil
				local updatedCount = friendBonusCounts[userId] or 0
				friendBonusCounts[userId] = math.max(0, updatedCount - 1)
			end
		else
			totalBonusCoins += coinsGranted
			totalBonusXp += xpGranted
			newBonuses += 1
		end
	end

	if newBonuses > 0 then
		return {
			ok = true,
			friendCount = friendCount,
			bonusCoins = totalBonusCoins,
			bonusXp = totalBonusXp,
			message = string.format(
				"Asyik! Ada %d teman di server. Bonus mabar: +%d koin dan +%d XP!",
				friendCount,
				totalBonusCoins,
				totalBonusXp
			),
		}
	end

	if friendCount == 0 then
		return {
			ok = false,
			friendCount = 0,
			bonusCoins = 0,
			bonusXp = 0,
			message = "Belum ada teman di server ini. Ajak temanmu biar makin seru!",
		}
	end

	if (friendBonusCounts[userId] or 0) >= MAX_FRIEND_BONUSES_PER_SESSION then
		return {
			ok = false,
			friendCount = friendCount,
			bonusCoins = 0,
			bonusXp = 0,
			message = string.format(
				"Keren, ada %d teman di server! Bonus mabar sesi ini sudah maksimal (%d/%d).",
				friendCount,
				MAX_FRIEND_BONUSES_PER_SESSION,
				MAX_FRIEND_BONUSES_PER_SESSION
			),
		}
	end

	return {
		ok = false,
		friendCount = friendCount,
		bonusCoins = 0,
		bonusXp = 0,
		message = string.format(
			"Asyik, ada %d teman di server! Bonus mabar untuk teman ini sudah diklaim.",
			friendCount
		),
	}
end

local SocialInviteService = {}

function SocialInviteService.start(): ()
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(onPlayerRemoving)
	end
end

function SocialInviteService.canPromptInvite(player: Player): boolean
	if not isValidPlayer(player) then
		return false
	end

	local ok, canInvite = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	return ok and canInvite == true
end

function SocialInviteService.recordInvitePrompt(player: Player): InvitePromptResult
	if not isValidPlayer(player) then
		return {
			ok = false,
			message = "Data pemain tidak valid.",
		}
	end

	local userId = player.UserId
	local now = os.clock()
	local lastAt = lastInviteAt[userId]
	if lastAt ~= nil then
		local elapsed = now - lastAt
		if elapsed < INVITE_COOLDOWN_SECONDS then
			local remaining = math.max(1, math.ceil(INVITE_COOLDOWN_SECONDS - elapsed))
			return {
				ok = false,
				message = string.format(
					"Tunggu %d detik lagi sebelum mengajak teman bermain.",
					remaining
				),
			}
		end
	end

	lastInviteAt[userId] = now
	invitePromptCounts[userId] = (invitePromptCounts[userId] or 0) + 1
	return {
		ok = true,
		message = "Ajakan mabar tercatat! Ayo belajar bareng teman.",
	}
end

function SocialInviteService.getFriendsInServerCount(player: Player): number
	if not isValidPlayer(player) then
		return 0
	end

	local userId = player.UserId
	local count = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player and other.UserId ~= userId then
			if isFriendWith(player, other.UserId) then
				count += 1
			end
		end
	end

	return count
end

function SocialInviteService.checkFriendBonus(player: Player): FriendBonusResult
	if not isValidPlayer(player) then
		return {
			ok = false,
			friendCount = 0,
			bonusCoins = 0,
			bonusXp = 0,
			message = "Data pemain tidak valid.",
		}
	end

	local userId = player.UserId
	if checkingBonus[userId] then
		return {
			ok = false,
			friendCount = 0,
			bonusCoins = 0,
			bonusXp = 0,
			message = "Pengecekan teman sedang berlangsung. Coba sebentar lagi ya.",
		}
	end

	checkingBonus[userId] = true
	local okRun, resultOrErr = pcall(runCheckFriendBonus, player, userId)
	checkingBonus[userId] = nil

	if not okRun then
		warn(
			string.format(
				"[SocialInviteService] Gagal cek bonus teman userId=%d: %s",
				userId,
				tostring(resultOrErr)
			)
		)
		return {
			ok = false,
			friendCount = 0,
			bonusCoins = 0,
			bonusXp = 0,
			message = "Gagal memeriksa teman di server. Coba lagi nanti ya.",
		}
	end

	return resultOrErr
end

return SocialInviteService
