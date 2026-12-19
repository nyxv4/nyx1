-- From the repo root: lune run tests/bedwars_prediction.luau
-- Exercise the actual targeting math against synthetic terrain and a controlled clock.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local V, zero = r.Vector3.new, r.Vector3.zero
local now, floor, target = 10, 0, nil
local function flatFloor() return floor end
local surface = flatFloor
local map = r.Instance.new("Model")
local ground = r.Instance.new("Part")
ground.Parent = map
r.implementMethod("Humanoid", "GetState", function(h)
	return h.FloorMaterial == r.Enum.Material.Air and r.Enum.HumanoidStateType.Freefall or r.Enum.HumanoidStateType.Running
end)
local world = {
	Gravity = 196.2, FallenPartsDestroyHeight = -500,
	FindFirstChild = function() return map end,
	GetServerTimeNow = function() return now end,
	Raycast = function(_, position, direction)
		local y = surface(position.X, position.Z)
		if y and position.Y >= y and position.Y + direction.Y <= y then
			return {Position = V(position.X, y, position.Z), Instance = ground}
		end
	end
}
local function params() return {FilterDescendantsInstances = {}} end
local env = {
	Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, Instance = r.Instance,
	RaycastParams = {new = params}, workspace = world,
	game = {GetService = function() return {GetPlayers = function() return {} end} end},
	tick = function() return now end
}
local lib = luau.load(fs.readFile("libraries/prediction.lua"), {environment = env})()
local origin = V(0, 3.5, 0)
local speed, drop, lag = 120, 35, 0.05
lib.setlag(lag)
local meta = {gravitationalAcceleration = drop, lifetimeSec = 3}
local settings = {Value = 1}
local fov = {Center = function() return r.Vector2.zero end}
local on, off = {Enabled = true}, {Enabled = false}
env.prediction = lib
env.bedwars = {ProjectileMeta = {arrow = meta}, ItemMeta = {}}
env.entitylib = {EntityMouse = function(query)
	assert(query.MouseOrigin == r.Vector2.zero and query.Range == 300 and query.MaxDistance == 1000)
	return target
end}
env.inputService = {GetMouseLocation = fov.Center}
env.vape = {Libraries = {fovcircle = fov}}
env.store = {hitchance = {}}
env.getHitChance = function() return 1 end
env.sasortmethods = {}
env.isHeadshotDynamic = function() return false end

-- Extract the helper functions without starting the game, GUI or network code.
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local function section(startText, endText)
	local start = assert(source:find(startText, 1, true))
	return source:sub(start, assert(source:find(endText, start, true)) - 1)
end
local loadSolver = luau.load(section("local SilentAim\n", "local function resolveFireRemote")
	..section("local function chargeModel", "local function isHoldingProjectile")
	..section("local function solveSilent", "local function redirectShot")
	..[[
return function(config)
	TargetPart, Prediction, Targets = config.part, config.prediction, config.targets
	FOV, Range, SortMethod = {Value = 300}, {Value = 1000}, {Value = 'Cursor'}
	OtherProjectiles, AutoCharge = {Enabled = false}, {Enabled = false}
	return function(args)
		local v = solveSilent(args)
		return v, diagReason
	end
end
]], {environment = env})
local part = {Value = 'RootPart'}
local solve = loadSolver()({part = part, prediction = settings, targets = {Players = on, Walls = off}})

local function newTarget(pos, vel)
	now += 1
	local model = r.Instance.new("Model")
	local root, h = r.Instance.new("Part"), r.Instance.new("Humanoid")
	root.Position, root.AssemblyLinearVelocity = pos, vel
	root.Parent, h.Parent, model.PrimaryPart = model, model, root
	h.MoveDirection, h.PlatformStand, h.HipHeight = zero, false, 2
	h.FloorMaterial = (vel.Y ~= 0 or pos.Y > 3) and r.Enum.Material.Air or r.Enum.Material.Grass
	target = {RootPart = root, Character = model, Humanoid = h, HipHeight = 3}
	return root
end
local function shot()
	return solve(table.pack({Name = 'bow'}, nil, 'arrow', origin, nil, V(0, 0, -speed)))
