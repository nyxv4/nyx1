-- NIGHTMARK — EffectsController.
-- Renders world-space combat effects for ALL players' shots:
-- tracers, impact sparks, muzzle flashes. The local player's own shots are
-- drawn by WeaponController (no double-render).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)

local EffectsController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

local CYAN = Color3.fromRGB(34, 211, 238)

-- ===== Tracer =====

local function makeTracer(origin, hitPos, color)
	local dist = (hitPos - origin).Magnitude
	if dist < 1 then return end
	local mid = (origin + hitPos) / 2

	local beam = Instance.new("Part")
	beam.Name = "Tracer"
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Material = Enum.Material.Neon
	beam.Color = color or CYAN
	beam.Transparency = 0.35
	beam.Size = Vector3.new(0.12, 0.12, dist)
	beam.CFrame = CFrame.lookAt(mid, hitPos)
	beam.Parent = workspace

	-- Fade out quickly
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > 0.12 then
			beam:Destroy()
			conn:Disconnect()
		else
			beam.Transparency = 0.35 + (t / 0.12) * 0.65
		end
	end)
end

-- ===== Impact =====

local function makeImpact(pos, normal)
	-- Small spark burst using a quick particle emitter on a tiny part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(pos)
	p.Parent = workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Color = ColorSequence.new(CYAN)
	pe.Size = NumberSequence.new(0.15, 0)
	pe.Lifetime = NumberRange.new(0.15, 0.3)
	pe.Speed = NumberRange.new(4, 9)
	pe.SpreadAngle = Vector2.new(60, 60)
	pe.Rate = 0
	pe.Parent = p
	pe:Emit(8)

	Debris:AddItem(p, 0.5)
end

-- ===== Muzzle flash (on other players' characters) =====

local function makeMuzzleFlash(shooter, weaponId)
	local char = shooter.Character
	if not char then return end
	local head = char:FindFirstChild("Head")
	if not head then return end

	local flash = Instance.new("Part")
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 220, 140)
	flash.Size = Vector3.new(0.6, 0.6, 0.6)
	flash.Transparency = 0.3
	flash.CFrame = head.CFrame * CFrame.new(0.8, 0.2, -1)
	flash.Parent = workspace
	Debris:AddItem(flash, 0.06)
end

-- ===== Wiring =====

local remotes = Remotes.GetFolder()
if remotes then
	remotes.TracerEffect.OnClientEvent:Connect(function(origin, hitPos, color)
		-- Skip our own shots (WeaponController renders them locally)
		local head = player.Character and player.Character:FindFirstChild("Head")
		if head and (origin - head.Position).Magnitude < 8 then
			return
		end
		makeTracer(origin, hitPos, color)
	end)

	remotes.ImpactEffect.OnClientEvent:Connect(function(pos, normal)
		makeImpact(pos, normal)
	end)

	remotes.MuzzleFlash.OnClientEvent:Connect(function(shooter, weaponId)
		if shooter == player then return end
		makeMuzzleFlash(shooter, weaponId)
	end)
end

return EffectsController
