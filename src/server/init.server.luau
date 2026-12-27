--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

print(
	string.format(
		"[Server] %s initialized (Kelas %d-%d)",
		Config.GAME_TITLE,
		Config.MIN_GRADE,
		Config.MAX_GRADE
	)
)