end

-- Compare the arrow to the target where their Z coordinates coincide.
-- The expected position uses only the initial state, gravity and the floor.
local count, worst = 0, 0
local function check(pos, vel, delay, samples)
	lib.setlag(delay)
	local root = newTarget(pos, vel)
	local airborne = target.Humanoid.FloorMaterial == r.Enum.Material.Air
	local accel = V(0, airborne and -world.Gravity or 0, 0)
	for i = samples, 1, -1 do
		local dt = -i * 0.025
		root.Position = pos + vel * dt + 0.5 * dt * dt * accel
		root.AssemblyLinearVelocity = vel + accel * dt
		lib.Observe(root, root.Position, root.AssemblyLinearVelocity, airborne, world.Gravity, origin, 3)
		now += 0.025
	end
	root.Position, root.AssemblyLinearVelocity = pos, vel
	local launch = assert(shot())
	assert(math.abs(launch.Magnitude - speed) < 0.001)
	local lead = delay * settings.Value
	local t = (pos.Z + vel.Z * lead - origin.Z) / (launch.Z - vel.Z)
	assert(t > 0 and t <= meta.lifetimeSec)
	local actual = origin + launch * t - V(0, 0.5 * meta.gravitationalAcceleration * t * t, 0)
	local u = t + lead
	local expected = pos + vel * u + 0.5 * u * u * accel
	expected = V(expected.X, math.max(expected.Y, floor + 3) + 0.5, expected.Z)
	local miss = (actual - expected).Magnitude
	assert(miss < 0.05, string.format("miss %.3f at %s, velocity %s, delay %.3f, samples %d", miss, tostring(pos), tostring(vel), delay, samples))
	count += 1
	worst = math.max(worst, miss)
end

for _, distance in {5, 19, 60, 135, 220, 265} do
	for _, x in {-16, 0, 22} do
		for _, delay in {0, 0.012, 0.07, 0.15} do
			for _, z in {-10, 0, 12} do
				for _, samples in {0, 4, 20} do
					check(V(0, 3, -distance), V(x, 0, z), delay, samples)
				end
			end
			for _, y in {0, 19, -22} do
				for _, samples in {0, 3} do
					check(V(0, 6, -distance), V(x, y, 0), delay, samples)
				end
			end
		end
	end
end
for _, scale in {0.1, 0.8, 1.5, 2} do
	settings.Value = scale
	check(V(0, 3, -180), zero, lag, 0)
	check(V(0, 3, -140), V(18, 0, 0), lag, 8)
end
settings.Value = 1
check(V(0, 3.4, -120), V(10, -12, 0), lag, 0)
meta.gravitationalAcceleration = 0
check(V(0, 3, -250), V(15, 0, 0), lag, 4)
meta.gravitationalAcceleration = drop

-- Follow complete jumps from takeoff through touchdown. Check where the
-- projectile actually crosses the target, independent of the predicted time.
local airborneCount, airborneWorst = 0, 0
local function verifyFlight(label, expectedAt)
	local launch, reason = shot()
	assert(launch, label .. ": " .. tostring(reason))
	local t = (target.RootPart.Position.Z - origin.Z) / launch.Z
	assert(t > 0 and t <= meta.lifetimeSec and math.abs(launch.Magnitude - speed) < 0.001)
	local actual = origin + launch * t - V(0, 0.5 * drop * t * t, 0)
	local expected = expectedAt(t + lib.getlag()) + V(0, 0.5, 0)
	local miss = (actual - expected).Magnitude
	assert(miss < 0.05, string.format("%s missed by %.4f studs, got %s expected %s", label, miss, tostring(actual), tostring(expected)))
	airborneCount += 1
	airborneWorst = math.max(airborneWorst, miss)
end

