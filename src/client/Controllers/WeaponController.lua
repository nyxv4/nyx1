-- NIGHTMARK — WeaponController.
-- First-person viewmodel (built procedurally per weapon), firing input,
-- recoil, reload/switch animations, tracers and muzzle flash for own shots.
-- Damage/ammo authority lives on the server; this is presentation + input.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Nightmark.Config.WeaponConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)
local FPSController = require(script.Parent.FPSController)
local SoundController = require(script.Parent.SoundController)

local WeaponController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local profile = nil -- cached from ProfileUpdate
local equipped = { primary = "K7", secondary = "P9" }
local slot = "primary"
local weaponId = "K7"

-- Local ammo mirror (server AmmoUpdate is authoritative; we predict -1 per shot)
local ammo = {} -- [weaponId] = { mag, reserve, reloadingUntil }

local viewmodel = nil -- Model in workspace, local-only
local muzzle = nil
local fireHeld = false
local reloading = false
local reloadEndsAt = 0
local switchEndsAt = 0
local inspectT = 0

local swayT = 0
local bobT = 0
local recoilKick = 0 -- viewmodel positional kick

-- Forward declarations (assigned below; referenced by fireOnce)
local startReload, spawnMuzzleFlash, spawnTracer

-- ===== Helpers =====

local function currentDef()
	return WeaponConfig.Get(weaponId)
end

local function ammoState()
	if not ammo[weaponId] then
		local def = currentDef()
		ammo[weaponId] = {
			mag = def and def.magSize or 0,
			reserve = def and def.reserveAmmo or 0,
			reloadingUntil = 0,
		}
	end
	return ammo[weaponId]
end

function WeaponController.GetProfile() return profile end
function WeaponController.GetWeaponId() return weaponId end
function WeaponController.GetAmmo()
	local a = ammoState()
	local def = currentDef()
	return {
		mag = a.mag,
		reserve = a.reserve,
		reloading = os.clock() < a.reloadingUntil,
		weaponId = weaponId,
		weaponName = def and def.displayName or weaponId,
	}
end
function WeaponController.GetEquipped()
	return equipped, slot
end

-- ===== Viewmodel construction =====

local function vmPart(size, cf, color, material, vm)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material or Enum.Material.Metal
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = vm
	return p
end

local function buildViewmodel(id)
	if viewmodel then viewmodel:Destroy() end
	local def = WeaponConfig.Get(id)
	if not def then return end

	local accent = def.tracerColor or Color3.fromRGB(120, 220, 255)
	local body = Color3.fromRGB(28, 30, 42)
	local grip = Color3.fromRGB(18, 18, 24)

	local vm = Instance.new("Model")
	vm.Name = "NightmarkViewmodel"

	-- Receiver
	local receiver = vmPart(Vector3.new(0.28, 0.3, 1.0), CFrame.new(0, 0, -0.4), body, Enum.Material.Metal, vm)
	receiver.Name = "Receiver"
	-- Barrel
	local barrel = vmPart(Vector3.new(0.12, 0.12, 0.7), CFrame.new(0, 0.02, -1.2), Color3.fromRGB(15, 15, 20), Enum.Material.Metal, vm)
	barrel.Name = "Barrel"
	-- Magazine
	local mag = vmPart(Vector3.new(0.16, 0.4, 0.2), CFrame.new(0, -0.32, -0.35) * CFrame.Angles(math.rad(15), 0, 0), grip, Enum.Material.Metal, vm)
	mag.Name = "Magazine"
	-- Stock
	vmPart(Vector3.new(0.24, 0.26, 0.5), CFrame.new(0, -0.02, 0.35), grip, Enum.Material.Metal, vm).Name = "Stock"
	-- Accent strip (glows with weapon identity color)
	local strip = vmPart(Vector3.new(0.3, 0.05, 0.6), CFrame.new(0, 0.18, -0.4), accent, Enum.Material.Neon, vm)
	strip.Name = "Accent"
	-- Front sight post
	vmPart(Vector3.new(0.04, 0.14, 0.04), CFrame.new(0, 0.2, -1.0), body, Enum.Material.Metal, vm).Name = "Sight"

	-- Category-specific silhouette tweaks
	if def.category == "SNIPER" or def.category == "MARKSMAN" then
		-- scope
		local scope = vmPart(Vector3.new(0.14, 0.14, 0.5), CFrame.new(0, 0.32, -0.5), Color3.fromRGB(10, 10, 14), Enum.Material.Metal, vm)
		scope.Name = "Scope"
		vmPart(Vector3.new(0.16, 0.16, 0.1), CFrame.new(0, 0.32, -0.78), accent, Enum.Material.Neon, vm)
	elseif def.category == "SHOTGUN" then
		barrel.Size = Vector3.new(0.16, 0.16, 0.9)
		barrel.CFrame = CFrame.new(0, 0.02, -1.35)
	elseif def.category == "PISTOL" then
		receiver.Size = Vector3.new(0.24, 0.26, 0.5)
		mag.Size = Vector3.new(0.14, 0.3, 0.16)
	end

	-- Muzzle reference part (invisible, at barrel tip)
	local mz = vmPart(Vector3.new(0.05, 0.05, 0.05), CFrame.new(0, 0.02, -1.65), accent, Enum.Material.Neon, vm)
	mz.Name = "Muzzle"
	mz.Transparency = 1
	muzzle = mz

	vm.Parent = workspace
	viewmodel = vm
