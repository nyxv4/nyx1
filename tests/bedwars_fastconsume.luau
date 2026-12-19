-- Run with lune run tests/bedwars_fastconsume.luau from the repository root.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local registration = assert(source:find("local FastConsume = vape.Categories.Inventory:CreateModule", 1, true))
local first = assert(source:sub(1, registration):match(".*()run%(function%(%)\n"))
local last = assert(source:find("\nend)", registration, true))

local apple, sword = {Name = "apple"}, {Name = "sword"}
local hand = {Value = apple}
local character = {FindFirstChild = function(_, name)
	assert(name == "HandInvItem")
	return hand
end}
local starts, notices = 0, 0
local function nativeStart(self, marker)
	starts += 1
	return self.durationSeconds, nil, marker
end
local function progress() end
local class = {startClick = nativeStart, showProgress = progress}
local bedwars = {ClickHold = class, ItemMeta = {apple = {consumable = {}}, sword = {}}}
local toggle, slider
local inventory = {}
function inventory:CreateModule(config)
	assert(config.Name == "FastConsume")
	toggle = config.Function
	return self
end
function inventory:CreateSlider(config)
	assert(config.Name == "Multiplier" and config.Min == 0 and config.Max == 100)
	slider = {Value = config.Default or config.Min}
	return slider
end
luau.load(source:sub(first, last + 4), {environment = {
	run = function(fn) fn() end, vape = {Categories = {Inventory = inventory}},
	bedwars = bedwars, lplr = {Character = character}, store = {hand = {tool = apple}},
	notif = function() notices += 1 end
}})()

local function check(hold, value, expected)
	slider.Value = value
	local before = starts
	local duration, gap, marker = class.startClick(hold, "held")
	assert(starts == before + 1 and gap == nil and marker == "held", "native call or return values changed")
	assert(math.abs(duration - expected) < 1e-6, ("expected %.3f, got %.3f"):format(expected, duration))
	assert(class.showProgress == progress, "native progress handler changed")
end
local a = {durationSeconds = 1, onComplete = function() error("unexpected completion") end}
local b = {durationSeconds = 0.3}
toggle(true)
local wrapper = class.startClick
toggle(true)
assert(class.startClick == wrapper, "duplicate wrapper")
check(a, 0, 0.8)
check(a, 0, 0.8)
check(a, 40, 1)
check(a, 60, 1.5)
check(b, 20, 0.15)
check({durationSeconds = 0.03}, 0, 0.03)
check({durationSeconds = 0}, 0, 0)

-- Reusing the same hold for a different item must not carry over its adjustment.
hand.Value = sword
check(a, 0, 1)
hand.Value = nil
check(b, 0, 0.3)
hand.Value = apple
check(a, 0, 0.8)
a.durationSeconds = 1.5
check(a, 0, 1.3)
check(b, 0, 0.1)
b.durationSeconds = 0.6
toggle(false)
assert(a.durationSeconds == 1.5 and b.durationSeconds == 0.6, "disable overwrote an external change")
assert(class.startClick == nativeStart)

-- Leave later wrappers intact, including a caller retaining our old function.
toggle(true)
check(a, 0, 1.3)
local installed = class.startClick
local function later(...) return installed(...) end
class.startClick = later
toggle(false)
assert(class.startClick == later and a.durationSeconds == 1.5)
check(a, 0, 1.5)
bedwars.ClickHold = nil
toggle(true)
assert(notices == 1, "missing ClickHold should warn")
toggle(false)
print("FastConsume timing, native handling, item changes and cleanup passed")