local jumpSpeed = 42.6
for _, hz in {20, 40, 60, 120} do
	for _, delay in {0, 0.05, 0.12} do
		for _, distance in {8, 22, 52} do
			lib.setlag(delay)
			local function jump(t)
				return V(16 * t, 3 + math.max(0, jumpSpeed * t - world.Gravity * t * t / 2), -distance)
			end
			local root = newTarget(jump(-1 / hz), V(16, 0, 0))
			lib.Observe(root, root.Position, root.AssemblyLinearVelocity, false, world.Gravity, origin, 3)
			for frame = 0, math.ceil(0.5 * hz) do
				now += 1 / hz
				local dt = frame / hz
				local air = dt < 2 * jumpSpeed / world.Gravity
				root.Position = jump(dt)
				root.AssemblyLinearVelocity = V(16, air and jumpSpeed - world.Gravity * dt or 0, 0)
				target.Humanoid.FloorMaterial = air and r.Enum.Material.Air or r.Enum.Material.Grass
				lib.Observe(root, root.Position, root.AssemblyLinearVelocity, air, world.Gravity, origin, 3)
				verifyFlight(string.format("jump %d Hz frame %d lag %.2f dist %d", hz, frame, delay, distance), function(u)
					return jump(dt + u)
				end)
			end
		end
	end
end

-- A landing is possible only where the falling target crosses a surface.
-- Each row supplies the terrain and the independently known landing height.
speed = 240
for _, case in {
	{"drop", function(x) return x < 1.5 and 0 or -6 end, -6},
	{"ledge", function(x) if x < 1.5 then return 0 end end, nil},
	{"gap", function(x) if x > 1.5 then return 0 end end, 0},
	{"lower platform beyond gap", function(x)
		if x < 1.5 then return 0 end
		if x >= 4 then return -6 end
	end, -6},
	{"step up", function(x) return x < 1.5 and -6 or 0 end, 0},
} do
	surface = case[2]
	for _, distance in {16, 40, 60, 95} do
		for _, delay in {0, 0.06} do
			lib.setlag(delay)
			local start = V(0, 5, -distance)
			local velocity = V(20, -1, 0)
			newTarget(start, velocity)
			verifyFlight(case[1] .. " " .. distance, function(u)
				local p = start + velocity * u
				local y = p.Y - 0.5 * world.Gravity * u * u
				return V(p.X, case[3] and math.max(y, case[3] + 3) or y, p.Z)
			end)
		end
	end
end
-- A higher platform determines touchdown, but it cannot raise the target
-- before the jump has cleared its edge.
for _, rise in {3, 3.05} do
	surface = function(x) return x < 3 and 0 or rise end
	for _, distance in {8, 40, 95, 140} do
		lib.setlag(0)
		newTarget(V(0, 3, -distance), V(20, jumpSpeed, 0))
		verifyFlight("jump onto platform " .. distance, function(u)
			local dy = jumpSpeed * u - world.Gravity * u * u / 2
			return V(20 * u, 3 + (u > jumpSpeed / world.Gravity and math.max(dy, rise) or dy), -distance)
		end)
	end
end
surface = flatFloor
for _, vy in {-0.89, 0, 0.89} do
	check(V(0, 3.5, -95), V(0, vy, 0), 0, 0)
end

-- A shot can arrive between the last observation and the next physics tick.
lib.setlag(0.02)
for _, dt in {0, 0.002, 0.016} do
	local root = newTarget(V(0, 3, -36), zero)
	lib.Observe(root, root.Position, zero, false, world.Gravity, origin, 3)
	now += dt
	target.Humanoid.FloorMaterial = r.Enum.Material.Air
	root.AssemblyLinearVelocity = V(0, jumpSpeed, 0)
	verifyFlight("takeoff after " .. dt, function(u)
		return V(0, 3 + jumpSpeed * u - world.Gravity * u * u / 2, -36)
	end)
end

-- Horizontal knockback decays, while the vertical component follows gravity.
for _, distance in {15, 52, 125} do
	local start = V(0, 3, -distance)
	local root = newTarget(start, zero)
	lib.Observe(root, start, zero, false, world.Gravity, origin, 3)
	lib.markKnockback(root, 1)
	now += 0.025
	target.Humanoid.FloorMaterial = r.Enum.Material.Air
	root.AssemblyLinearVelocity = V(24, 35, 0)
	verifyFlight("knockback " .. distance, function(u)
		local x = 24 * (1 - math.exp(-1.8 * u)) / 1.8
		return start + V(x, math.max(0, 35 * u - world.Gravity * u * u / 2), 0)
	end)
