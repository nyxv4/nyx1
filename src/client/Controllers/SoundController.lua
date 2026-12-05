-- NIGHTMARK — SoundController (client).
-- Central audio playback. Weapon shots are positional (3D) at the muzzle;
-- UI/gameplay stingers are 2D. All IDs live in SoundConfig for easy swaps.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SoundConfig = require(ReplicatedStorage.Nightmark.Config.SoundConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)

local SoundController = {}

local player = Players.LocalPlayer

local function play2D(soundId, volume, pitch)
	if not soundId then return end
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 0.5
	s.PlaybackSpeed = pitch or 1
	s.Parent = SoundService
	s:Play()
	s.Ended:Connect(function() s:Destroy() end)
	task.delay(10, function() if s.Parent then s:Destroy() end end)
end

local function playAt(soundId, position, volume, maxDistance)
	if not soundId then return end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.CFrame = CFrame.new(position)
	holder.Parent = workspace

	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 0.5
	s.RollOffMaxDistance = maxDistance or 120
	s.Parent = holder
	s:Play()
	s.Ended:Connect(function() holder:Destroy() end)
	task.delay(10, function() if holder.Parent then holder:Destroy() end end)
end

function SoundController.PlayShot(weaponId, position, isSelf)
	local def = WeaponConfig.Get(weaponId or "")
	local catKey = def and ("shot_" .. def.category) or "shot_AR"
	local id = SoundConfig.Weapons[catKey] or SoundConfig.Weapons.shot_AR
	local vol = (SoundConfig.Volume.shot or 0.5) * (def and (def.category == "SNIPER" and 1.3 or 1) or 1)
	if isSelf then
		play2D(id, vol, 1 + math.random() * 0.05 - 0.025)
	else
		playAt(id, position or Vector3.zero, vol, 150)
	end
end

function SoundController.PlayReload()
	play2D(SoundConfig.Ids.reload, SoundConfig.Volume.reload, 1)
end

function SoundController.PlayHitmarker(headshot)
	play2D(SoundConfig.Ids.hitmarker, SoundConfig.Volume.hitmarker, headshot and 1.15 or 1)
end

function SoundController.PlayKill()
	play2D(SoundConfig.Ids.kill, SoundConfig.Volume.kill, 1)
end

function SoundController.PlayMarked()
	play2D(SoundConfig.Ids.marked, SoundConfig.Volume.marked, 1)
end

function SoundController.PlayUI()
	play2D(SoundConfig.Ids.uiClick, SoundConfig.Volume.ui, 1.1)
end

function SoundController.PlayMatchStart()
	play2D(SoundConfig.Ids.matchStart, SoundConfig.Volume.matchStart, 1)
end

function SoundController.PlayMatchEnd()
	play2D(SoundConfig.Ids.matchEnd, SoundConfig.Volume.matchEnd, 1)
end

-- ===== Wiring =====

local remotes = Remotes.GetFolder()
if remotes then
	-- Other players' shots: positional audio at their character
	remotes.MuzzleFlash.OnClientEvent:Connect(function(shooter, weaponId)
		if shooter == player then return end
		local char = shooter.Character
		local head = char and char:FindFirstChild("Head")
		SoundController.PlayShot(weaponId, head and head.Position, false)
	end)

	remotes.HitMarker.OnClientEvent:Connect(function(data)
		if typeof(data) == "table" then
			SoundController.PlayHitmarker(data.headshot)
			if data.killed then SoundController.PlayKill() end
		end
	end)

	remotes.MarkedChanged.OnClientEvent:Connect(function()
		SoundController.PlayMarked()
	end)

	remotes.MatchState.OnClientEvent:Connect(function(data)
		if typeof(data) == "table" then
			if data.state == "Live" then SoundController.PlayMatchStart() end
		end
	end)

	remotes.MatchEnd.OnClientEvent:Connect(function()
		SoundController.PlayMatchEnd()
	end)
end

return SoundController
