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
local function exercise(names, cooldown, baseCooldown, test)
	local fps = test and test.fps or 60
	cooldown = cooldown or 0.3
	local now, attempts, swings, warnings = 100, 0, 0, 0
	local function clock() return now end
	local modules, threads, globals = {}, {}, {}
	-- Resume a sleeping task on the first frame at or after its deadline.
	local function resume(thread, ...)
		local ok, waitSeconds = coroutine.resume(thread, ...)
		assert(ok, waitSeconds)
		if coroutine.status(thread) == "dead" then
			threads[thread] = nil
		else
			threads[thread] = now + (waitSeconds or 0)
		end
	end
	local function spawn(fn, ...)
		local thread = coroutine.create(fn)
		resume(thread, ...)
		return thread
	end
	local function delay(seconds, fn)
		local thread = coroutine.create(fn)
		threads[thread] = now + seconds
		return thread
	end
	local frame = 0
	local function advance(frames)
		for _ = 1, frames do
			frame += 1
			now = 100 + frame / fps
			for thread, deadline in table.clone(threads) do
				if threads[thread] and now + 1e-10 >= deadline then resume(thread) end
			end
		end
	end
	local function option(module, opts)
		local value = {Enabled = opts.Default == true, Value = opts.Default or (opts.List and opts.List[1]), Object = {}, callback = opts.Function, Max = opts.Max}
		module.options[opts.Name] = value
		return value
	end
	local function create(_, opts)
		local module = {options = {}, callback = opts.Function, connections = {}, Enabled = false}
		function module:Clean(connection) table.insert(self.connections, connection) end
		function module:Toggle()
			self.Enabled = not self.Enabled
			if not self.Enabled then
				for _, connection in self.connections do
					if type(connection) == "function" then connection() else connection:Disconnect() end
				end
				table.clear(self.connections)
			end
			spawn(self.callback, self.Enabled)
		end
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
	swingEvent.handlers = {}
	swingEvent.setPriority = function(_, priority)
		return {connect = function(_, callback)
			swingEvent.handlers[priority] = callback
			return {Destroy = function() swingEvent.handlers[priority] = nil end}
		end}
	end
	local fail, decline, falseAfterSwing = false, false, false
	local receipts, reports, swingTimes = {}, {}, {}
	local damageListener
	local damageSignal = {Connect = function(_, callback)
		assert(not damageListener, "duplicate damage listener")
		damageListener = callback
		return {Disconnect = function() damageListener = nil end}
	end}
	local character = {PrimaryPart = root, GetAttribute = noop, FindFirstChild = noop}
	local player = {PlayerGui = {MobileUI = {}}, GetAttribute = noop, Character = character}
	local function nativeSend(self, request, stamp)
		assert(self == controller and stamp == now, "delayed native request")
		local result = client:Get("SwordHit"):SendToServer(request)
		return result, stamp
	end
	controller.sendServerRequest = nativeSend
	local function hold() error("changed manual hold-to-swing") end
	controller.disableHoldAutoSwing, controller.enableHoldAutoSwing = hold, hold
	function controller:swingSwordAtMouse()
		attempts += 1
		if decline then decline = false return false end
		if fail then fail = false error("temporary controller failure") end
		assert(now >= self.lastAttack + cooldown, "swing during cooldown")
		local request = {validate = {selfPosition = {value = root.Position}, targetPosition = {value = other.Position}}}
		local result, stamp = self:sendServerRequest(request, now)
		assert(result == request and stamp == now, "controller hit swallowed or changed")
		table.insert(swingTimes, now)
		self.lastAttack, self.lastSwing = now, now
		if swingListener then
			local event = {swordType = sword.tool.Name, attackSpeed = cooldown}
			swingListener(event)
			assert(event.attackSpeed == cooldown, "changed the game's swing event")
		end
		swings += 1
		if test then
			-- Only the mock emits receipts. In the jitter case some never arrive.
			local index = swings
			if not test.jitter or index % 5 ~= 0 then
				local latency = 0.2 + (test.jitter and (index % 3 - 1) * 0.12 or 0)
				delay(latency, function()
					table.insert(receipts, now)
					if damageListener then
						damageListener({fromEntity = index % 2 == 0 and character or player, entityInstance = target.Character, damageType = 0, damage = 10})
					end
				end)
			end
		end
		if falseAfterSwing then falseAfterSwing = false return false end
	end
	local function inactive() return {} end
	local grandOnly = #names == 1 and names[1] == "grandkillaura"
	local patches, switches, scans, animations = 0, 0, 0, 0
	local mobileButton = {Visible = true}
	player.PlayerGui.MobileUI["2"] = mobileButton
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
			Completed = {Wait = function() coroutine.yield() end}
		}
	end
	ent.AllPosition = function(query)
		scans += 1
		if (other.Position - root.Position).Magnitude > query.Range then return {} end
		return {target}
	end
	local env = {
		Client = client, OldGet = function() return {SendToServer = forward} end, Reach = {}, HitBoxes = {},
		vapeEvents = {EntityDamageEvent = {Event = damageSignal}},
		vape = {Clean = function(_, f) disconnect = f end,
			CreateNotification = function(_, name, body) assert(name == "HitFix") table.insert(reports, body) end,
			Categories = {Blatant = {CreateModule = create}, Combat = {CreateModule = create}, Legit = {CreateModule = create}},
			Libraries = {auraanims = {Normal = {{Time = 0.1, CFrame = r.CFrame.new(1, 0, 0)}}}}},
		task = {spawn = spawn, wait = coroutine.yield, delay = delay, defer = spawn, cancel = function(t) threads[t] = nil end},
		run = function(f) f() end, tick = clock, os = {clock = clock}, workspace = {GetServerTimeNow = clock},
		runService = {Heartbeat = {Wait = function() coroutine.yield() end}}, inputService = {TouchEnabled = grandOnly, IsMouseButtonPressed = function(_, key)
			assert(key == r.Enum.UserInputType.MouseButton1)
			return mouseDown
		end}, sortmethods = {},
		debug = {setupvalue = function() patches += 1 end},
		gameCamera = camera, TweenInfo = {new = inactive}, tweenService = {Create = makeTween},
		entitylib = ent, targetinfo = {Targets = {}}, store = store, switchItem = function() switches += 1 end,
		liveHandTool = function() return store.hand and store.hand.tool end,
		getgenv = function() return globals end, remotes = {},
		lplr = player,
		bedwars = {ClientSyncEvents = {SwordSwing = swingEvent}, SwordController = controller, ItemMeta = {wood_sword = {displayName = "Sword", sword = {attackSpeed = baseCooldown or cooldown, attackRange = 14}}},
			Client = {GetNamespace = noop, Get = inactive}},
		Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, RaycastParams = {new = inactive},
		replicatedStorage = {WaitForChild = function(self) return self end, FindFirstChild = noop},
		warn = function(message) assert(message:find("temporary controller failure", 1, true), message) warnings += 1 end
	}
	if test and test.noSignal then env.bedwars.ClientSyncEvents.SwordSwing = nil end
	luau.load(code, {environment = env})()
	local adjuster, fix = modules.HitregAdjuster, modules.HitFix
	if test and test.direct then
		test.direct({
			env = env, modules = modules, controller = controller, player = player, other = other,
			target = target, sword = sword, advance = advance, clock = clock, reports = reports, event = swingEvent, unload = function() disconnect() end
		})
		return
	end
	assert(adjuster and fix and adjuster.options.Hitreg.Value == 36)
	if test and test.noSignal then
		fix:Toggle()
		assert(fix.Enabled and not damageListener and #reports == 0, "HitFix turned itself off without the swing signal")
		controller.lastAttack = 0
		controller:swingSwordAtMouse()
		assert(forwarded == 1, "no manual input without signal")
		return
	end
	if test then
		if test.limit then adjuster.options.Hitreg.Value = test.limit end
		controller.lastAttack = 0
		adjuster:Toggle()
		fix:Toggle()
		local aura = modules[names[1]]
		aura:Toggle()
		assert(swings == 1 and swingTimes[1] == now and damageListener, "first input delayed")
		damageListener({fromEntity = target.Character, entityInstance = character, damageType = 0, damage = 1})
		damageListener({fromEntity = player, entityInstance = player, damageType = 0, damage = 1})
		damageListener({fromEntity = character, entityInstance = target.Character, damageType = 1, damage = 1})
		damageListener({fromEntity = character, entityInstance = target.Character, damageType = 0, damage = 0})
		advance(10 * fps - 1)
		aura:Toggle()
		local expected, deadline = 0, 0
		local spacing = math.max(cooldown, 10 / (test.limit or 36))
		for i = 0, 10 * fps - 1 do
			local t = 100 + i / fps
			if t >= deadline then
				expected += 1
				assert(swingTimes[expected] == t, ("missed eligible frame %d at %d FPS, swing %d"):format(i, fps, expected))
				deadline = t + spacing
			end
		end
		local inWindow = #receipts
		assert(swings == expected and attempts == swings and forwarded == swings and warnings == 0)
		advance(fps)
		assert(#receipts == swings - (test.jitter and math.floor(swings / 5) or 0), "mock delivery count")
		assert(#reports == 1 and reports[1] == ("10s · %d swings · %d melee damage events"):format(swings, inWindow), "bad 10s report")
		assert(controller.sendServerRequest == nativeSend and patches == 0, "patched native controller")
		assert(swings == expected and forwarded == swings, "late response triggered more input")
		assert(fix.Enabled, "HitFix turned itself off after the sample")
		fix:Toggle()
		assert(not damageListener, "HitFix listener leaked")
		adjuster:Toggle()
		assert(not damageListener and controller.sendServerRequest == nativeSend and patches == 0, "toggle leaked")
		if not test.jitter then
			print(names[1], fps, "FPS", cooldown, "s cooldown, limit", test.limit or 36, "swings", swings, "mock receipts by 10s", inWindow)
		end
		disconnect()
		return
	end
	if #names == 1 then
		-- Count controller calls separately from damage. No server is involved.
		controller.lastAttack = 0
		local module = modules[names[1]]
		-- One refusal with no native timestamp must not cost an entire cooldown.
		decline = names[1] == "Killaura" and not baseCooldown
		local refused = decline
		module.Enabled = true
		spawn(module.callback, true)
		advance(2)
		if refused then assert(attempts == 1 and swings == 0, "retried before backoff elapsed") end
		advance(597)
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
	-- Toggling off while the measurement is pending must leave manual input intact.
	adjuster:Toggle()
	fix:Toggle()
	controller.lastAttack = 0
	controller:swingSwordAtMouse()
	assert(swings == 1 and attempts == 1 and forwarded == 1, "manual input blocked by monitor or limiter")
	fix:Toggle()
	adjuster:Toggle()
	swings, attempts, forwarded = 0, 0, 0
	assert(not damageListener and controller.sendServerRequest == nativeSend and patches == 0)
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
	-- A mid-fight refusal without a swing releases the slot after a short backoff.
	decline = true
	local before = swings
	for _ = 1, 20 do
		advance(1)
		if not decline then break end
	end
	assert(not decline and swings == before and attempts == swings + 2, "missed mid-fight refusal")
	advance(2)
	assert(swings == before and attempts == swings + 2, "retried immediately")
	advance(3)
	assert(swings == before + 1 and attempts == swings + 2, "lost slot after refusal")
	-- A false result with native evidence remains subject to the full cooldown.
	falseAfterSwing = true
	advance(22)
	assert(not falseAfterSwing and warnings == 1 and attempts == swings + 2, "retried a completed swing")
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
	if #names == 1 then
		local aura = modules[names[1]]
		assert(patches == 0, "disable rewrote the sword controller with custom animation off")
		assert(mobileButton.Visible, "manual sword button hidden")
		assert(switches == 0, "kept switching while already holding the sword")
		local custom = aura.options["Custom Animation"]
		custom.Enabled = true
		custom.callback(true)
		local before, initial = scans, swings
		aura:Toggle()
		aura:Toggle()
		advance(60)
		if grandOnly then
			assert(scans - before == 61, "duplicate Grand loop after quick toggle")
		else
			assert(scans - before <= 21, "duplicate Killaura loop after quick toggle")
		end
		assert(animations > 0 and animations == swings - initial, "animation out of sync with swings")
		controller.disableSwingState = true
		advance(5)
		local idle = animations
		advance(60)
		assert(animations == idle, "custom swings continued while disabled")
		controller.disableSwingState = false
		decline = true
		advance(2)
		assert(not decline and animations == idle, "rejected swing played a custom animation")
		advance(5)
		assert(animations == idle + 1, "swing did not recover after refusal")
		if grandOnly then
			local requireMouse = aura.options["Require mouse down"]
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
		end
		for _ = 1, 60 do
			if wrist.C0 ~= r.CFrame.identity then break end
			advance(1)
		end
		assert(wrist.C0 ~= r.CFrame.identity, "no active swing to cancel")
		aura:Toggle()
		assert(wrist.C0 == r.CFrame.identity, "wrist left in swing pose")
		assert(not store.KillauraTarget and mobileButton.Visible and patches == 0, "leaked controller or input state")
		advance(30)
		local after = swings
		controller:swingSwordAtMouse()
		advance(60)
		assert(swings == after + 1 and wrist.C0 == r.CFrame.identity, "manual swing failed after disable")
	end
	if #names == 2 then
		for _, name in names do
			modules[name].options["Custom Animation"].Enabled = true
		end
		modules.grandkillaura.options["Update rate"].Value = 10
		local initial = swings
		advance(120)
		assert(swings > initial and animations == swings - initial, "duplicate animations across auras")
	end
	assert(#reports == 0 and not damageListener, "stale HitFix report")
	print(table.concat(names, " + "), "passed")
end
exercise({"Killaura"})
exercise({"grandkillaura"})
exercise({"Killaura"}, 0.28, 0.3)
exercise({"grandkillaura"}, 0.28, 0.3)
exercise({"Killaura", "grandkillaura"})

-- Timing uses the real aura callbacks on [0, 10s). Compare all eligible
-- frames against the mock weapon clock, then drain outstanding receipts.
for _, fps in {100, 120, 144, 165, 240, 360, 1000, 9999} do
	for _, cooldown in {0.3, 0.28} do
		for _, jitter in {false, true} do
			for _, name in {"Killaura", "grandkillaura"} do
				exercise({name}, cooldown, 0.3, {fps = fps, jitter = jitter})
			end
		end
	end
end
exercise({"Killaura"}, 0.21, nil, {fps = 120, limit = 20})
exercise({"Killaura"}, 0.3, nil, {fps = 120, noSignal = true})

-- Direct sends: count hits on [0, 10s) and check spacing at every frame rate.
local function direct(name, fps, opts)
	exercise({name}, 0.3, nil, {fps = fps, direct = function(t)
		local sends, floor = {}, opts.floor or 0.2749
		local remote = {Parent = true, FireServer = function(_, data)
			assert(data.entityInstance == t.target.Character and data.weapon == t.sword.tool)
			table.insert(sends, t.clock())
		end}
		t.env.bedwars.Client.Get = function() return {instance = remote} end
		t.controller.swingSwordAtMouse = function() error("native swing used with the remote available") end
		t.controller.lastAttack = 0
		if opts.fury then
			t.player.Character.GetAttribute = function(_, key) return key == "StatusEffect_fury_potion" and 1000 or nil end
		end
		if opts.limit then
			t.modules.HitregAdjuster:Toggle()
			t.modules.HitregAdjuster.options.Hitreg.Value = opts.limit
		end
		t.modules.HitFix:Toggle()
		t.modules[name]:Toggle()
		assert(#sends == 1 and sends[1] == t.clock(), "first hit delayed")
		t.advance(10 * fps - 1)
		for i = 2, #sends do
			assert(sends[i] - sends[i - 1] >= floor, ("%d FPS: gap %.4f"):format(fps, sends[i] - sends[i - 1]))
		end
		assert(#sends == opts.expect, ("%s %d FPS: %d hits"):format(name, fps, #sends))
		t.advance(fps)
		assert(#t.reports == 1 and t.reports[1]:find(opts.expect .. " swings", 1, true), t.reports[1])
		assert(t.modules.HitFix.Enabled, "HitFix turned itself off")
		-- A manual hit restarts the shared cooldown.
		local manual, count = t.clock(), #sends
		t.controller.lastAttack = manual
		t.advance(fps)
		assert(sends[count + 1] - manual >= floor, "hit too soon after a manual hit")
		-- Coming back into reach must hit on the next poll.
		t.other.Position = r.Vector3.new(0, 0, -40)
		t.advance(fps)
		count = #sends
		t.other.Position = r.Vector3.new(0, 0, -5)
		local back = t.clock()
		t.advance(fps)
		assert(sends[count + 1] - back <= 0.08, "slow to resume")
		print(name, fps, "FPS direct hits", opts.expect)
	end})
end
for _, fps in {100, 120, 144, 165, 240, 360, 1000, 9999} do
	for _, name in {"Killaura", "grandkillaura"} do
		direct(name, fps, {expect = 36})
		direct(name, fps, {expect = 36, limit = 36})
		direct(name, fps, {expect = 20, limit = 20})
	end
end
direct("Killaura", 240, {expect = 71, fury = true, floor = 0.132})

-- Manual swings: only the cooldown stage sees the shorter value.
exercise({"Killaura"}, 0.3, nil, {direct = function(t)
	local early, late = t.event.handlers[150], t.event.handlers[300]
	local event = {swordType = "wood_sword", attackSpeed = 0.3}
	early(event) late(event)
	assert(event.attackSpeed == 0.3, "changed manual cooldown while disabled")
	t.modules.HitregAdjuster:Toggle()
	early(event)
	assert(math.abs(event.attackSpeed - 0.2855) < 1e-6)
	late(event)
	assert(event.attackSpeed == 0.3, "event speed not restored")
	t.unload()
	assert(not next(t.event.handlers), "swing listener leaked")
	-- HitFix swaps only the raycast and restores the original on disable.
	local world, current = t.env.workspace, t.env.workspace
	t.env.bedwars.QueryUtil = {raycast = function(_, a, b) return a + b end}
	t.env.debug.getconstants = function() return {"Raycast"} end
	t.env.debug.getupvalues = function() return {1, current} end
	t.env.debug.setupvalue = function(_, i, value) assert(i == 2) current = value end
	t.modules.HitFix:Toggle()
	assert(current ~= world and current:Raycast(2, 3) == 5 and current:GetServerTimeNow() == t.clock())
	t.modules.HitFix:Toggle()
	assert(current == world, "raycast not restored")
	print("Manual cooldown + HitFix raycast passed")
end})