end

local function setEquippedFromProfile()
	if not profile then return end
	equipped.primary = profile.equippedPrimary or "K7"
	equipped.secondary = profile.equippedSecondary or "P9"
	-- Ensure current slot weapon is owned
	local wid = equipped[slot]
	if not profile.ownedWeapons[wid] then
		slot = "primary"
		wid = equipped.primary
	end
	weaponId = wid
	FPSController.State.adsFov = (currentDef() and currentDef().adsFov) or 55
	buildViewmodel(weaponId)
end

local function switchSlot(newSlot)
	if newSlot ~= "primary" and newSlot ~= "secondary" then return end
	if newSlot == slot then return end
	local wid = equipped[newSlot]
	if not wid then return end
	slot = newSlot
	weaponId = wid
	reloading = false
	switchEndsAt = os.clock() + 0.35
	FPSController.State.adsFov = (currentDef() and currentDef().adsFov) or 55
	buildViewmodel(weaponId)
	-- Server pushes AmmoUpdate for the newly equipped weapon via SwitchSlot
end

-- ===== Firing =====

local function fireOnce()
	local def = currentDef()
	if not def then return end
	local a = ammoState()
	if reloading or os.clock() < switchEndsAt then return end
	if os.clock() < a.reloadingUntil then return end
	if a.mag <= 0 then
		startReload()
		return
	end

	-- Predictive local ammo decrement (server will confirm via AmmoUpdate)
	a.mag -= 1

	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head then return end

	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector

	local r = Remotes.Get("FireWeapon")
	if r then
		r:FireServer({
			weaponId = weaponId,
			origin = origin,
			direction = direction,
		})
	end

	-- Local feedback
	FPSController.AddRecoil(def.recoil, def.recoilYaw)
	recoilKick = math.min(recoilKick + 0.06, 0.25)
	spawnMuzzleFlash()
	spawnTracer(def)
	SoundController.PlayShot(weaponId, camera.CFrame.Position, true)
end

startReload = function()
	local def = currentDef()
	if not def then return end
	local a = ammoState()
	if a.mag >= def.magSize or a.reserve <= 0 then return end
	if os.clock() < a.reloadingUntil then return end

	a.reloadingUntil = os.clock() + def.reloadTime
	reloading = true
	reloadEndsAt = os.clock() + def.reloadTime

	local r = Remotes.Get("ReloadWeapon")
	if r then r:FireServer() end
	SoundController.PlayReload()
end
WeaponController.StartReload = startReload
WeaponController.TryFire = fireOnce

spawnMuzzleFlash = function()
	if not muzzle then return end
	local flash = Instance.new("Part")
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 210, 120)
	flash.Size = Vector3.new(0.5, 0.5, 0.5)
	flash.Transparency = 0.4
	flash.CFrame = muzzle.CFrame
	flash.Parent = workspace
	Debris:AddItem(flash, 0.05)
end

spawnTracer = function(def)
	-- Cosmetic client-side raycast for the visual tracer endpoint
	local origin = muzzle and muzzle.Position or camera.CFrame.Position
	local direction = camera.CFrame.LookVector
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, viewmodel }
	local result = workspace:Raycast(origin, direction * (def.range or 500), params)
	local endPos = result and result.Position or (origin + direction * (def.range or 500))

	local dist = (endPos - origin).Magnitude
	if dist < 0.5 then return end
	local mid = (origin + endPos) / 2
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = def.tracerColor or Color3.new(1, 1, 1)
	beam.Transparency = 0.3
	beam.Size = Vector3.new(0.1, 0.1, dist)
	beam.CFrame = CFrame.lookAt(mid, endPos)
	beam.Parent = workspace
	Debris:AddItem(beam, 0.1)
