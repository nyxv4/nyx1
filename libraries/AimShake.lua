local RunService = game:GetService("RunService")

local AimShake = {}

local BIND_NAME = "NYXAimShake"
local seed = math.random() * 1000
local bound = false

-- The goal is always the true look-at direction. Noise is applied on top of the goal, never accumulated on the live camera.
function AimShake.compute(camera, point, dt, cfg)
	local origin = camera.CFrame.Position
	if (point - origin).Magnitude < 0.001 then
		return nil
	end
	local goal = CFrame.lookAt(origin, point)
	local t = os.clock() * cfg.ShakeSpeed + seed
	local yaw = math.noise(t, 0.13, 0.71) * cfg.ShakeAmp
	local pitch = math.noise(0.37, t, 0.29) * cfg.ShakeAmp
	local roll = math.noise(0.91, 0.53, t) * cfg.RollAmp
	local offAxis = math.sqrt(yaw * yaw + pitch * pitch)
	if offAxis > cfg.MaxOffAxis then
		local k = cfg.MaxOffAxis / offAxis
		yaw = yaw * k
		pitch = pitch * k
	end
	local shaken = goal * CFrame.Angles(math.rad(pitch), math.rad(yaw), math.rad(roll))
	local alpha = 1 - math.exp(-cfg.Smooth * dt)
	return camera.CFrame:Lerp(shaken, alpha)
end

function AimShake.bind(getPoint, cfg)
	if bound then
		return
	end
	bound = true
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local point = getPoint()
		if not point then
			return
		end
		local result = AimShake.compute(camera, point, dt, cfg)
		if result then
			camera.CFrame = result
		end
	end)
end

function AimShake.unbind()
	if bound then
		RunService:UnbindFromRenderStep(BIND_NAME)
		bound = false
	end
end

return AimShake
