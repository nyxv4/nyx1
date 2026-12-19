-- Run with lune run tests/bedwars_aimassist_shake.luau from the repository root.
-- Exercise the BedWars camera callbacks with a synthetic clock and camera.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local V, CF = r.Vector3.new, r.CFrame
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local start = assert(source:find("run(function()\n\tlocal AimAssist\n", 1, true))
local code = source:sub(start, assert(source:find("\nend)", start, true)) + 4)
local cameraPriority = r.Enum.RenderPriority.Camera.Value

local function rig(strength, speed)
	local camera = {CFrame = CF.new()}
	local root = {Position = V(0, 0, -12)}
	local hum = {Health = 100}
	local character = {
		Parent = true,
		FindFirstChildOfClass = function() return hum end,
		FindFirstChild = function() return root end
	}
	local actor = {RootPart = root, Character = character}
	local sim = {camera = camera, root = root, target = actor, now = 0}
	local callbacks, cleanups, settings = {}, {}, {}
	local module = {}
	function module:Clean(fn) table.insert(cleanups, fn) end
	function module:CreateTargets()
		return {Players = {Enabled = true}, Walls = {Enabled = true}, NPCs = {Enabled = false}}
	end
	function module:CreateSlider(o)
		o.Value, o.Enabled = o.Default or o.Min or (o.List and o.List[1]), o.Default == true
		o.Object = {}
		settings[o.Name] = o
		return o
	end
	module.CreateToggle, module.CreateDropdown = module.CreateSlider, module.CreateSlider
	local combat = {}
	function combat:CreateModule(o) sim.toggle = o.Function return module end
	local runService = {}
	function runService:BindToRenderStep(name, priority, fn)
		assert(not callbacks[name], "duplicate render callback")
		callbacks[name] = {priority, fn}
	end
	function runService:UnbindFromRenderStep(name) callbacks[name] = nil end
	local environment = {
		run = function(fn) fn() end, task = {defer = function(fn) fn() end},
		gameCamera = camera, runService = runService,
		workspace = {CurrentCamera = camera, GetServerTimeNow = function() return sim.now end},
		bedwars = {SwordController = {}},
		Random = {new = function() return {NextNumber = function() return 0.5 end} end},
		Enum = r.Enum, CFrame = CF, Vector3 = r.Vector3, RaycastParams = {new = function() return {} end},
		getgenv = function() return settings end, tick = function() return sim.now end,
		vape = {Categories = {Combat = combat}}, getSortList = function(list) return list end,
		isEnemy = function() return true end, isFirstPerson = function() return true end,
		store = {hand = {toolType = "sword"}}, targetinfo = {Targets = {}}, sortmethods = {},
		entitylib = {
			isAlive = true, character = {RootPart = {Position = V(0, 0, 0), CFrame = CF.new()}},
			EntityPosition = function() return sim.target end
		}
	}
	luau.load(code, {environment = environment})()
	settings["Click Aim"].Enabled = false
	settings["Aim Speed"].Value = speed or 6
	settings.Distance.Value = 15
	settings.Shake.Enabled = strength ~= nil
	settings["Shake Strength"].Value = strength or 40
	sim.settings = settings
	sim.sword = environment.bedwars.SwordController
	function sim:before()
		for _, cb in callbacks do if cb[1] < cameraPriority then cb[2]() end end
	end
	function sim:after(dt)
		self.now += dt
		for _, cb in callbacks do if cb[1] > cameraPriority then cb[2](dt) end end
	end
	function sim:stop()
		self.toggle(false)
		for _, fn in cleanups do fn() end
		table.clear(cleanups)
		assert(next(callbacks) == nil, "render binding leaked")
	end
	sim.toggle(true)
	return sim
end

-- Compare shake on and off while following the same moving target. The
-- camera presented to the next input frame must match normal aim exactly.
local frames = 0
for _, fps in {30, 60, 120, 240} do
	for _, speed in {1, 6, 20} do
		local normal, shaken, zero = rig(nil, speed), rig(100, speed), rig(0, speed)
		for _, s in {normal, shaken, zero} do
			s.settings.Smoothness.Enabled = speed == 1
		end
		local peak, prev, cycles = 0, 0, 0
		for i = 1, fps * 2 do
			local t = i / fps
			local pos = V(2 * math.sin(5 * t), 3 * math.sin(7 * t), -12)
			for _, s in {normal, shaken, zero} do
				s.root.Position = pos
				s:before()
			end
			assert(normal.camera.CFrame == shaken.camera.CFrame, "shake carried into input")
			for _, s in {normal, shaken, zero} do s:after(1 / fps) end
			local base = normal.camera.CFrame
			assert(base == zero.camera.CFrame, "zero strength changed tracking")
			local display = shaken.camera.CFrame
			assert(display.Position == base.Position and (display.UpVector - base.UpVector).Magnitude < 1e-5)
			local yaw = math.asin(display.LookVector:Dot(base.RightVector))
			if yaw > 0 and prev <= 0 then cycles += 1 end
			prev, peak = yaw, math.max(peak, math.abs(yaw))
			frames += 1
		end
		assert(peak > math.rad(1.7) and peak <= math.rad(2.251), "unexpected sweep")
		assert(cycles >= 16 and cycles <= 18, "speed varied with frame rate or aim speed")
		assert(math.abs(normal.camera.CFrame.LookVector.Y) > 0.001, "vertical tracking inactive")
		for _, s in {normal, shaken, zero} do s:stop() end
		assert(normal.camera.CFrame == shaken.camera.CFrame, "disable left a residual offset")
	end
end

local s = rig(100)
local function tick() s:before() s:after(1 / 60) end
assert(s.settings["Shake Strength"].Min == 0 and s.settings["Shake Strength"].Max == 100)
tick()
assert(s.camera.CFrame ~= CF.new(), "no shake at the center of the target")
s.root.Position = V(0, 0, -16)
tick()
assert(s.camera.CFrame == CF.new(), "shake outside configured distance")
s.root.Position = V(0, 0, -12)
tick()
s.settings.Shake.Enabled = false
tick()
assert(s.camera.CFrame == CF.new(), "toggle left a residual offset")
s.settings.Shake.Enabled = true
tick()
s.target = nil
s.now += 0.2
tick()
assert(s.camera.CFrame == CF.new(), "shake without a target")
s:stop()
for _ = 1, 10 do s.toggle(true) tick() s:stop() end
local other = rig(40)
other:after(1 / 60)
local changed = CF.new(1, 2, 3)
other.camera.CFrame = changed
other:before()
assert(other.camera.CFrame == changed, "overwrote a newer camera frame")
other:stop()
local click = rig(40)
click.settings["Click Aim"].Enabled = true
click:after(1 / 60)
assert(click.camera.CFrame == CF.new(), "shake before Click Aim engaged")
click.sword.lastAttack = click.now
click:after(1 / 60)
assert(click.camera.CFrame ~= CF.new(), "no movement during Click Aim")
click:before()
click:after(0.5)
assert(click.camera.CFrame == CF.new(), "shake continued after Click Aim ended")
click:stop()
print(frames, "camera comparisons passed, including distance, loss, Click Aim, toggles and cleanup")
