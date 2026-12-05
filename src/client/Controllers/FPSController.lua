-- NIGHTMARK — FPSController.
-- Scriptable first-person camera, sprint/crouch/slide movement, ADS FOV.
-- Sends aiming state to server for spread calculation.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Nightmark.Config.GameConfig)
local Remotes = require(ReplicatedStorage.Nightmark.Modules.Remotes)

local FPSController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local trySlideOrCrouch -- forward declaration (assigned below)

local state = {
	ads = false,
	adsAmount = 0,       -- 0..1 blend
	sprinting = false,
	crouching = false,
	sliding = false,
	slideEndsAt = 0,
	slideCooldownUntil = 0,
	recoilPitch = 0,
	recoilYaw = 0,
	baseFov = 70,
	adsFov = 55, -- WeaponController updates this per equipped weapon
}
FPSController.State = state

-- Expose helpers for WeaponController
function FPSController.GetAimDirection()
	return camera.CFrame.LookVector
end
function FPSController.GetCamera()
	return camera
end
function FPSController.IsAiming()
	return state.adsAmount > 0.5
end
function FPSController.AddRecoil(pitchDeg, yawDeg)
	state.recoilPitch += pitchDeg
	state.recoilYaw += yawDeg * (math.random() * 2 - 1)
end

-- ===== Input =====

local function setAiming(on)
	if state.ads == on then return end
	state.ads = on
	local r = Remotes.Get("AimingUpdate")
	if r then r:FireServer({ isAiming = on }) end
end
FPSController.SetAiming = setAiming

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		setAiming(true)
	elseif input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.C then
		trySlideOrCrouch()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		setAiming(false)
	end
end)

-- ===== Movement =====

local lastCtrlTap = 0
trySlideOrCrouch = function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	local now = os.clock()
	-- Double-tap within 0.3s while moving = slide
	if state.sprinting and now - lastCtrlTap < 0.3 and now >= state.slideCooldownUntil then
		state.sliding = true
		state.slideEndsAt = now + GameConfig.SlideDuration
		state.slideCooldownUntil = now + GameConfig.SlideCooldown
		state.crouching = false
	elseif not state.sliding then
		state.crouching = not state.crouching
	end
	lastCtrlTap = now
end

local function updateMovement(hum)
	local now = os.clock()
	if state.sliding then
		if now >= state.slideEndsAt then
			state.sliding = false
			state.crouching = true -- stay low after slide
		else
			hum.WalkSpeed = GameConfig.SlideSpeed
			return
		end
	end
	if state.crouching then
		hum.WalkSpeed = GameConfig.CrouchSpeed
	elseif state.sprinting then
		hum.WalkSpeed = GameConfig.SprintSpeed
	else
		hum.WalkSpeed = GameConfig.WalkSpeed
	end
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.LeftShift then
		state.sprinting = true
		state.crouching = false
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift then
		state.sprinting = false
	end
end)

-- ===== Camera =====

local function getHeadCF()
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if head then
		-- Slightly above head pivot for FPS feel
		return head.CFrame * CFrame.new(0, 0.4, 0)
	end
	return camera.CFrame
end

local function updateCamera(dt)
	-- ADS blend
	local targetAds = state.ads and 1 or 0
	state.adsAmount += (targetAds - state.adsAmount) * math.min(1, dt * 12)

	-- FOV: base -> weapon ads handled by WeaponController via state.adsAmount
	local targetFov = state.baseFov + (state.adsFov - state.baseFov) * state.adsAmount
	if math.abs(camera.FieldOfView - targetFov) > 0.1 then
		camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 14)
	end

	-- Recoil recovery
	state.recoilPitch = math.max(0, state.recoilPitch - dt * 8)
	state.recoilYaw = math.max(-2, math.min(2, state.recoilYaw - state.recoilYaw * dt * 10))

	-- Position camera at head with recoil offset
	local headCF = getHeadCF()
	local recoilOffset = CFrame.Angles(
		math.rad(state.recoilPitch),
		math.rad(state.recoilYaw),
		0
	)
	camera.CFrame = headCF * recoilOffset
end

-- ===== Loop =====

RunService.RenderStepped:Connect(function(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		updateMovement(hum)
		-- Auto unsprint when aiming or firing handled by WeaponController via state
		if state.ads then state.sprinting = false end
	end
	camera.CameraType = Enum.CameraType.Scriptable
	updateCamera(dt)
end)

-- Reset on respawn
player.CharacterAdded:Connect(function()
	state.recoilPitch = 0
	state.recoilYaw = 0
	state.sliding = false
	state.crouching = false
end)

return FPSController
