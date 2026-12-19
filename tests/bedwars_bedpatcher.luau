-- Run with lune run tests/bedwars_bedpatcher.luau from the repository root.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local start = assert(source:find("run(function()\n\tlocal BedPatcher\n", 1, true))
local code = source:sub(start, assert(source:find("\nend)", start, true)) + 4)

-- Lune's Roblox Vector3 userdata cannot be looked up by value in Layout.
-- Reuse one object per coordinate to match Roblox's vector table keys.
local points, mt = {}, {}
local function point(v)
	points[v] = points[v] or setmetatable({raw = v, Magnitude = vector.magnitude(v)}, mt)
	return points[v]
end
function mt.__add(a, b) return point(a.raw + b.raw) end
function mt.__sub(a, b) return point(a.raw - b.raw) end
function mt.__mul(a, n) return point(a.raw * n) end
function mt.__div(a, n) return point(a.raw / n) end
local function V(x, y, z) return point(vector.create(x, y, z)) end
local normals = {V(1,0,0), V(-1,0,0), V(0,1,0), V(0,-1,0), V(0,0,1), V(0,0,-1)}

local function signal()
	local event = {}
	function event:Connect(fn)
		self.callback = fn
		return {Disconnect = function() self.callback = nil end}
	end
	function event:Fire(value)
		if self.callback then self.callback(value) end
	end
	return event
end

local function player(team)
	return {GetAttribute = function(_, name) return name == "Team" and team end}
end
local mine, friend, enemy = player("Red"), player("Red"), player("Blue")
local function part(pos, name)
	return {
		Position = pos, Name = name,
		IsA = function(_, class) return class == "BasePart" end,
		HasTag = function(_, tag) return tag == name end,
		IsDescendantOf = function() return true end
	}
end
local bed = part(V(30, 0, 0), "bed")
function bed:GetAttribute(name) return name == "TeamRedNoBreak" end
local near, far = V(33, 0, 0), V(39, 0, 0)

