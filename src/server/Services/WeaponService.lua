-- NIGHTMARK — WeaponService.
-- Server-authoritative weapon state: ammo, fire rate, reloads, hitscan damage.
-- The client only sends "I fired weapon X" — the server validates timing,
-- ammunition, weapon ownership, applies spread itself, and raycasts for hits.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Utils = require(ReplicatedStorage.Nightmark.Modules.Utils)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local DataService = require(script.Parent.DataService)
local MatchService = require(script.Parent.MatchService)

local WeaponService = {}

-- Per-player runtime weapon state
-- [player] = {
--   slot = "primary"|"secondary",
--   ammo = { [weaponId] = { mag = n, reserve = n, reloadingUntil = t, lastShot = t } }
-- }
local states = {}

local function getState(player)
	return states[player]
end

local function weaponState(player, weaponId)
	local s = states[player]
	if not s then return nil end
	return s.ammo[weaponId]
end

local function equippedWeaponId(player)
	local profile = DataService.Get(player)
	if not profile then return nil end
	local s = states[player]
	if not s then return nil end
	return profile[s.slot == "secondary" and "equippedSecondary" or "equippedPrimary"]
end

local function initAmmoFor(player, weaponId)
	local def = WeaponConfig.Get(weaponId)
	if not def then return nil end
	local s = states[player]
	if not s.ammo[weaponId] then
		s.ammo[weaponId] = {
			mag = def.magSize,
			reserve = def.reserveAmmo,
			reloadingUntil = 0,
			lastShot = 0,
		}
	end
	return s.ammo[weaponId]
end

local function sendAmmo(player)
	local s = states[player]
	local wid = equippedWeaponId(player)
	if not s or not wid then return end
	local a = s.ammo[wid]
	local def = WeaponConfig.Get(wid)
	if a and def then
		Remotes.Get("AmmoUpdate"):FireClient(player, {
			weaponId = wid,
			mag = a.mag,
			reserve = a.reserve,
			reloading = workspace:GetServerTimeNow() < a.reloadingUntil,
		})
	end
end
WeaponService.SendAmmo = sendAmmo

local function characterHead(player)
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	return head
end

-- Returns true if `target` may be damaged by `attacker` right now.
local function canDamage(attacker, target)
	if attacker == target then return false end
	if MatchService.AreEnemies then
		return MatchService.AreEnemies(attacker, target)
	end
	return true
end

local function isSpawnProtected(player)
	local char = player.Character
	if not char then return false end
	local tag = char:GetAttribute("SpawnProtectedUntil")
	if not tag then return false end
	return workspace:GetServerTimeNow() < tag
end

local function applyDamage(attacker, target, damage, weaponId, isHeadshot)
	if not canDamage(attacker, target) then return end
	if isSpawnProtected(target) then return end

	local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end

	-- Mild range falloff is applied by caller via damage amount.
	humanoid:TakeDamage(damage)
	Remotes.Get("DamageDirection"):FireClient(target, attacker and attacker.Character and attacker.Character:GetPivot().Position or Vector3.zero)

	if humanoid.Health <= 0 then
		MatchService.OnElimination(attacker, target, weaponId, isHeadshot)
	end
end

local function onFireWeapon(player, payload)
	-- Client sends a single table: { weaponId, origin, direction }
	if typeof(payload) ~= "table" then return end
	local weaponId, origin, direction = payload.weaponId, payload.origin, payload.direction
	-- ---- Validation ----
	if typeof(weaponId) ~= "string" or typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return end
	if direction.Magnitude < 0.5 or direction.Magnitude > 2 then return end -- unit-ish vector
	if not MatchService.IsLive() then return end

	local profile = DataService.Get(player)
	local s = states[player]
	if not profile or not s then return end
	if equippedWeaponId(player) ~= weaponId then return end -- must be equipped weapon
	if not profile.ownedWeapons[weaponId] then return end

	local def = WeaponConfig.Get(weaponId)
	if not def then return end

	local a = weaponState(player, weaponId)
	if not a then return end
	if workspace:GetServerTimeNow() < a.reloadingUntil then return end
	if a.mag <= 0 then
		-- Auto-prompt reload server-side
		Remotes.Get("Notify"):FireClient(player, "Press R to reload", "info")
		return
	end

	-- Fire rate check (server clock; RPM -> min interval)
	local minInterval = 60 / math.max(def.fireRate, 1)
	local now = workspace:GetServerTimeNow()
	if now - a.lastShot < minInterval * 0.9 then return end -- 10% tolerance
	a.lastShot = now
	a.mag -= 1

	-- ---- Hitscan ----
	local char = player.Character
	local head = characterHead(player)
	if not char or not head then return end

	-- Sanity: claimed origin should be near the player's head
	if (origin - head.Position).Magnitude > 15 then return end

	local lookDir = direction.Unit
	local spread = (MatchService.IsAiming(player) and def.spreadAds or def.spreadHip)

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }

	local pellets = def.pellets or 1
	local tracerRemote = Remotes.Get("TracerEffect")
	local impactRemote = Remotes.Get("ImpactEffect")
	Remotes.Get("MuzzleFlash"):FireAllClients(player, weaponId)

	for _ = 1, pellets do
		local dir = Utils.RandomConeDirection(lookDir, spread)
		local result = workspace:Raycast(origin, dir * def.range, rayParams)
		local endPos = result and result.Position or (origin + dir * def.range)
		tracerRemote:FireAllClients(origin, endPos, def.tracerColor or Color3.new(1, 1, 1))
		if result then
			local hitInstance = result.Instance
			local hitChar = hitInstance and hitInstance:FindFirstAncestorOfClass("Model")
			local hitPlayer = hitChar and Players:GetPlayerFromCharacter(hitChar)
			if hitPlayer and hitPlayer ~= player then
				local isHead = hitInstance.Name == "Head" or hitInstance.Name:find("Head") ~= nil
				local dmg = def.damage * (isHead and def.headMult or 1)
				-- Falloff: linear to 60% at max range
				local dist = (result.Position - origin).Magnitude
				local falloff = 1 - 0.4 * math.clamp(dist / def.range, 0, 1)
				applyDamage(player, hitPlayer, dmg * falloff, weaponId, isHead)
				Remotes.Get("HitMarker"):FireClient(player, { killed = false, headshot = isHead })
			else
				impactRemote:FireAllClients(result.Position, result.Normal)
			end
		end
	end

	-- Ammo UI sync
	sendAmmo(player)
