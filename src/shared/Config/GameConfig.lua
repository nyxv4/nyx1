-- NIGHTMARK — global game configuration
-- All tuning values for the core experience live here.

local GameConfig = {
	GameName = "NIGHTMARK",
	CurrencyName = "Chips",
	CurrencyIcon = "◆",

	-- Match rules
	MatchDuration = 300,          -- seconds; match ends at timer 0 if no one hits cap
	IntermissionDuration = 15,    -- seconds between matches
	MinPlayersToStart = 2,
	LobbyCountdown = 10,          -- seconds once min players reached

	-- Player
	MaxHealth = 100,
	RespawnTime = 3,
	SpawnProtection = 2,          -- seconds of damage immunity after spawn
	FallDamage = false,           -- arena rules: no fall damage

	-- Movement (units/stud, degrees)
	WalkSpeed = 16,
	SprintSpeed = 22,
	CrouchSpeed = 9,
	SlideSpeed = 34,
	SlideDuration = 0.6,
	SlideCooldown = 4,
	JumpPower = 50,

	-- Team sizes per mode. Mode -> teamSize (nil = FFA)
	Modes = {
		FFA = { displayName = "Bounty FFA", teamSize = 1, maxPlayers = 8 },
		THREES = { displayName = "Bounty 3v3", teamSize = 3, maxPlayers = 6 },
		FOURS = { displayName = "Bounty 4v4", teamSize = 4, maxPlayers = 8 },
	},
	DefaultMode = "FFA",

	-- Reward tuning (Chips)
	RewardParticipation = 20,
	RewardWin = 60,
	RewardPerElimination = 15,
	RewardPerBountyClaimed = 1,   -- 1 chip per bounty point value banked

	-- XP (battle pass progress, Season 1)
	XPPerElimination = 40,
	XPPerMatch = 100,
	XPWinBonus = 150,

	-- Data
	DataStoreName = "Nightmark_PlayerData_v1",
	DataSaveInterval = 120,       -- periodic save
	AutoSaveOnLeave = true,
}

return GameConfig
