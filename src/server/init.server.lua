-- NIGHTMARK server bootstrap.
-- Requires all services; service modules self-wire their remotes on load.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

-- Ensure shared modules are reachable as ReplicatedStorage.Nightmark.*
-- (Rojo places src/shared at ReplicatedStorage.Nightmark per default.project.json)

-- Night-noir lighting preset
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(18, 22, 40)
Lighting.OutdoorAmbient = Color3.fromRGB(30, 36, 64)
Lighting.FogColor = Color3.fromRGB(8, 10, 20)
Lighting.FogStart = 60
Lighting.FogEnd = 320
Lighting.ColorShift_Top = Color3.fromRGB(60, 80, 140)
Lighting.EnvironmentDiffuseScale = 0.6
Lighting.EnvironmentSpecularScale = 0.8

-- Disable default health regen behavior quirks: keep characters on foot
local StarterPlayer = game:GetService("StarterPlayer")
pcall(function()
	StarterPlayer.CharacterUseJumpPower = true
end)

-- Load services (order matters: DataService first)
-- NOTE: with Rojo init-script layout, Services/Maps are CHILDREN of this script.
local Services = script:FindFirstChild("Services") or script.Parent:FindFirstChild("Services")
require(Services.DataService)
require(Services.EconomyService)
require(Services.MatchService)
require(Services.WeaponService)

print("[NIGHTMARK] Server online")