local function exercise(fps, cps, cancelDuringSwitch)
	local now, wake, reads = 10, 0, 0
	local added, broken = signal(), signal()
	local blocks, placed, connections = {}, {}, {}
	local settings, switched = {}, nil
	local items = {
		{itemType = "wool_red", tool = {Name = "wool_red"}},
		{itemType = "obsidian", tool = {Name = "obsidian"}}
	}
	local function playAnimation() end
	local function add(pos, name)
		blocks[pos] = part(pos, name)
		added:Fire(blocks[pos])
	end
	local function report(pos, who)
		broken:Fire({player = who, blockRef = {blockPosition = pos / 3}})
	end
	local controller = {}
	function controller:getBlockPosition(pos) return pos / 3 end
	function controller:getStore() return self end
	function controller:getBlockAt(cell)
		reads += 1
		return blocks[cell * 3]
	end
	local module = {Enabled = true}
	function module:CreateModule(o) self.toggle = o.Function return self end
	function module:Clean(connection) table.insert(connections, connection) end
	function module:CreateSlider(o)
		o.Value, o.ListEnabled, o.Enabled = o.Default or (o.List and o.List[1]), o.Default, o.Default == true
		settings[o.Name] = o
		return o
	end
	module.CreateDropdown, module.CreateToggle, module.CreateTextList = module.CreateSlider, module.CreateSlider, module.CreateSlider
	local env = {
		run = function(fn) fn() end, tick = function() return now end,
		task = {wait = coroutine.yield},
		Enum = {NormalId = {GetEnumItems = function() return normals end}},
		Vector3 = {FromNormalId = function(v) return v end, zero = V(0, 0, 0)},
		lplr = mine, workspace = {},
		entitylib = {isAlive = true, character = {RootPart = {Position = far}}},
		vape = {Categories = {World = module}}, vapeEvents = {BreakBlockEvent = {Event = broken}},
		collectionService = {
			GetTagged = function(_, tag) assert(tag == "bed") return {bed} end,
			GetInstanceAddedSignal = function(_, tag) assert(tag == "block") return added end
		},
		switchItem = function(tool) switched = tool.Name return true end,
		store = {blocks = blocks, inventory = {inventory = {items = items}}},
		bedwars = {
			BlockController = controller, AnimationUtil = {playAnimation = playAnimation}, SharedConstants = {BLOCK_PLACE_CPS = cps},
			ItemMeta = {wool_red = {block = {health = 10}}, obsidian = {block = {health = 100}}},
			placeBlock = function(pos, item)
				table.insert(placed, {time = now, pos = pos, item = item})
				add(pos, item)
			end
		}
	}
	add(near, "wool_red")
	luau.load(code, {environment = env})()
	local loop = coroutine.create(function() module.toggle(true) end)
	local function resume()
		local ok, delay = coroutine.resume(loop)
		assert(ok, delay)
		wake = now + (delay or 0)
	end
	local function frames(count)
		for _ = 1, count do
			now += 1 / fps
			if now >= wake and coroutine.status(loop) ~= "dead" then resume() end
		end
	end
	resume()
	local initialReads = reads
	frames(math.floor(fps / 10))
	assert(initialReads > 0 and reads == initialReads, "idle loop keeps polling the block store")

	-- The event can precede the store update. Keep watching until the hole is visible.
	report(near, enemy)
	frames(1)
	assert(#placed == 0, "placed before the block was removed")
	blocks[near] = nil
	frames(2)
	assert(#placed == 1 and placed[1].pos == near, "reported hole still open after two frames")
	assert(placed[1].item == "wool_red", "lost the original block type")
	frames(fps / 2)

	-- Additions should also be remembered by the periodic check if a break event is missed.
	add(far, "obsidian")
	blocks[far] = nil
	frames(fps / 2)
	assert(#placed == 2 and placed[2].pos == far, "missed an added block during periodic checks")
	report(near, friend)
	report(far, mine)
	blocks[near], blocks[far] = nil, nil
	frames(fps / 2)
	assert(#placed == 2, "reversed a teammate's or local player's intentional removal")

	-- Four neighbors normally look like a repairable hole during the full scan.
	-- Keep a teammate's opening until another block is put back in it.
	for _, offset in {V(0,3,0), V(0,-3,0), V(0,0,3), V(0,0,-3)} do
		add(near + offset, "wool_red")
	end
	add(near, "wool_red")
	report(near, friend)
	blocks[near] = nil
	frames(fps * 5)
	assert(#placed == 2, "periodic scan recreated a teammate's gap")

	-- The farther block is reported first and is nearer the player.
	local function reportPair()
		add(far, "obsidian")
		add(near, "wool_red")
		report(far, enemy)
		report(near, enemy)
		blocks[near], blocks[far] = nil, nil
	end
	reportPair()
	frames(2)
	assert(#placed == 3 and placed[3].pos == near, "did not prioritize the block nearest the bed")
	frames(fps / 2)
	assert(#placed == 4 and placed[4].pos == far, "second hole was missed or duplicated")
	assert(placed[4].time - placed[3].time >= 1 / cps - 1e-8, "exceeded BLOCK_PLACE_CPS")

	-- A teammate's removal can also arrive while the second repair waits for its turn.
	reportPair()
	frames(2)
	assert(#placed == 5 and placed[5].pos == near, "expected the second repair to be queued")
	report(far, friend)
	frames(fps / 2)
	assert(#placed == 5, "ignored a teammate's cancellation of a queued repair")

	-- Stop the loop at either yield point, before it can issue another placement.
	settings["Auto Switch"].Enabled = cancelDuringSwitch
	reportPair()
	frames(1)
	local expected = cancelDuringSwitch and 5 or 6
	if cancelDuringSwitch then assert(switched == "wool_red", "did not reach the Auto Switch wait") end
	assert(#placed == expected, "expected a suspended repair at disable")
	module.Enabled = false
	for _, connection in connections do connection:Disconnect() end
	module.toggle(false)
	frames(fps)
	assert(env.bedwars.AnimationUtil.playAnimation == playAnimation, "animation callback was not restored")
	assert(#placed == expected and coroutine.status(loop) == "dead", "continued repairing after disable")
end

exercise(60, 10, false)
exercise(120, 20, true)
print("BedPatcher offline tests passed at 60 and 120 FPS, including disable during Auto Switch")
