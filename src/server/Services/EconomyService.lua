-- NIGHTMARK — EconomyService.
-- The ONLY place Chips enter or leave a profile. Server-authoritative.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local DataService = require(script.Parent.DataService)

local EconomyService = {}

-- Internal: adjust chips. amount may be negative. Returns new balance or nil.
local function adjust(player, amount, reason)
	local profile = DataService.Get(player)
	if not profile then return nil end
	profile.chips = math.max(0, profile.chips + amount)
	return profile.chips
end

function EconomyService.Award(player, amount, reason)
	if amount <= 0 then return end
	local balance = adjust(player, amount, reason)
	if balance then
		Remotes.Get("Notify"):FireClient(player, string.format("+%d %s (%s)", amount, GameConfig.CurrencyName, reason or "reward"), "currency")
		DataService.Push(player)
	end
end

-- Purchase a weapon. Validates ownership + funds server-side.
function EconomyService.PurchaseWeapon(player, weaponId)
	local profile = DataService.Get(player)
	if not profile then return false, "No profile" end
	local def = WeaponConfig.Get(weaponId)
	if not def then return false, "Unknown weapon" end
	if profile.ownedWeapons[weaponId] then return false, "Already owned" end
	if profile.chips < def.unlockCost then return false, "Insufficient Chips" end

	profile.chips -= def.unlockCost
	profile.ownedWeapons[weaponId] = true

	-- Auto-equip into a free slot
	if def.category == "PISTOL" or def.category == "SPECIAL" then
		profile.equippedSecondary = weaponId
	else
		profile.equippedPrimary = weaponId
	end

	Remotes.Get("Notify"):FireClient(player, string.format("Purchased %s", def.displayName), "success")
	DataService.Push(player)
	return true
end

function EconomyService.EquipWeapon(player, weaponId)
	local profile = DataService.Get(player)
	if not profile or not profile.ownedWeapons[weaponId] then return false end
	local def = WeaponConfig.Get(weaponId)
	if not def then return false end
	if def.category == "PISTOL" or def.category == "SPECIAL" then
		profile.equippedSecondary = weaponId
	else
		profile.equippedPrimary = weaponId
	end
	DataService.Push(player)
	return true
end

-- Remote wiring -------------------------------------------------------------

local function onRequestPurchase(player, weaponId)
	if typeof(weaponId) ~= "string" then return end
	local ok, msg = EconomyService.PurchaseWeapon(player, weaponId)
	if not ok then
		Remotes.Get("Notify"):FireClient(player, msg or "Purchase failed", "error")
	end
end

local function onEquipWeapon(player, weaponId)
	if typeof(weaponId) ~= "string" then return end
	EconomyService.EquipWeapon(player, weaponId)
end

local function onRequestData(player)
	DataService.Push(player)
end

local function onPlayerAdded(player)
	-- Push profile once data finishes loading
	task.delay(1, function()
		if player.Parent then DataService.Push(player) end
	end)
end

local remotes = Remotes.GetFolder()
if remotes then
	remotes.RequestPurchase.OnServerEvent:Connect(onRequestPurchase)
	remotes.EquipWeapon.OnServerEvent:Connect(onEquipWeapon)
	remotes.RequestData.OnServerEvent:Connect(onRequestData)
end
Players.PlayerAdded:Connect(onPlayerAdded)

return EconomyService