end

local function onReloadWeapon(player)
	local s = states[player]
	local wid = equippedWeaponId(player)
	if not s or not wid then return end
	local def = WeaponConfig.Get(wid)
	local a = weaponState(player, wid)
	if not def or not a then return end
	if a.mag >= def.magSize or a.reserve <= 0 then return end
	if workspace:GetServerTimeNow() < a.reloadingUntil then return end

	a.reloadingUntil = workspace:GetServerTimeNow() + def.reloadTime
	-- Complete reload after duration
	task.delay(def.reloadTime, function()
		if not player.Parent then return end
		local need = def.magSize - a.mag
		local take = math.min(need, a.reserve)
		a.mag += take
		a.reserve -= take
		sendAmmo(player)
	end)
	sendAmmo(player)
end

local function onRequestRespawn(player)
	MatchService.RequestRespawn(player)
end

-- Public: switch equipped slot (client-driven for now, still validated)
function WeaponService.SwitchSlot(player, slot)
	local profile = DataService.Get(player)
	local s = states[player]
	if not profile or not s then return end
	if slot ~= "primary" and slot ~= "secondary" then return end
	-- Must own the weapon in that slot
	local wid = profile[slot == "secondary" and "equippedSecondary" or "equippedPrimary"]
	if not wid or not profile.ownedWeapons[wid] then return end
	s.slot = slot
	initAmmoFor(player, wid)
	sendAmmo(player)
end

-- Lifecycle ---------------------------------------------------------------

local function onCharacterAdded(player, character)
	local s = states[player]
	if not s then return end
	-- Grant spawn protection tag (consumed by MatchService spawn logic)
	character:SetAttribute("SpawnProtectedUntil", workspace:GetServerTimeNow() + GameConfig.SpawnProtection)
	-- Initialize ammo for equipped weapons
	local profile = DataService.Get(player)
	if profile then
		initAmmoFor(player, profile.equippedPrimary)
		initAmmoFor(player, profile.equippedSecondary)
		s.slot = "primary"
		task.delay(0.5, function()
			if player.Parent then sendAmmo(player) end
		end)
	end
end

local function onPlayerAdded(player)
	states[player] = { slot = "primary", ammo = {} }
	player.CharacterAdded:Connect(function(char) onCharacterAdded(player, char) end)
	if player.Character then
		onCharacterAdded(player, player.Character)
	end
end

local function onPlayerRemoving(player)
	states[player] = nil
end

local function onRequestMode(player, modeId)
	MatchService.SetModeVote(player, modeId)
end

local function onRequestReady(player)
	MatchService.SetReady(player)
end

-- Wire remotes
local remotes = Remotes.GetFolder()
if remotes then
	remotes.FireWeapon.OnServerEvent:Connect(onFireWeapon)
	remotes.ReloadWeapon.OnServerEvent:Connect(onReloadWeapon)
	remotes.RequestRespawn.OnServerEvent:Connect(onRequestRespawn)
	remotes.EquipWeapon.OnServerEvent:Connect(function() end) -- handled by EconomyService
	remotes.RequestMode.OnServerEvent:Connect(onRequestMode)
	remotes.RequestReady.OnServerEvent:Connect(onRequestReady)
	remotes.SwitchWeaponSlot.OnServerEvent:Connect(function(player, payload)
		if typeof(payload) == "table" and typeof(payload.slot) == "string" then
			WeaponService.SwitchSlot(player, payload.slot)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	onPlayerAdded(p)
end

return WeaponService
