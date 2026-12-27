--!strict

-- Daftar Asset ID Roblox (rbxassetid://...) untuk gambar diagram, Aksara Jawa,
-- audio ambient sekolah, dan mesh prop setelah diunggah lewat Asset Manager.
local AssetIds = {
	Audio = {} :: { [string]: string },
	Images = {} :: { [string]: string },
	Models = {} :: { [string]: string },
}

return table.freeze(AssetIds)
