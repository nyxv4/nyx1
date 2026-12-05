-- NIGHTMARK — audio configuration.
-- SoundIds are Roblox audio assets. VERIFY each plays in Studio
-- (right-click Sound → Play). Swap IDs here if any are moderated.
-- Categories let one gunshot ID serve a whole weapon class.

local SoundConfig = {
	Weapons = {
		shot_AR = "rbxassetid://1112730119",      -- AK-47 gunshot (2s)
		shot_SMG = "rbxassetid://1112730119",
		shot_PISTOL = "rbxassetid://1112730119",
		shot_SHOTGUN = "rbxassetid://1112730119",
		shot_SNIPER = "rbxassetid://1112730119",
		shot_LMG = "rbxassetid://1112730119",
		shot_MARKSMAN = "rbxassetid://1112730119",
	},
	Volume = {
		shot = 0.5,
		reload = 0.6,
		equip = 0.5,
		hitmarker = 0.4,
		headshot = 0.5,
		kill = 0.6,
		marked = 0.7,
		ui = 0.4,
		matchStart = 0.6,
		matchEnd = 0.7,
	},
	Ids = {
		reload = "rbxassetid://5214579647",       -- Reload Sound (1s)
		reload2 = "rbxassetid://8302576808",      -- Pistol Reload (3s)
		hitmarker = "rbxassetid://131961136",     -- generic UI tick (verify)
		kill = "rbxassetid://131961136",
		marked = "rbxassetid://131961136",
		uiClick = "rbxassetid://131961136",
		matchStart = "rbxassetid://131961136",
		matchEnd = "rbxassetid://131961136",
	},
}

return SoundConfig