end

-- Construct a shot whose low arc intersects at the exact transition between
-- free fall and ground motion. Rounding must not select the late high arc.
speed = 120
for _, delay in {0.025, 0.1} do
	lib.setlag(delay)
	local touchdown = (jumpSpeed + math.sqrt(jumpSpeed ^ 2 + 2 * world.Gravity * 15)) / world.Gravity
	local t = touchdown - delay
	for _, vx in {0, 24} do
		local distance = math.sqrt((speed * t) ^ 2 - (vx * touchdown) ^ 2 - (0.5 * drop * t * t) ^ 2)
		local start = V(0, 18, -distance)
		newTarget(start, V(vx, jumpSpeed, 0))
		verifyFlight("exact touchdown", function(u)
			return V(vx * u, math.max(3, 18 + jumpSpeed * u - world.Gravity * u * u / 2), -distance)
		end)
	end
end
speed = 240

-- Far enough above the floor to reach terminal velocity during the flight.
for _, delay in {0, 0.12} do
	lib.setlag(delay)
	for _, vy in {-75, -145, -150} do
		for _, distance in {30, 110, 180, 260} do
			local start = V(0, 125, -distance)
			newTarget(start, V(14, vy, 0))
			verifyFlight("fall " .. vy .. " at " .. distance, function(u)
				local accelerating = math.min(u, (150 + vy) / world.Gravity)
				local y = start.Y + vy * accelerating - 0.5 * world.Gravity * accelerating ^ 2 - 150 * (u - accelerating)
				return V(14 * u, math.max(y, 3), start.Z)
			end)
		end
	end
end
speed = 120
lib.setlag(lag)
print(string.format("%d trajectories passed, maximum error %.6f studs", count, worst))
print(string.format("%d airborne checks passed, maximum error %.6f studs", airborneCount, airborneWorst))

-- A second shot must see the new direction, even within the old 150 ms filter.
local root = newTarget(V(0, 3, -80), V(16, 0, 0))
assert(shot().X > 0)
now += 0.1
root.AssemblyLinearVelocity = V(-16, 0, 0)
root.Position += root.AssemblyLinearVelocity * 0.1
assert(shot().X < -16)

-- A stop should override the preceding run, even if input history is delayed.
for _, direction in {zero, V(1, 0, 0)} do
	root = newTarget(V(-5, 3, -120), V(20, 0, 0))
	target.Humanoid.MoveDirection = direction
	for _ = 1, 10 do
		lib.Observe(root, root.Position, root.AssemblyLinearVelocity, false, world.Gravity, origin, 3)
		now += 0.025
		root.Position += V(0.5, 0, 0)
	end
	root.AssemblyLinearVelocity, target.Humanoid.MoveDirection = zero, zero
	for _ = 1, 8 do
		assert(math.abs(shot().X) < 0.01)
		now += 0.025
	end
end

-- Retry on the root if the head would be reached after expiry.
root = newTarget(V(0, 3, -180), zero)
local head = r.Instance.new("Part")
head.Name, head.Position, head.Parent = "Head", root.Position + V(0, 2, 0), root.Parent
meta.lifetimeSec = 1.54
part.Value = "Head"
assert(shot())
part.Value = "RootPart"
meta.lifetimeSec = 0.5
local launch, reason = shot()
assert(not launch and reason:find("lifetime"))
meta.lifetimeSec = 3
newTarget(V(0, 3, -550), zero)
launch, reason = shot()
assert(not launch and reason:find("no ballistic solution"))

-- Preserve the legacy positional fallback for consumers that did not opt in.
local pos = target.RootPart.Position
local fallback, _, flight = lib.SolveTrajectory(origin, speed, drop, pos, zero, world.Gravity, 3, nil, nil, false, pos, nil, nil, true)
assert(fallback and not flight)
target = nil
assert(not shot())
fov.Center = nil
check(V(0, 3, -50), zero, lag, 0)
print("Direction changes, stops, expiry, fallbacks and missing target passed")
