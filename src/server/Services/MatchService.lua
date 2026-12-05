-- NIGHTMARK — MatchService.
-- Owns the match state machine, teams, spawns, bounty/marked scoring,
-- eliminations, rewards and XP. WeaponService calls into this; this service
-- never calls back into WeaponService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local BountyConfig = require(ReplicatedStorage.Nightmark.Config.BountyConfig)
local MapConfig = require(ReplicatedStorage.Nightmark.Config.MapConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local MatchService = {}

-- ===== Lobby (built immediately at server start) =====
-- Players spawn in the lobby between matches. The match map builds lazily.
local LobbyBuilder
do
	local mapsFolder = script.Parent.Parent and script.Parent.Parent:FindFirstChild("Maps")
	local mod = mapsFolder and mapsFolder:FindFirstChild("LobbyBuilder")
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			LobbyBuilder = m
			local okBuild, err = pcall(m.build)
			if not okBuild then warn("[MatchService] Lobby build failed:", err) end
		end
	end
end

local function getLobbySpawns()
	if LobbyBuilder and LobbyBuilder.GetSpawnCFrames then
		return LobbyBuilder.GetSpawnCFrames()
	end
	return {}
end

local function teleportToLobby(player)
	local char = player.Character
	local spawns = getLobbySpawns()
	if char and #spawns > 0 then
		char:PivotTo(spawns[math.random(#spawns)])
	end
end

-- ===== State =====
local State = "Lobby" -- Lobby | Countdown | Live | Ended
local ModeId = GameConfig.DefaultMode
local votes = {}      -- [player] = modeId
local ready = {}      -- [player] = true

local matchStartTime = 0
local timeLeft = GameConfig.MatchDuration
local markHolder = nil
local markSince = 0

-- [player] = { bounty = n, deaths = n, eliminations = n, banked = n, team = n|nil }
local playerStats = {}
local teams = {} -- [teamId] = { players = {}, bounty = n }
local aimingState = {} -- [player] = bool, fed by AimingUpdate remote

local function modeDef()
	return GameConfig.Modes[ModeId] or GameConfig.Modes[GameConfig.DefaultMode]
end

function MatchService.GetState() return State end
function MatchService.IsLive() return State == "Live" end

function MatchService.GetTeam(player)
	local st = playerStats[player]
	return st and st.team or nil
end

function MatchService.GetBounty(player)
	local st = playerStats[player]
	return st and st.bounty or BountyConfig.StartBounty
end

function MatchService.IsMarked(player)
	return markHolder == player
end

function MatchService.AreEnemies(a, b)
	if a == b then return false end
	local ta, tb = MatchService.GetTeam(a), MatchService.GetTeam(b)
	if ta == nil and tb == nil then return true end -- FFA: everyone is an enemy
	if ta == nil or tb == nil then return true end
	return ta ~= tb
end

function MatchService.IsAiming(player)
	return aimingState[player] == true
end

-- ===== Helpers =====

local function broadcastState()
	local scores = {}
	if modeDef().teamSize and modeDef().teamSize > 1 then
		for tid, t in pairs(teams) do
			scores[tid] = { bounty = t.bounty, players = #t.players }
		end
	else
		for p, st in pairs(playerStats) do
			scores[p.UserId] = { bounty = st.bounty, eliminations = st.eliminations }
		end
	end
	local readyCount = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if ready[p] then readyCount += 1 end
	end
	Remotes.Get("MatchState"):FireAllClients({
		state = State,
		timeLeft = math.max(0, timeLeft),
		mode = ModeId,
		modeName = modeDef().displayName,
		scores = scores,
		playerCount = #Players:GetPlayers(),
		readyCount = readyCount,
	})
end

local function notifyAll(text, kind)
	Remotes.Get("Notify"):FireAllClients(text, kind or "info")
end

local function getMapFolder()
	local mapName = MapConfig.ActiveMap
	local folder = workspace:FindFirstChild("NightmarkMap")
	if folder then return folder end
	-- Build the map on first use
	-- Maps folder is a child of the NightmarkServer init script
	local serverScript = script.Parent.Parent -- Services -> NightmarkServer
	local mapsFolder = serverScript and serverScript:FindFirstChild("Maps")
	local builderModule = mapsFolder and mapsFolder:FindFirstChild(MapConfig.Maps[mapName].builder)
	if builderModule then
		local ok, builder = pcall(require, builderModule)
		if ok and builder.build then
			local ok2, err = pcall(builder.build)
			if not ok2 then warn("[MatchService] Map build failed:", err) end
		else
			warn("[MatchService] Map builder failed to load:", builder)
		end
		return workspace:FindFirstChild("NightmarkMap")
	end
	return nil
end

local function spawnPointsFor(player)
	local folder = getMapFolder()
	if not folder then return {} end
	local def = modeDef()
	local container
	if def.teamSize and def.teamSize > 1 then
		local st = playerStats[player]
		container = folder:FindFirstChild(st and ("Team" .. tostring(st.team)) or "TeamA")
	else
		container = folder:FindFirstChild("FFA") or folder:FindFirstChild("TeamA")
	end
	if not container then return {} end
	local points = {}
	for _, d in ipairs(container:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(points, d.CFrame + Vector3.new(0, 3, 0))
		end
	end
	return points
end

-- Pick spawn farthest from living enemies (spawn-camp prevention).
local function pickSpawn(player)
	local points = spawnPointsFor(player)
	if #points == 0 then return nil end
	local best, bestDist = points[1], -1
	for _, cf in ipairs(points) do
		local minEnemyDist = math.huge
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other.Character and MatchService.AreEnemies(player, other) then
				local head = other.Character:FindFirstChild("Head")
				if head then
					minEnemyDist = math.min(minEnemyDist, (head.Position - cf.Position).Magnitude)
				end
			end
		end
		if minEnemyDist > bestDist then
			bestDist = minEnemyDist
			best = cf
		end
	end
	return best
end

local function teleportToSpawn(player)
	local char = player.Character
	local cf = pickSpawn(player)
	if char and cf then
		char:PivotTo(cf)
		char:SetAttribute("SpawnProtectedUntil", workspace:GetServerTimeNow() + GameConfig.SpawnProtection)
	end
end

local function respawnPlayer(player)
	if player.Character then
		player.Character:Destroy()
	end
	player:LoadCharacter()
end

-- ===== Bounty / Marked =====

local function recomputeMark(exclude)
	local best, bestBounty = nil, -1
	for p, st in pairs(playerStats) do
		if p ~= exclude and p.Parent and st.bounty > bestBounty then
			bestBounty = st.bounty
			best = p
		end
	end
	if best ~= markHolder then
		markHolder = best
		markSince = workspace:GetServerTimeNow()
		if best then
			Remotes.Get("MarkedChanged"):FireAllClients(best.Name, bestBounty)
		end
	end
end

local function awardBounty(player, amount, reason)
	local st = playerStats[player]
	if not st then return end
	st.bounty = math.clamp(st.bounty + amount, 0, BountyConfig.BountyCap)
	-- Add to team score
	if st.team then
		local t = teams[st.team]
		if t then t.bounty += amount end
	end
	Remotes.Get("BountyUpdate"):FireClient(player, {
		bounty = st.bounty,
		isMarked = markHolder == player,
	})
	if reason == "kill" or reason == "markedKill" then
		recomputeMark()
	end
end

-- ===== Elimination =====

function MatchService.OnElimination(killer, victim, weaponId, headshot)
	local vStats = playerStats[victim]
	if not vStats then return end

	local wname = "WORLD"
	local weaponDef = WeaponConfig.Get(weaponId or "")
	if weaponDef then wname = weaponDef.displayName end

	-- Kill feed
	local killerName = killer and killer.Name or "WORLD"
	Remotes.Get("KillFeed"):FireAllClients({
		killer = killerName,
		victim = victim.Name,
		weapon = wname,
		headshot = headshot == true,
		marked = markHolder == victim,
	})

	if killer and killer ~= victim then
		local kStats = playerStats[killer]
		if kStats then
			kStats.eliminations += 1
			local wasMarked = markHolder == victim
			local gain = BountyConfig.KillBountyGain + (wasMarked and BountyConfig.MarkedKillMultiplier * 40 or 0)
			awardBounty(killer, gain, wasMarked and "markedKill" or "kill")
			if wasMarked then
				kStats.banked += vStats.bounty * BountyConfig.MarkedKillMultiplier
				Remotes.Get("Notify"):FireAllClients(
					string.format("%s BANKED %s's bounty of %d!", killer.Name, victim.Name, vStats.bounty),
					"marked")
			end
			-- Hitmarker: killed + headshot
			Remotes.Get("HitMarker"):FireClient(killer, { killed = true, headshot = headshot == true })
		end
	end

	-- Victim reset
	vStats.deaths += 1
	vStats.bounty = BountyConfig.StartBounty
	Remotes.Get("BountyUpdate"):FireClient(victim, { bounty = vStats.bounty, isMarked = false })

	-- Persist stats to profile
	local profile = DataService.Get(victim)
	if profile and profile.stats then
		profile.stats.deaths += 1
	end
	if killer and killer ~= victim then
		local kprofile = DataService.Get(killer)
		if kprofile and kprofile.stats then
			kprofile.stats.eliminations += 1
		end
	end

	-- Respawn is handled uniformly by the Humanoid.Died handler in
	-- onCharacterAdded — OnElimination only records stats/credits.

	recomputeMark()
	checkWinCondition()
end

-- ===== Match flow =====

local function resetPlayerStats()
	playerStats = {}
	teams = {}
	markHolder = nil
	votes = {}
	ready = {}
end

local function assignTeams()
	local def = modeDef()
	local list = Players:GetPlayers()
	table.sort(list, function(a, b) return a.UserId < b.UserId end)

	if def.teamSize and def.teamSize > 1 then
		-- Two teams, snake-ish: alternate by shuffled order
		local order = {}
		for i = #list, 2, -1 do
			local j = math.random(i)
			order[i], order[j] = order[j], order[i]
		end
		teams[1] = { players = {}, bounty = 0 }
		teams[2] = { players = {}, bounty = 0 }
		for i, p in ipairs(order) do
			local t = (i % 2 == 1) and 1 or 2
			playerStats[p] = {
				bounty = BountyConfig.StartBounty,
				deaths = 0, eliminations = 0, banked = 0, team = t,
			}
			table.insert(teams[t].players, p)
		end
	else
		-- FFA
		for _, p in ipairs(list) do
			playerStats[p] = {
				bounty = BountyConfig.StartBounty,
				deaths = 0, eliminations = 0, banked = 0, team = nil,
			}
		end
	end
end

local function endMatch()
	State = "Ended"
	timeLeft = 0

	-- Determine winner(s)
	local winnerName = "Nobody"
	local bestScore = -1
	if modeDef().teamSize and modeDef().teamSize > 1 then
		for tid, t in pairs(teams) do
			if t.bounty > bestScore then
				bestScore = t.bounty
				winnerName = "TEAM " .. tid
			end
		end
	else
		for p, st in pairs(playerStats) do
			if st.bounty > bestScore then
				bestScore = st.bounty
				winnerName = p.Name
			end
		end
	end

	-- Rewards
	for p, st in pairs(playerStats) do
		local profile = DataService.Get(p)
		if profile and profile.stats then
			profile.stats.matchesPlayed += 1
			local isWinner = false
			if modeDef().teamSize and modeDef().teamSize > 1 then
				isWinner = st.team ~= nil and teams[st.team] ~= nil and teams[st.team].bounty == bestScore
			else
				isWinner = st.bounty == bestScore
			end
			if isWinner then profile.stats.matchesWon += 1 end

			local chips = GameConfig.RewardParticipation
				+ st.eliminations * GameConfig.RewardPerElimination
				+ math.floor(st.banked / 10) * GameConfig.RewardPerBountyClaimed
			if isWinner then chips += GameConfig.RewardWin end
			profile.chips += chips

			local xp = GameConfig.XPPerMatch + st.eliminations * GameConfig.XPPerElimination
			if isWinner then xp += GameConfig.XPWinBonus end
			profile.xp += xp
			-- Simple level curve: level = 1 + floor(xp / 1000)
			profile.level = 1 + math.floor(profile.xp / 1000)

			profile.stats.bountiesClaimed += math.floor(st.banked / 10)

			Remotes.Get("MatchEnd"):FireClient(p, {
				winner = winnerName,
				chips = chips,
				xp = xp,
				eliminations = st.eliminations,
				isWinner = isWinner,
			})
		end
	end

	notifyAll("MATCH OVER — " .. winnerName .. " wins!", "match")
	broadcastState()

	-- Return everyone to the lobby after the results beat
	task.delay(8, function()
		for _, p in ipairs(Players:GetPlayers()) do
			teleportToLobby(p)
		end
	end)

	-- Return to the ready queue after intermission (players must re-ready)
	task.delay(GameConfig.IntermissionDuration, function()
		State = "Lobby"
		for p in pairs(ready) do ready[p] = nil end
		for p in pairs(votes) do votes[p] = nil end
		broadcastState()
	end)
end

function checkWinCondition()
	if State ~= "Live" then return end
	local cap = BountyConfig.MatchBountyCap
	if modeDef().teamSize and modeDef().teamSize > 1 then
		for tid, t in pairs(teams) do
			if t.bounty >= cap then
				endMatch()
				return
			end
		end
	else
		for _, st in pairs(playerStats) do
			if st.bounty >= cap then
				endMatch()
				return
			end
		end
	end
end

local function startLive()
	State = "Live"
	matchStartTime = workspace:GetServerTimeNow()
	timeLeft = GameConfig.MatchDuration
	markHolder = nil
	recomputeMark()
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			teleportToSpawn(p)
			local hum = p.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum.Health = GameConfig.MaxHealth end
		end
	end
	notifyAll("MATCH START — " .. modeDef().displayName, "match")
	broadcastState()
end

local function startCountdown()
	resetPlayerStats()
	ModeId = pickMode()
	assignTeams()
	State = "Countdown"
	local t = GameConfig.LobbyCountdown
	timeLeft = t
	notifyAll("Match starting in " .. t .. "s — mode vote closes", "info")
	broadcastState()

	-- Countdown loop
	task.spawn(function()
		while t > 0 and State == "Countdown" do
			task.wait(1)
			t -= 1
			timeLeft = t
			broadcastState()
		end
		if State == "Countdown" and #Players:GetPlayers() >= GameConfig.MinPlayersToStart then
			startLive()
		else
			State = "Lobby"
			broadcastState()
		end
	end)
end

-- Mode selection: majority vote, fallback default.
function pickMode()
	local counts = {}
	for _, m in pairs(GameConfig.Modes) do counts[m.displayName] = 0 end
	-- votes keyed by modeId
	for _, modeIdVoted in pairs(votes) do
		local def = GameConfig.Modes[modeIdVoted]
		if def then counts[def.displayName] += 1 end
	end
	local best, bestCount = GameConfig.DefaultMode, -1
	for modeIdVoted, def in pairs(GameConfig.Modes) do
		if counts[def.displayName] > bestCount then
			bestCount = counts[def.displayName]
			best = modeIdVoted
		end
	end
	return best
end

-- ===== Public API =====

function MatchService.SetModeVote(player, modeId)
	if GameConfig.Modes[modeId] then
		votes[player] = modeId
	end
end

function MatchService.SetReady(player)
	ready[player] = not ready[player]
end

function MatchService.RequestRespawn(player)
	if State ~= "Live" then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		respawnPlayer(player)
	end
end

-- ===== Loops =====

-- Match timer + mark rotation
task.spawn(function()
	while true do
		task.wait(1)
		if State == "Live" then
			timeLeft -= 1
			-- Force mark rotation after MarkDuration: hand mark to next-highest bounty
			if markHolder and workspace:GetServerTimeNow() - markSince > BountyConfig.MarkDuration then
				recomputeMark(markHolder)
			end
			if timeLeft <= 0 then
				endMatch()
			end
		end
		broadcastState() -- every second in every state (queue counts, timers)
	end
end)

-- Player lifecycle
task.spawn(function()
	while true do
		task.wait(1)
		if #Players:GetPlayers() < GameConfig.MinPlayersToStart and (State == "Live" or State == "Countdown") then
			-- Not enough players: end gracefully
			if State == "Live" then endMatch() end
			State = "Lobby"
			resetPlayerStats()
			broadcastState()
		end
	end
end)

local function onPlayerAdded(player)
	playerStats[player] = playerStats[player] or {
		bounty = BountyConfig.StartBounty,
		deaths = 0, eliminations = 0, banked = 0, team = nil,
	}
	task.delay(2, broadcastState)
end

local function onPlayerRemoving(player)
	playerStats[player] = nil
	votes[player] = nil
	ready[player] = nil
	aimingState[player] = nil
end

local function onAimingUpdate(player, payload)
	if typeof(payload) == "table" then
		aimingState[player] = payload.isAiming == true
	end
end

local remotesFolder = Remotes.GetFolder()
if remotesFolder then
	remotesFolder.AimingUpdate.OnServerEvent:Connect(onAimingUpdate)
end

local function onCharacterAdded(player, char)
	char:SetAttribute("SpawnProtectedUntil", workspace:GetServerTimeNow() + GameConfig.SpawnProtection)
	local hum = char:WaitForChild("Humanoid", 5)
	if not hum then return end
	hum.MaxHealth = GameConfig.MaxHealth
	hum.Health = GameConfig.MaxHealth
	hum.Died:Connect(function()
		-- Single respawn path for ALL deaths (combat and edge cases).
		task.delay(GameConfig.RespawnTime, function()
			if player.Parent then
				respawnPlayer(player)
			end
		end)
	end)

	-- Position the character based on match state.
	-- During Live this also covers respawns (LoadCharacter -> CharacterAdded).
	task.defer(function()
		if not player.Parent or not player.Character then return end
		if State == "Live" then
			teleportToSpawn(player)
		elseif State ~= "Ended" then
			teleportToLobby(player)
		end
	end)
end
Players.PlayerAdded:Connect(function(p)
	onPlayerAdded(p)
	p.CharacterAdded:Connect(function(c) onCharacterAdded(p, c) end)
	if p.Character then onCharacterAdded(p, p.Character) end
end)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayerAdded(p)
	p.CharacterAdded:Connect(function(c) onCharacterAdded(p, c) end)
	if p.Character then onCharacterAdded(p, p.Character) end
end

-- Ready-gated match start: countdown begins when enough players are ready.
-- In Studio, a single ready player is enough for solo testing.
task.spawn(function()
	while true do
		task.wait(1)
		if State == "Lobby" and #Players:GetPlayers() > 0 then
			local playerCount = #Players:GetPlayers()
			local required = RunService:IsStudio() and 1
				or math.min(GameConfig.MinPlayersToStart, math.max(playerCount, 1))
			local readyCount = 0
			for _, p in ipairs(Players:GetPlayers()) do
				if ready[p] then readyCount += 1 end
			end
			if readyCount >= required then
				startCountdown()
			end
		end
	end
end)

-- Void guard: anyone who falls out of the world is recovered.
task.spawn(function()
	while true do
		task.wait(1)
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp.Position.Y < -80 then
				if State == "Live" then
					teleportToSpawn(p)
				else
					teleportToLobby(p)
				end
			end
		end
	end
end)

return MatchService
