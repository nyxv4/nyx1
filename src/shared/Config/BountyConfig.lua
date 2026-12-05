-- NIGHTMARK — bounty / marked-target tuning.

local BountyConfig = {
	StartBounty = 100,        -- every player starts here
	KillBountyGain = 40,      -- added to YOUR bounty per elimination
	AssistBountyGain = 10,
	BountyCap = 500,
	MarkDuration = 45,        -- seconds a player can hold the mark before forced rotation
	MarkedKillMultiplier = 3, -- payout multiplier when killing the Marked player
	MarkedOutlineRange = 250, -- studs; outline visible through walls within this range
	MatchBountyCap = 1200,    -- squad/player bounty total that ends the match
}

return BountyConfig
