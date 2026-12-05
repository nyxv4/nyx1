-- NIGHTMARK client bootstrap.

-- NOTE: with Rojo init-script layout, Controllers is a CHILD of this script.
local Controllers = script:FindFirstChild("Controllers") or script.Parent:FindFirstChild("Controllers")
require(Controllers.FPSController)
require(Controllers.EffectsController)
require(Controllers.SoundController)
require(Controllers.MenuController)
require(Controllers.WeaponController)
require(Controllers.ArmoryController)
require(Controllers.HUDController)

print("[NIGHTMARK] Client online")
