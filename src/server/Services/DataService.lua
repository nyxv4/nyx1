-- NIGHTMARK — DataService.
-- Server-authoritative player profiles persisted via DataStoreService.
-- Never trust the client for anything stored here.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)

local DataService = {}
DataService.Profiles = {} -- [Player] = profile table

local store
local storeReady = false

local DEFAULT_PROFILE = {
	chips = 0,
	level = 1,
	xp = 0,
	ownedWeapons = { K7 = true, P9 = true },
	equippedPrimary = "K7",
	equippedSecondary = "P9",
	stats = {
		eliminations = 0,
		deaths = 0,
		matchesPlayed = 0,
		matchesWon = 0,
		bountiesClaimed = 0,
	},
}

local function deepCopy(t)
	local c = {}
	for k, v in pairs(t) do
		c[k] = type(v) == "table" and deepCopy(v) or v
	end
	return c
end

local function mergeDefaults(saved)
	local p = deepCopy(DEFAULT_PROFILE)
	if type(saved) == "table" then
		for k, v in pairs(saved) do
			if type(v) == "table" and type(p[k]) == "table" then
				for k2, v2 in pairs(v) do
					p[k][k2] = v2
				end
			else
				p[k] = v
			end
		end
	end
	return p
end

local function getStore()
	if not storeReady then
		local ok, s = pcall(function()
			return DataStoreService:GetDataStore(GameConfig.DataStoreName)
		end)
		if ok then store = s end
		storeReady = true
	end
	return store
end

function DataService.Load(player)
	local key = "player_" .. player.UserId
	local profile = deepCopy(DEFAULT_PROFILE)
	local s = getStore()
	if s then
		local attempts = RunService:IsStudio() and 1 or 3
		for attempt = 1, attempts do
			local ok, data = pcall(function()
				return s:GetAsync(key)
			end)
			if ok then
				profile = mergeDefaults(data)
				break
			elseif attempt == 3 then
				warn("[DataService] Load failed for", player.Name, data)
			end
			task.wait(1)
		end
	else
		warn("[DataService] DataStore unavailable — running with session-only profile for", player.Name)
	end
	DataService.Profiles[player] = profile
	return profile
end

function DataService.Save(player)
	local profile = DataService.Profiles[player]
	if not profile then return end
	local s = getStore()
	if not s then return end
	local key = "player_" .. player.UserId
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			s:SetAsync(key, profile)
		end)
		if ok then return true end
		if attempt == 3 then
			warn("[DataService] Save failed for", player.Name, err)
		end
		task.wait(1)
	end
	return false
end

function DataService.Get(player)
	return DataService.Profiles[player]
end

-- Push a profile snapshot to the owning client.
function DataService.Push(player)
	local profile = DataService.Profiles[player]
	if profile then
		Remotes.Get("ProfileUpdate"):FireClient(player, profile)
	end
end

local function onPlayerAdded(player)
	DataService.Load(player)
	-- Wait briefly for client remotes, then send profile
	task.spawn(function()
		DataService.Push(player)
	end)
end

local function onPlayerRemoving(player)
	DataService.Save(player)
	DataService.Profiles[player] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Periodic autosave
task.spawn(function()
	while true do
		task.wait(GameConfig.DataSaveInterval)
		for _, player in ipairs(Players:GetPlayers()) do
			DataService.Save(player)
		end
	end
end)

-- Studio safety: DataStore calls throw in Studio without API access.
if RunService:IsStudio() then
	-- Load immediately for test players without datastore dependency
	Players.PlayerAdded:Connect(function(player)
		if not DataService.Profiles[player] then
			task.delay(2, function()
				if player.Parent then DataService.Push(player) end
			end)
		end
	end)
end

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		DataService.Save(player)
	end
end)

return DataService
