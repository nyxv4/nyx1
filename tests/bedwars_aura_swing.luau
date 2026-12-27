-- From the repo root: lune run tests/bedwars_aura_swing.luau
-- Runs the real aura, HitregAdjuster and HitFix code against an offline sword
-- controller. Hits ride the Anchor/Cover engine: the game's sendServerRequest
-- is suppressed and hits are re-sent on a learned 60Hz grid as main+copy pairs.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local hook = assert(source:find("Client.Get = function(self, remoteName", 1, true))
local hookEnd = assert(source:find("local bedtms = {}", hook, true))
local before = assert(source:find("PingComp = ProjectileHitbox:CreateToggle", 1, true))
local _, first = assert(source:find("\nend)\n", before, true))
local last = assert(source:find("-- CatVape compatibility", first, true))
local code = source:sub(hook, hookEnd - 1) .. source:sub(first + 1, last - 1)
local V, zero = r.Vector3.new, r.Vector3.zero
local function noop() end

local function exercise(names, opts)
	opts = opts or {}
	local fps = opts.fps or 120
	local ping = opts.ping or 0.1
	local now, warnings = 100, 0
	local micro = 0
	local function clock() return now end
	local modules, threads, globals = {}, {}, {}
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
	local function signal()
		local s = {list = {}}
		function s:Connect(f)
			local c = {f = f}
			function c.Disconnect() local i = table.find(s.list, c) if i then table.remove(s.list, i) end end
			table.insert(s.list, c)
			return c
		end
		function s:Once(f)
			local c
			c = s:Connect(function(...) c.Disconnect() f(...) end)
			return c
		end
		function s:Fire(...) for _, c in table.clone(s.list) do c.f(...) end end
		function s:Wait() return coroutine.yield() end
		return s
	end
	local heartbeat = signal()
	local frame = 0
	local function advance(frames)
		for _ = 1, frames do
			frame += 1
			now = 100 + frame / fps
			micro = 0
			for thread, deadline in table.clone(threads) do
				if threads[thread] and now + 1e-10 >= deadline then resume(thread) end
			end
			heartbeat:Fire(1 / fps)
		end
	end
	local function option(module, o)
		local value = {Enabled = o.Default == true, Value = o.Default or (o.List and o.List[1]), Object = {}, callback = o.Function, Max = o.Max}
		module.options[o.Name] = value
		return value
	end
	local function create(_, o)
		local module = {options = {}, callback = o.Function, connections = {}, Enabled = false}
		function module:Clean(connection) table.insert(self.connections, connection) end
		function module:Toggle()
			self.Enabled = not self.Enabled
			if not self.Enabled then
				for _, connection in self.connections do
					if type(connection) == "function" then connection()
					elseif connection.Disconnect then connection:Disconnect()
					else connection:Destroy() end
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
		modules[o.Name] = module
		return module
	end

	-- World
	local tool = {Name = "wood_sword", Parent = true, GetAttribute = noop}
	local sword = {tool = tool, toolType = "sword"}
	local root = {Position = zero, CFrame = r.CFrame.identity, Parent = true, AssemblyLinearVelocity = zero,
		IsDescendantOf = function() return true end}
	local part = {Position = V(0, 0, -5), Parent = true, Size = V(2, 2, 1), AssemblyLinearVelocity = zero,
		IsDescendantOf = function() return true end}
	part.CFrame = r.CFrame.new(part.Position)
	local attrs, attrSignals = {}, {}
	local enemy = {PrimaryPart = part, Parent = true,
		GetAttribute = function(_, key) return attrs[key] end,
		GetAttributeChangedSignal = function(_, key) local s = signal() attrSignals[key] = s return s end,
		FindFirstChildOfClass = noop, FindFirstChild = noop}
	local target = {RootPart = part, Character = enemy, Health = 100}
	local character = {PrimaryPart = root, Parent = true, FindFirstChild = noop, GetAttribute = noop}
	local player = {UserId = 7, PlayerGui = {MobileUI = {}}, GetAttribute = noop, Character = character,
		GetNetworkPing = function() return ping end}
	local ent = {isAlive = true, isVulnerable = function() return true end, character = {RootPart = root}}
	local store = {hand = sword, tools = {sword = sword}}

	-- Damage receipts arrive one latency hop after a send the server accepted.
	-- The server counts a hit only when it lands >= window after the last one.
	local sends, natives, receipts, reports, rejected = {}, 0, {}, {}, 0
	local lastAccept = -math.huge
	local window = opts.window or 0.278
	local damageListener
	local damageSignal = signal()
	local remote = {Parent = true, FireServer = function(_, data)
		assert(data.entityInstance == enemy and data.weapon == tool, "wrong target or weapon")
		table.insert(sends, now)
		delay(ping / 2, function()
			if now - lastAccept < window then rejected += 1 return end
			lastAccept = now
			local stamp = now + 0.002
			delay(0.002, function()
				attrs.LastDamageTakenTime, attrs.LastDamagedByUser = stamp, 7
				if attrSignals.LastDamageTakenTime then attrSignals.LastDamageTakenTime:Fire(stamp) end
				if attrSignals.LastDamagedByUser then attrSignals.LastDamagedByUser:Fire(7) end
				table.insert(receipts, now)
				if damageListener then
					damageListener({fromEntity = character, entityInstance = enemy, damageType = 0, damage = 20})
				end
			end)
		end)
	end}
	local client = {}
	function client:Get(name)
		if name == "SwordHit" then
			local call = {instance = remote}
			call.SendToServer = function(_, data) return remote:FireServer(data) end
			return call
		end
		return {}
	end
	local wrapper = {getInstance = function() return enemy end}

	-- The game's own swing event signal plus a 200-priority cooldown gate that
	-- reads event.attackSpeed, exactly like the controller in game.
	local handlers = {}
	local swingEvent = {}
	swingEvent.handlers = handlers
	function swingEvent:setPriority(priority)
		return {connect = function(_, f)
			local h = {priority = priority, f = f}
			table.insert(handlers, h)
			table.sort(handlers, function(a, b) return a.priority < b.priority end)
			return {Destroy = function() local i = table.find(handlers, h) if i then table.remove(handlers, i) end end}
		end}
	end
	function swingEvent:connect(f) return self:setPriority(100):connect(f) end
	local controller = {lastAttack = 0, lastSwing = 0, disableSwingState = false}
	local nextSwing = 0
	swingEvent:setPriority(200):connect(function(event)
		if now < nextSwing then event.cancelled = true else nextSwing = now + event.attackSpeed end
	end)
	-- The game's real send: builds the packet, stamps the cooldown, fires.
	function controller:sendServerRequest(entArg, charge)
		natives += 1
		self.lastAttack = now
		local inst = entArg and entArg.getInstance and entArg:getInstance() or entArg
		remote:FireServer({
			weapon = tool, entityInstance = inst, chargedAttack = {chargeRatio = charge or 0},
			validate = {raycast = {cameraPosition = {value = root.Position}, cursorDirection = {value = V(0, 0, -1)}},
				selfPosition = {value = root.Position}, targetPosition = {value = part.Position}}
		})
	end
	function controller:getHandItem() return store.hand end
	function controller:swingSwordAtMouse()
		local event = {swordType = tool.Name, attackSpeed = 0.3}
		function event:isCancelled() return self.cancelled == true end
		for _, h in table.clone(handlers) do h.f(event) end
		if event.cancelled then return false end
		self.lastSwing = now
		self:sendServerRequest(wrapper, 0)
		return true
	end
	local swingFires = function()
		local event = {swordType = tool.Name, attackSpeed = 0.3}
		function event:isCancelled() return self.cancelled == true end
		for _, h in table.clone(handlers) do h.f(event) end
		return event
	end
	function controller:playSwordEffect() end

	local mobileButton = {Visible = true}
	player.PlayerGui.MobileUI["2"] = mobileButton
	local wrist = {C0 = r.CFrame.identity, Parent = true}
	local camera = {Viewmodel = {RightHand = {RightWrist = wrist}}}
	for _, node in {camera, camera.Viewmodel, camera.Viewmodel.RightHand} do
		node.FindFirstChild = function(self, key) return self[key] end
	end
	local animations, scans, switches = 0, 0, 0
	local function makeTween(_, joint, _, goal)
		return {
			Play = function() animations += 1 joint.C0 = goal.C0 end,
			Cancel = noop, Destroy = noop,
			Completed = {Wait = function() coroutine.yield() end}
		}
	end
	ent.AllPosition = function(query)
		scans += 1
		if (part.Position - root.Position).Magnitude > query.Range then return {} end
		return {target}
	end
	local mouseDown = false
	local disconnect
	local cleaners = {}
	local env = {
		Client = client, OldGet = function() return {instance = remote, SendToServer = function(_, data) return remote:FireServer(data) end} end,
		Reach = {}, HitBoxes = {},
		vapeEvents = {EntityDamageEvent = {Event = damageSignal}},
		vape = {Clean = function(_, f) table.insert(cleaners, f) end,
			CreateNotification = function(_, _, body) table.insert(reports, body) end,
			Categories = {Blatant = {CreateModule = create}, Combat = {CreateModule = create}, Legit = {CreateModule = create}},
			Libraries = {auraanims = {Normal = {{Time = 0.1, CFrame = r.CFrame.new(1, 0, 0)}}}}},
		task = {spawn = spawn, wait = coroutine.yield, delay = delay, defer = spawn, cancel = function(t) threads[t] = nil end},
		run = function(f) f() end, tick = clock,
		os = {clock = function() micro += 1e-6 return now + math.min(micro, 1.5 / fps) end},
		workspace = {GetServerTimeNow = clock},
		runService = {Heartbeat = heartbeat},
		inputService = {TouchEnabled = false, MouseEnabled = true,
			IsMouseButtonPressed = function(_, key)
				assert(key == r.Enum.UserInputType.MouseButton1)
				return mouseDown
			end,
			IsGamepadButtonDown = function() return false end,
			InputBegan = signal()},
		sortmethods = {},
		debug = {setupvalue = function() end, getconstants = function() return {} end, getupvalues = function() return {} end},
		gameCamera = camera, TweenInfo = {new = function() return {} end}, tweenService = {Create = makeTween},
		entitylib = ent, targetinfo = {Targets = {}}, store = store, switchItem = function() switches += 1 end,
		liveHandTool = function() return store.hand and store.hand.tool end,
		getgenv = function() return globals end, remotes = {AttackEntity = "SwordHit"},
		lplr = player,
		bedwars = {ClientSyncEvents = {SwordSwing = swingEvent}, SwordController = controller, Client = client,
			ItemMeta = {wood_sword = {displayName = "Sword", sword = {attackSpeed = 0.3, attackRange = 14.4}}},
			AppController = {isLayerOpen = function() return false end}, UILayers = {}},
		game = {GetService = function() return nil end},
		Vector3 = r.Vector3, CFrame = r.CFrame, Enum = r.Enum, RaycastParams = {new = function() return {} end},
		replicatedStorage = {WaitForChild = function(self) return self end, FindFirstChild = noop},
		warn = function(message) warnings += 1 print("[warn]", message) end
	}
	luau.load(code, {environment = env})()

	local adjuster, fix = modules.HitregAdjuster, modules.HitFix
	assert(adjuster and fix and adjuster.options.Hitreg.Value == 36)

	-- The swing-event hooks rewrite the cooldown to 0 while the adjuster is on
	-- and restore the real speed for everyone else.
	local hookAt = {}
	for _, h in handlers do hookAt[h.priority] = h.f end
	local early, restore, record = hookAt[150], hookAt[300], hookAt[500]
	assert(early and restore and record, "missing priority swing hooks")
	local event = {swordType = "wood_sword", attackSpeed = 0.3}
	early(event) restore(event) record(event)
	assert(event.attackSpeed == 0.3, "rewrote cooldown while adjuster off")
	adjuster:Toggle()
	event = {swordType = "wood_sword", attackSpeed = 0.3}
	early(event)
	assert(event.attackSpeed == 0, "adjuster did not clear the game cooldown")
	restore(event)
	assert(event.attackSpeed == 0.3, "adjuster did not restore the event speed")

	-- A manual swing while the adjuster is on is swallowed and re-sent later.
	local before = #sends
	controller:swingSwordAtMouse()
	assert(natives == 0, "native hit packet escaped the adjuster hook")
	for _ = 1, fps do
		advance(1)
		if #sends > before then break end
	end
	assert(#sends > before, "adjuster never re-sent the queued hit")

	-- Auras drive the same engine; hits appear shortly after enabling.
	for _, name in names do modules[name]:Toggle() end
	controller.lastAttack = 0
	advance(3)
	local firstAt = #sends
	advance(10 * fps)
	local sent = #sends - firstAt
	-- Pair sends count once per slot: group sends closer than half a tick.
	local slots, lastSlot = 0, -1
	for _, t in sends do
		if t - lastSlot > 0.03 then slots += 1 lastSlot = t end
	end
	if opts.debug then
		local prev
		for i, t in sends do print(string.format("%d %.3f %s", i, t, prev and string.format("%.4f", t - prev) or "")) prev = t end
	end
	assert(sent >= 30, ("only %d sends in 10s"):format(sent))
	assert(slots >= 30, ("only %d hit slots in 10s"):format(slots))
	for _, name in names do modules[name]:Toggle() end
	local stopped = #sends
	advance(fps)
	assert(#sends <= stopped + 2, "kept sending after disable")

	-- Out of reach stops, back in reach resumes.
	for _, name in names do modules[name]:Toggle() end
	part.Position = V(0, 0, -30)
	part.CFrame = r.CFrame.new(part.Position)
	local hold = #sends
	advance(fps)
	assert(#sends == hold, "sent while target out of reach")
	part.Position = V(0, 0, -5)
	part.CFrame = r.CFrame.new(part.Position)
	advance(fps)
	assert(#sends > hold, "did not resume when target returned")
	for _, name in names do modules[name]:Toggle() end

	-- Damage receipts feed the anchor without errors.
	assert(#receipts > 0, "no damage receipts were delivered")
	adjuster:Toggle()

	for _, c in cleaners do
		if type(c) == "function" then c() elseif c.Disconnect then c:Disconnect() end
	end
	for _, h in handlers do assert(h.priority == 200, "swing listener leaked") end
	assert(warnings == 0, "script warned during run")
	print(table.concat(names, " + "), "passed", fps, "FPS:", sent, "sends in", slots, "slots,", #receipts, "receipts")
end

exercise({"Killaura"})
exercise({"Killaura"}, {fps = 240})
exercise({"grandkillaura"})
exercise({"Killaura", "grandkillaura"})
print("all passed")
