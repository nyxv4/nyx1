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
local function exercise(names, cooldown, baseCooldown)
	cooldown = cooldown or 0.3
	local now, attempts, swings, warnings = 100, 0, 0, 0
	local function clock() return now end
	local modules, threads, globals = {}, {}, {}
	local function spawn(fn, ...)
		local thread = coroutine.create(fn)
		threads[thread] = true
		assert(coroutine.resume(thread, ...))
		return thread
	end
	local frame = 0
	local function advance(frames)
		for _ = 1, frames do
			frame += 1
			now = 100 + frame / 60
			for thread in table.clone(threads) do
				if not threads[thread] then continue end
				if coroutine.status(thread) == "dead" then threads[thread] = nil
				else assert(coroutine.resume(thread)) end
			end
		end
	end
	local function option(module, opts)
		local value = {Enabled = opts.Default == true, Value = opts.Default or (opts.List and opts.List[1]), Object = {}, callback = opts.Function, Max = opts.Max}
		module.options[opts.Name] = value
		return value
	end
	local function create(_, opts)
		local module = {options = {}, callback = opts.Function, Clean = noop, Enabled = false}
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
	local ent = {isAlive = true, isVulnerable = function() return true end, character = {RootPart = root}}
	local store = {hand = sword, tools = {sword = sword}}
	local controller = {lastAttack = 99.9, lastSwing = 99.9, playSwordEffect = noop}
	local client, forwarded = {}, 0
	local function forward(_, request)
		forwarded += 1
		return request
	end
	local swingListener, disconnect
	local swingEvent = {connect = function(_, callback)
		swingListener = callback
		return {Destroy = function() swingListener = nil end}
	end}
	local fail = false
	function controller:swingSwordAtMouse()
		attempts += 1
		if fail then fail = false error("temporary controller failure") end
		assert(now >= self.lastAttack + cooldown, "swing during cooldown")
		local request = {validate = {selfPosition = {value = root.Position}, targetPosition = {value = other.Position}}}
		assert(client:Get("SwordHit"):SendToServer(request) == request, "controller hit swallowed")
		self.lastAttack, self.lastSwing = now, now
		if swingListener then
			local event = {swordType = sword.tool.Name, attackSpeed = cooldown}
			swingListener(event)
			assert(event.attackSpeed == cooldown, "changed the game's swing event")
		end
		swings += 1
	end
	local function inactive() return {} end
	local grandOnly = #names == 1 and names[1] == "grandkillaura"
	local patches, switches, scans, animations = 0, 0, 0, 0
	local mobileButton = {Visible = true}
	local mouseDown = false
	local wrist = {C0 = r.CFrame.identity, Parent = true}
	local camera = {Viewmodel = {RightHand = {RightWrist = wrist}}}
	for _, node in {camera, camera.Viewmodel, camera.Viewmodel.RightHand} do
		node.FindFirstChild = function(self, key) return self[key] end
	end
	local function makeTween(_, joint, _, goal)
		return {
			Play = function() animations += 1 joint.C0 = goal.C0 end,
			Cancel = noop, Destroy = noop,
			Completed = {Wait = coroutine.yield}
		}
	end
	ent.AllPosition = function(query)
		scans += 1
		if (other.Position - root.Position).Magnitude > query.Range then return {} end
		return {target}
	end
	local env = {
		Client = client, OldGet = function() return {SendToServer = forward} end, Reach = {}, HitBoxes = {},
		vape = {Clean = function(_, f) disconnect = f end, Categories = {Blatant = {CreateModule = create}}, Libraries = {auraanims = {Normal = {{Time = 0.1, CFrame = r.CFrame.new(1, 0, 0)}}}}},
		task = {spawn = spawn, wait = coroutine.yield, defer = spawn, cancel = function(t) threads[t] = nil end},
		run = function(f) f() end, tick = clock, os = {clock = clock}, workspace = {GetServerTimeNow = clock},
		runService = {Heartbeat = {Wait = coroutine.yield}}, inputService = {TouchEnabled = grandOnly, IsMouseButtonPressed = function(_, key)
			assert(key == r.Enum.UserInputType.MouseButton1)
			return mouseDown
		end}, sortmethods = {},
		debug = {setupvalue = function() patches += 1 end},
		gameCamera = camera, TweenInfo = {new = inactive}, tweenService = {Create = makeTween},
		entitylib = ent, targetinfo = {Targets = {}}, store = store, switchItem = function() switches += 1 end,
		liveHandTool = function() return store.hand and store.hand.tool end,
		getgenv = function() return globals end, remotes = {},
		lplr = {PlayerGui = {MobileUI = {["2"] = mobileButton}}, GetAttribute = noop, Character = {PrimaryPart = root, GetAttribute = noop, FindFirstChild = noop}},
		bedwars = {ClientSyncEvents = {SwordSwing = swingEvent}, SwordController = controller, ItemMeta = {wood_sword = {displayName = "Sword", sword = {attackSpeed = baseCooldown or cooldown, attackRange = 14}}},
			Client = {GetNamespace = noop, Get = inactive}},
		Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, RaycastParams = {new = inactive},
		replicatedStorage = {WaitForChild = function(self) return self end, FindFirstChild = noop},
		warn = function(message) assert(message:find("temporary controller failure", 1, true), message) warnings += 1 end
	}
	luau.load(code, {environment = env})()
	if #names == 1 then
		-- Count controller calls separately from damage. No server is involved.
		controller.lastAttack = 0
		local module = modules[names[1]]
		module.Enabled = true
		spawn(module.callback, true)
		advance(599)
		local limit = math.ceil(10 / cooldown)
		print(names[1], "10s, base", baseCooldown or cooldown, "live", cooldown, "swings", swings)
		assert(swings == limit and forwarded == swings, "unexpected swing pacing")
		if baseCooldown then
			-- A replacement of the same sword type must use its own cooldown.
			sword.tool = {Name = "wood_sword", Parent = true}
			cooldown = baseCooldown
			controller.lastAttack = now
			local atSwap = swings
			advance(17)
			assert(swings == atSwap and warnings == 0, "new tool inherited the old swing interval")
			advance(2)
			assert(swings == atSwap + 1, "swing did not resume on replacement sword")
			-- A later unmodified event restores the base interval. Canceled and
			-- invalid events must not replace it.
			swingListener({swordType = "wood_sword", attackSpeed = 0.28})
			swingListener({swordType = "wood_sword", attackSpeed = cooldown})
			swingListener({swordType = "wood_sword", attackSpeed = 0.1, isCancelled = function() return true end})
			swingListener({swordType = "wood_sword", attackSpeed = 0})
			swingListener({swordType = "different_sword", attackSpeed = 0.1})
			controller.lastAttack = now
			advance(17)
			assert(swings == atSwap + 1 and warnings == 0, "stale bonus or invalid event changed pacing")
			advance(2)
			assert(swings == atSwap + 2, "return to base speed stalled")
		end
		module.Enabled = false
		module.callback(false)
		if baseCooldown then
			if disconnect then disconnect() end
			assert(not swingListener, "swing listener leaked after unload")
			return
		end
		advance(60)
		controller.lastAttack = now - 0.1
		swings, attempts, forwarded = 0, 0, 0
	end
	local manualStamp = controller.lastAttack
	for _, name in names do
		modules[name].Enabled = true
		spawn(modules[name].callback, true)
	end
	advance(3)
	assert(controller.lastAttack == manualStamp, "overwrote a manual cooldown")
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
	-- A 2-stud-wide root faces sideways. Its near edge is exactly at
	-- weapon reach, even though its center is one stud farther away.
	if #names == 1 then
		local module = modules[names[1]]
		local range, swing = module.options["Attack range"], module.options["Swing range"]
		local oldRange, oldSwing = range.Value, swing.Value
		swing.Value, range.Value = 8, 16
		other.Size = r.Vector3.new(2, 2, 1)
		other.Position = r.Vector3.new(15, 0, 0)
		other.CFrame = r.CFrame.new(other.Position)
		advance(60)
		assert(swings > count, "missed a target touching the edge of reach")
		count = swings
		other.CFrame = r.CFrame.new(other.Position) * r.CFrame.Angles(0, math.pi / 2, 0)
		advance(60)
		assert(swings == count, "ignored rotation of the target")
		other.CFrame = r.CFrame.new(other.Position)
		range.Value = 13
		advance(60)
		assert(swings == count, "ignored the user range setting")
		assert(range.Max >= 24 and swing.Max >= 24, "range slider capped below requested distance")
		range.Value, swing.Value = 24, 18
		local weapon = env.bedwars.ItemMeta.wood_sword.sword
		other.Position = r.Vector3.new(20, 0, 0)
		other.CFrame = r.CFrame.new(other.Position)
		advance(60)
		assert(swings == count, "increased slider overrode the weapon's reach")
		weapon.attackRange = 20
		advance(60)
		assert(swings > count and store.KillauraTarget == target, "20-stud weapon stopped at 18 studs")
		count = swings
		weapon.attackRange = 14
		advance(60)
		assert(swings == count, "stale long reach after weapon change")
		range.Value, swing.Value = oldRange, oldSwing
		other.CFrame, other.Size = nil, nil
	end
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
	if #names == 1 then
		if grandOnly then modules.grandkillaura.options["Max targets"].Value = 1 end
		-- After knockback the cursor can stay on an entity beyond weapon reach.
		local farRoot = {Position = r.Vector3.new(0, 0, -17), Parent = true}
		local far = {RootPart = farRoot, Character = {PrimaryPart = farRoot, Parent = true}, Health = 100}
		local originalQuery = ent.AllPosition
		ent.AllPosition = function(query)
			if query.Range >= 17 then
				return query.Limit == 1 and {far} or {far, target}
			end
			return {target}
		end
		local previous = swings
		advance(120)
		assert(swings >= previous + 5 and store.KillauraTarget == target, "unreachable target blocked follow-up swings")
		ent.AllPosition = originalQuery
	end
	if grandOnly then
		local grand = modules.grandkillaura
		local function toggle(on)
			grand.Enabled = on
			spawn(grand.callback, on)
		end
		assert(patches == 0, "disable rewrote the sword controller with custom animation off")
		assert(mobileButton.Visible, "manual sword button hidden")
		assert(switches == 0, "kept switching while already holding the sword")
		local custom = grand.options["Custom Animation"]
		custom.Enabled = true
		custom.callback(true)
		local before = scans
		toggle(false)
		toggle(true)
		advance(60)
		assert(scans - before == 61, "duplicate loop after quick toggle")
		assert(animations > 0, "no animation for a native swing")
		controller.disableSwingState = true
		advance(5)
		local idle = animations
		advance(60)
		assert(animations == idle, "custom swings continued while disabled")
		controller.disableSwingState = false
		local requireMouse = grand.options["Require mouse down"]
		requireMouse.Enabled = true
		local beforeClick = swings
		advance(30)
		assert(beforeClick == swings, "swung without required input")
		mouseDown = true
		controller:swingSwordAtMouse()
		local manualCount = swings
		advance(10)
		assert(swings == manualCount, "duplicate swing during a manual attack")
		mouseDown = false
		requireMouse.Enabled = false
		advance(90)
		assert(swings >= manualCount + 3, "stalled after manual attack")
		for _ = 1, 60 do
			if wrist.C0 ~= r.CFrame.identity then break end
			advance(1)
		end
		assert(wrist.C0 ~= r.CFrame.identity, "no active swing to cancel")
		toggle(false)
		assert(wrist.C0 == r.CFrame.identity, "wrist left in swing pose")
		assert(not store.KillauraTarget and mobileButton.Visible and patches == 0, "leaked controller or input state")
		advance(30)
		local after = swings
		controller:swingSwordAtMouse()
		advance(60)
		assert(swings == after + 1 and wrist.C0 == r.CFrame.identity, "manual swing failed after disable")
	end
	print(table.concat(names, " + "), "passed")
end
exercise({"Killaura"})
exercise({"grandkillaura"})
exercise({"Killaura"}, 0.28, 0.3)
exercise({"grandkillaura"}, 0.28, 0.3)
exercise({"Killaura", "grandkillaura"})