end

-- ===== Input =====

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		fireHeld = true
		fireOnce()
	elseif input.KeyCode == Enum.KeyCode.R then
		startReload()
	elseif input.KeyCode == Enum.KeyCode.Alpha1 then
		switchSlot("primary")
	elseif input.KeyCode == Enum.KeyCode.Alpha2 then
		switchSlot("secondary")
	elseif input.KeyCode == Enum.KeyCode.Q then
		switchSlot(slot == "primary" and "secondary" or "primary")
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		fireHeld = false
	end
end)

-- Auto fire loop
RunService.Heartbeat:Connect(function()
	local def = currentDef()
	if fireHeld and def and def.auto and not reloading then
		local a = ammoState()
		local minInterval = 60 / math.max(def.fireRate, 1)
		local last = a.lastLocalShot or 0
		if os.clock() - last >= minInterval * 0.95 and os.clock() >= a.reloadingUntil then
			a.lastLocalShot = os.clock()
			fireOnce()
		end
	end
	-- Clear reloading flag when timer done
	if reloading and os.clock() >= reloadEndsAt then
		reloading = false
	end
end)

-- ===== Viewmodel animation =====

local function updateViewmodel(dt)
	if not viewmodel then return end
	local def = currentDef()
	if not def then return end

	swayT += dt
	bobT += dt

	-- ADS blend from FPSController
	local adsA = FPSController.State.adsAmount

	-- Position: hip offset -> centered ads offset
	local hipPos = Vector3.new(0.55, -0.45, -1.2)
	local adsPos = Vector3.new(0, -0.28, -0.9)
	local basePos = hipPos:Lerp(adsPos, adsA)

	-- Reload dip
	local reloadDip = 0
	local a = ammoState()
	if os.clock() < a.reloadingUntil then
		local t = 1 - (a.reloadingUntil - os.clock()) / def.reloadTime
		reloadDip = math.sin(t * math.pi) * 0.35
	end

	-- Switch raise
	local switchRaise = 0
	if os.clock() < switchEndsAt then
		switchRaise = (switchEndsAt - os.clock()) / 0.35 * 0.4
	end

	-- Bob (walk)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local speed = hum and hum.MoveDirection.Magnitude or 0
	local bobAmp = math.clamp(speed, 0, 1) * (1 - adsA * 0.7)
	local bobX = math.sin(bobT * 8) * 0.015 * bobAmp
	local bobY = math.abs(math.cos(bobT * 8)) * 0.02 * bobAmp

	-- Sway from camera rotation delta (cheap: use look vector change)
	-- Skip heavy sway; small positional sway by time is enough for v1

	recoilKick = math.max(0, recoilKick - dt * 1.2)

	local finalPos = basePos + Vector3.new(bobX, bobY - reloadDip - switchRaise, recoilKick)
	local cf = camera.CFrame * CFrame.new(finalPos)

	-- Subtle rotation: reload tilts mag down
	local tilt = CFrame.new()
	if reloadDip > 0.01 then
		tilt = CFrame.Angles(math.rad(reloadDip * 60), 0, math.rad(reloadDip * 20))
	end
	cf = cf * tilt

	viewmodel:PivotTo(cf)
end

RunService.RenderStepped:Connect(function(dt)
	updateViewmodel(dt)
end)

-- ===== Remote wiring =====

local function onProfileUpdate(p)
	profile = p
	setEquippedFromProfile()
end

local function onAmmoUpdate(data)
	if typeof(data) ~= "table" or not data.weaponId then return end
	ammo[data.weaponId] = {
		mag = data.mag,
		reserve = data.reserve,
		reloadingUntil = data.reloading and (os.clock() + 0.1) or 0,
	}
end

local remotes = Remotes.GetFolder()
if remotes then
	remotes.ProfileUpdate.OnClientEvent:Connect(onProfileUpdate)
	remotes.AmmoUpdate.OnClientEvent:Connect(onAmmoUpdate)
	remotes.Respawned.OnClientEvent:Connect(function()
		reloading = false
		fireHeld = false
		switchEndsAt = 0
	end)
end

-- Initial weapon once character spawns
player.CharacterAdded:Connect(function()
	task.delay(0.5, function()
		if profile then setEquippedFromProfile() end
		local r = Remotes.Get("RequestData")
		if r then r:FireServer() end
	end)
end)

return WeaponController
