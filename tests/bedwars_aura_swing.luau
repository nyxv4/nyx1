-- From the repo root: lune run tests/bedwars_aura_swing.luau
-- Run the real enable callbacks with a fake clock and an offline sword controller.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local hook = assert(source:find("Client.Get = function(self, remoteName", 1, true))
local hookEnd = assert(source:find("local bedtms = {}", hook, true))
local before = assert(source:find("PingComp = ProjectileHitbox:CreateToggle", 1, true))
local _, first = assert(source:find("\nend)\n", before, true))
local last = assert(source:find("-- CatVape compatibility", first, true))
local code = source:sub(hook, hookEnd - 1) .. source:sub(first + 1, last - 1)
local function noop() end
local function exercise(names)
	local now, attempts, swings, warnings = 100, 0, 0, 0
	local function clock() return now end
	local modules, threads, globals = {}, {}, {}
	local function spawn(fn, ...)
		local thread = coroutine.create(fn)
		threads[thread] = true
		assert(coroutine.resume(thread, ...))
		return thread
	end
	local function advance(frames)
		for _ = 1, frames do
			now += 1 / 60
			for thread in threads do
				if coroutine.status(thread) == "dead" then threads[thread] = nil
				else assert(coroutine.resume(thread)) end
			end
		end
	end
	local function option(_, opts)
		return {Enabled = opts.Default == true, Value = opts.Default or (opts.List and opts.List[1]), Object = {}}
	end
	local function create(_, opts)
		local module = {callback = opts.Function, Clean = noop, Enabled = false}
		function module:CreateTargets()
			return {Players = {Enabled = true}, NPCs = {Enabled = true}, Walls = {Enabled = false}}
		end
		for _, kind in {"Slider", "Dropdown", "Toggle", "ColorSlider", "TextBox"} do
			module["Create" .. kind] = option
		end
		modules[opts.Name] = module
		return module
	end
	local sword = {tool = {Name = "wood_sword", Parent = true}, toolType = "sword"}
	local root = {Position = r.Vector3.zero, CFrame = r.CFrame.identity, Parent = true}
	local other = {Position = r.Vector3.new(0, 0, -5), Parent = true}
	local target = {RootPart = other, Character = {PrimaryPart = other, Parent = true}, Health = 100}
	local ent = {isAlive = true, isVulnerable = function() return true end, character = {RootPart = root}, AllPosition = function() return {target} end}
	local store = {hand = sword, tools = {sword = sword}}
	local controller = {lastAttack = 99.9, lastSwing = 99.9, playSwordEffect = noop}
	local client, forwarded = {}, 0
	local function forward(_, request)
		forwarded += 1
		return request
	end
	local fail = false
	function controller:swingSwordAtMouse()
		attempts += 1
		if fail then fail = false error("temporary controller failure") end
		assert(now - self.lastAttack >= 0.3, "swing during cooldown")
		local request = {validate = {selfPosition = {value = root.Position}, targetPosition = {value = other.Position}}}
		assert(client:Get("SwordHit"):SendToServer(request) == request, "controller hit swallowed")
		self.lastAttack, self.lastSwing = now, now
		swings += 1
	end
	local function inactive() return {} end
	local env = {
		Client = client, OldGet = function() return {SendToServer = forward} end, Reach = {}, HitBoxes = {},
		vape = {Categories = {Blatant = {CreateModule = create}}, Libraries = {auraanims = {}}},
		task = {spawn = spawn, wait = coroutine.yield, defer = spawn, cancel = function(t) threads[t] = nil end},
		run = function(f) f() end, tick = clock, os = {clock = clock}, workspace = {GetServerTimeNow = clock},
		runService = {Heartbeat = {Wait = coroutine.yield}}, inputService = {}, sortmethods = {},
		entitylib = ent, targetinfo = {Targets = {}}, store = store, switchItem = noop,
		liveHandTool = function() return store.hand and store.hand.tool end,
		getgenv = function() return globals end, remotes = {},
		lplr = {GetAttribute = noop, Character = {PrimaryPart = root, GetAttribute = noop, FindFirstChild = noop}},
		bedwars = {SwordController = controller, ItemMeta = {wood_sword = {displayName = "Sword", sword = {attackSpeed = 0.3, attackRange = 14}}},
			Client = {GetNamespace = noop, Get = inactive}},
		Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, RaycastParams = {new = inactive},
		replicatedStorage = {WaitForChild = function(self) return self end, FindFirstChild = noop},
		warn = function(message) assert(message:find("temporary controller failure", 1, true), message) warnings += 1 end
	}
	luau.load(code, {environment = env})()
	for _, name in names do
		modules[name].Enabled = true
		spawn(modules[name].callback, true)
	end
	advance(3)
	assert(controller.lastAttack == 99.9, "overwrote a manual cooldown")
	advance(18)
	assert(swings == 1, "expected a first controller swing")
	assert(store.KillauraTarget == target)
	local manual = {}
	assert(client:Get("SwordHit"):SendToServer(manual) == manual, "manual hit swallowed")
	fail = true
	advance(120)
	assert(forwarded == swings + 1, "lost or duplicated a hit")
	assert(swings >= 4 and warnings == 1 and attempts == swings + 1, "failed to resume after a missed swing")
	local count = swings
	store.hand, store.tools.sword = nil, nil
	advance(30)
	assert(swings == count, "swing without a sword")
	store.hand, store.tools.sword = sword, sword
	controller.disableSwingState = true
	advance(30)
	assert(swings == count, "swing while disabled")
	controller.disableSwingState = false
	other.Position = r.Vector3.new(0, 0, -17)
	advance(60)
	assert(swings == count, "outside weapon reach")
	other.Position = r.Vector3.new(0, 0, -5)
	ent.isAlive, ent.character = false, nil
	advance(30)
	assert(swings == count, "swing during respawn")
	ent.isAlive, ent.character = true, {RootPart = root}
	advance(60)
	assert(swings > count, "did not resume after respawn")
	for _, name in names do
		modules[name].Enabled = false
		modules[name].callback(false)
	end
	count = swings
	advance(60)
	assert(swings == count, "swing after disable")
	for _, name in names do
		modules[name].Enabled = true
		spawn(modules[name].callback, true)
	end
	advance(60)
	assert(swings >= count + 2, "did not resume after re-enable")
	print(table.concat(names, " + "), "passed")
end
exercise({"Killaura"})
exercise({"grandkillaura"})
exercise({"Killaura", "grandkillaura"})
