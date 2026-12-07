local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Core = (...)

local Killaura = {}

local connection
local swings = {}

local function pick(cfg, myRoot)
	local pad = math.min(cfg.MaxPad, Core.oneWay() * (myRoot.AssemblyLinearVelocity.Magnitude + cfg.AssumedEnemySpeed))
	local reach = cfg.Range + pad
	local best, bestPosition, bestScore = nil, nil, math.huge
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= Players.LocalPlayer and not (cfg.TeamCheck and player.Team ~= nil and player.Team == Players.LocalPlayer.Team) then
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and root then
				Core.sample(root)
				local velocity = Core.motion(root)
				local predicted = root.Position + velocity * Core.oneWay()
				local distance = (predicted - myRoot.Position).Magnitude
				if distance <= reach then
					local score = cfg.Priority == "Health" and humanoid.Health or distance
					if score < bestScore then
						best, bestPosition, bestScore = player, predicted, score
					end
				end
			end
		end
	end
	return best, bestPosition
end

function Killaura.swingsIn(seconds)
	local now = os.clock()
	local count = 0
	for i = #swings, 1, -1 do
		if now - swings[i] <= seconds then
			count = count + 1
		else
			break
		end
	end
	return count
end

function Killaura.start(cfg)
	if connection then
		return
	end
	if not cfg.hasAttack or type(cfg.Attack) ~= "function" or type(cfg.Cooldown) ~= "number" or cfg.Cooldown <= 0 or type(cfg.Range) ~= "number" or cfg.Range <= 0 then
		warn("[Killaura] Attack, Cooldown or Range unset, feature disabled")
		return
	end
	local interval = math.max(cfg.Cooldown - cfg.Margin, cfg.MinInterval)
	local nextAt = 0

	connection = RunService.Heartbeat:Connect(function()
		Core.updatePing()
		local character = Players.LocalPlayer.Character
		local myRoot = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not myRoot or not humanoid or humanoid.Health <= 0 then
			nextAt = 0
			return
		end
		local now = os.clock()
		if nextAt == 0 or now - nextAt > 0.5 then
			nextAt = now
		end
		local fired = 0
		while now >= nextAt and fired < cfg.MaxBurst do
			local target, predicted = pick(cfg, myRoot)
			if not target then
				nextAt = now
				break
			end
			pcall(cfg.Attack, target, predicted)
			swings[#swings + 1] = os.clock()
			if #swings > 400 then
				table.remove(swings, 1)
			end
			fired = fired + 1
			nextAt = nextAt + interval
		end
	end)
end

function Killaura.stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

return Killaura
