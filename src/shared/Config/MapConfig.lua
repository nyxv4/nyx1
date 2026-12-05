-- NIGHTMARK — map registry and spawn data.
-- Maps are built procedurally by server/Maps/<Name>Builder modules and must
-- expose the spawn point names used here.

local MapConfig = {
	ActiveMap = "NeonCrossing",

	Maps = {
		NeonCrossing = {
			displayName = "NEON CROSSING",
			builder = "NeonCrossingBuilder",
			-- Team spawn folders created by the builder under Workspace.NightmarkMap
			teamSpawns = { "TeamA", "TeamB" },
			ffaSpawns = "FFA", -- folder of spawn pads for FFA mode
		},
	},
}

function MapConfig.Get()
	return MapConfig.Maps[MapConfig.ActiveMap]
end

return MapConfig
