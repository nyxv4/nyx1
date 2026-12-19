-- Run with lune run tests/bedwars_kitrender.luau from the repository root.
-- Exercise the actual draft UI against a mock roster and preloaded match history.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local source = fs.readFile("games/6872274481.lua"):gsub("\r\n", "\n")
local first = assert(source:find("run(function()\n\tlocal KitRender\n", 1, true))
local last = assert(source:find("\nend)", first, true))
local code = source:sub(first, last - 1) .. "\n expose(scanDraft, cleanupVisuals, lastKitCache, partyCache)\nend)"
local V = r.Vector2.new
local function make(kind, name, parent)
	local object = r.Instance.new(kind)
	object.Name, object.Parent = name, parent
	return object
end

local players = {}
local function addPlayer(name, id, team, kit)
	local p = make("Player", name)
	p.UserId, p.DisplayName = id, name
	p:SetAttribute("PlayingAsKits", kit)
	p:SetAttribute("Team", team)
	p:SetAttribute("PlayerLevel", 10 + id)
	table.insert(players, p)
	return p
end
local mine = addPlayer("Local", 1, "Red", "none")
local enemy = addPlayer("North", 2, "Blue", "mimic")
local friend = addPlayer("South", 3, "Red", "elk_master")
local other = addPlayer("West", 4, "Blue", "elk_master")
local gui = make("PlayerGui", "PlayerGui", mine)
local service = {LocalPlayer = mine}
function service:GetPlayers() return players end
function service:GetPlayerByUserId(uid)
	for _, p in players do
		if p.UserId == uid then return p end
	end
end
r.implementMethod("Player", "WaitForChild", function(p, name) return p:FindFirstChild(name) end)

local options, module = {}, {Enabled = true}
function module:CreateModule(config)
	self.toggle = config.Function
	return self
end
function module:CreateToggle(o)
	o.Enabled, o.Value, o.Object = o.Default == true, o.Default, {}
	options[o.Name] = o
	return o
end
module.CreateSlider = module.CreateToggle
local meta = {none = {renderImage = "rbxassetid://10"}, elk_master = {renderImage = ""}}
local gold = "rbxassetid://77"
local milo, sigrid = "rbxassetid://20", "rbxassetid://30"
local scan, clear, history, parties
local scanner
local function step()
	local ok, result = coroutine.resume(scanner)
	assert(ok, result)
end
local env = {
	playersService = service, run = function(fn) fn() end, vape = {Categories = {Utility = module}},
	task = {
		spawn = function(fn)
			assert(not scanner, "unexpected additional task")
			scanner = coroutine.create(fn)
			step()
			return scanner
		end,
		wait = coroutine.yield,
		cancel = function(thread)
			assert(thread == scanner, "incorrect scanner cancelled")
			coroutine.close(thread)
			scanner = nil
		end
	},
	bedwars = {BedwarsKitMeta = meta, RankMeta = {gold = {image = gold}}},
	kitImageIds = {mimic = milo, elk_master = sigrid, none = "rbxassetid://11"},
	Instance = r.Instance, Enum = r.Enum, UDim = r.UDim, UDim2 = r.UDim2, Vector2 = r.Vector2, Color3 = r.Color3,
	-- Surface per-card errors that the live scanner isolates.
	pcall = function(fn, ...) return true, fn(...) end,
	expose = function(a, b, c, d) scan, clear, history, parties = a, b, c, d end
}
luau.load(code, {environment = env})()
history[2] = {"elk_master", "mimic", "elk_master", "mimic", "elk_master"}
history[4] = {"mimic"}
parties[2], parties[4] = {[4] = 2}, {[2] = 2}

local draft = make("ScreenGui", "MatchDraftApp", gui)
draft.AbsoluteSize, draft.AbsolutePosition = V(628, 611), V(0, 36)
local function avatarId(id) return "rbxthumb://type=AvatarHeadShot&w=150&id=" .. id .. "&h=150" end
local function card(p, kind, x)
	local host = make("Frame", "MatchDraftPlayerCard", draft)
	host.AbsolutePosition, host.AbsoluteSize = V(x, 5), V(300, 64)
	host.ClipsDescendants = true
	local label = make("TextLabel", "PlayerName", host)
	label.Text = p.Name
	label.AbsolutePosition, label.AbsoluteSize = V(x + 65, 8), V(115, 17)
	local avatar = make(kind, "PlayerRender", host)
	avatar.Image = avatarId(p.UserId)
	avatar.AbsolutePosition, avatar.AbsoluteSize = V(x + 4, 9), V(56, 56)
	return host, avatar, label
end
local function icon(host) return host:FindFirstChild("aerov4KitRender", true) end
local function level(host) return host:FindFirstChild("aerov4KitLevel", true) end
local function recent(host) return host:FindFirstChild("aerov4LastKit", true) end
local function empty(host) return not (icon(host) or level(host) or recent(host)) end
local a, image, label = card(enemy, "ImageLabel", 0)
local b = card(other, "ImageButton", 300)
local c = card(friend, "ImageLabel", 600)
scan(draft)
assert(icon(a) and icon(a).Image == milo, "specific fallback should beat generic metadata")
assert(icon(b) and icon(b).Image == sigrid, "button avatar with empty kit metadata")
assert(empty(c), "teammate")
assert(a.ClipsDescendants and b.ClipsDescendants, "native clipping changed")
assert(level(a) and level(a).Text:find("12", 1, true), "player level")
local party = icon(a):FindFirstChild("aerov4Party", true)
assert(party and party.Visible and party.Text == "1", "shared history indicator")
assert(recent(a):FindFirstChild("Render", true).Image == sigrid, "previous kit")

local original = icon(a)
enemy:SetAttribute("PlayingAsKits", "none, MIMIC")
scan(draft)
assert(icon(a) == original and icon(a).Image == milo, "normalized kit list")
meta.mimic = {renderImage = "rbxassetid://40"}
scan(draft)
assert(icon(a).Image == meta.mimic.renderImage, "live metadata takes priority")
meta.mimic.renderImage = 41
scan(draft)
assert(icon(a).Image == "rbxassetid://41", "numeric kit image id")
enemy:SetAttribute("PlayingAsKits", nil)
scan(draft)
assert(icon(a).Image == meta.none.renderImage, "unpicked kit should clear the previous image")
enemy:SetAttribute("PlayingAsKits", "elk_master")
scan(draft)
assert(icon(a) == original and icon(a).Image == sigrid, "live kit update")
meta.mimic = nil

for _, count in {1, 2, 3, 4, 5, 2} do
	options["last match count"].Value = count
	scan(draft)
	scan(draft)
	local current, slots = 0, {}
	for _, obj in a:GetDescendants() do
		if obj.Name == "aerov4KitRender" then current += 1 end
		if obj.Name == "aerov4LastKit" then
			local slot = obj:GetAttribute("Slot")
			assert(slot >= 1 and slot <= count and not slots[slot], "stale or duplicate slot")
			assert(obj.Visible and obj:GetAttribute("UserId") == enemy.UserId, "wrong history owner")
			slots[slot] = true
		end
	end
	assert(current == 1, "repeated scans duplicated the current kit")
	for i = 1, count do assert(slots[i], "missing history slot " .. i) end
end

-- Use the actual relative positions to check both team columns at several card scales.
options["last match count"].Value = 5
for _, dimensions in {{300, 64}, {155, 56}, {460, 84}} do
	local w, h = dimensions[1], dimensions[2]
	for _, mirrored in {false, true} do
		local cardX = mirrored and w - h + 4 or 4
		a.AbsoluteSize = V(w, h)
		image.AbsolutePosition, image.AbsoluteSize = V(cardX, 9), V(h - 8, h - 8)
		label.AbsolutePosition, label.AbsoluteSize = V(mirrored and 4 or h, 8), V(w - h - 8, 17)
		scan(draft)
		local tiles = {[1] = assert(icon(a))}
		for _, obj in a:GetDescendants() do
			if obj.Name == "aerov4LastKit" then tiles[1 + obj:GetAttribute("Slot")] = obj end
		end
		assert(#tiles >= 2 and #tiles <= 6 and (w < 300 or #tiles == 6), "history did not fit card")
		local edge = mirrored and cardX or cardX + h - 8
		for _, tile in tiles do
			local x, y = w * tile.Position.X.Scale, h * tile.Position.Y.Scale
			local width, height = w * tile.Size.X.Scale, h * tile.Size.Y.Scale
			assert(width > 0 and math.abs(width - height) < 0.01, "kit icon stretched")
			assert(x >= 0 and x + width <= w and y >= 20 and y + height <= h, "kit icon outside free space")
			if mirrored then
				assert(x + width <= edge, "overlap on right-hand avatar")
				edge = x
			else
				assert(x >= edge, "overlap on left-hand avatar")
				edge = x + width
			end
		end
	end
end
a.AbsoluteSize = V(300, 64)
image.AbsolutePosition, image.AbsoluteSize = V(4, 9), V(56, 56)
label.AbsolutePosition, label.AbsoluteSize = V(65, 8), V(115, 17)
options["last match count"].Value = 2
options["Show Last Match"].Enabled, options["show level"].Enabled, options["show party"].Enabled = false, false, false
scan(draft)
assert(icon(a) and not level(a) and not recent(a), "optional badges disabled")
party = icon(a):FindFirstChild("aerov4Party", true)
assert(not party or not party.Visible, "party disabled")
options["Show Last Match"].Enabled, options["show level"].Enabled = true, true
image.Image, label.Text = avatarId(4), other.Name
scan(draft)
assert(recent(a):GetAttribute("UserId") == 4 and level(a).Text:find("14", 1, true), "recycled enemy card")
image.Image = avatarId(999)
scan(draft)
assert(empty(a) and icon(b), "unknown avatar id must not reuse stale name")
image.Image, label.Text = "rbxassetid://2", "unresolved"
scan(draft)
assert(empty(a), "asset id mistaken for user id")
enemy.DisplayName, other.DisplayName, label.Text = "Twin", "Twin", "Twin"
scan(draft)
assert(empty(a), "ambiguous display name")
label.Text = enemy.Name
scan(draft)
assert(icon(a) and recent(a):GetAttribute("UserId") == 2, "unique name fallback")
image.Image, label.Text = avatarId(3), friend.Name
scan(draft)
assert(empty(a), "recycled teammate card")
image.Image, label.Text = avatarId(2), enemy.Name
scan(draft)
assert(icon(a), "enemy restored")
enemy:SetAttribute("Team", nil)
scan(draft)
assert(empty(a), "team temporarily unknown")
enemy:SetAttribute("Team", "Blue")
scan(draft)
assert(icon(a), "team restored")
image.Visible = false
scan(draft)
assert(empty(a), "hidden avatar kept its overlay")
image.Visible = true
image.Image, label.Text = "https://www.roblox.com/headshot-thumbnail/image?userId=2&width=150", ""
scan(draft)
assert(icon(a), "userId query")
image.AbsoluteSize = V(0, 0)
scan(draft)
assert(empty(a), "unmeasured avatar")
image.AbsoluteSize = V(56, 56)
label.AbsolutePosition, label.AbsoluteSize = V(65, 5), V(224, 64)
scan(draft)
assert(icon(a) and not recent(a), "full-height name should leave room for the current kit")
local corner = icon(a)
assert((corner.Position.X.Scale + corner.Size.X.Scale) * 300 <= 60.01, "corner badge outside avatar")
image:Destroy()
scan(draft)
assert(empty(a) and icon(b), "removed avatar left stale badges")
clear()
assert(empty(b) and a.ClipsDescendants and b.ClipsDescendants, "cleanup")

-- Compact draft, four avatars in one column without PlayerName labels.
-- The rank sits immediately to the right of the 24px avatar.
local column = make("Frame", "MatchDraftPlayerCard", draft)
column.AbsolutePosition, column.AbsoluteSize = V(486, 129), V(48, 96)
column.ClipsDescendants = true
make("UIListLayout", "List", column)
local compactPlayers = {enemy, other, addPlayer("East", 5, "Blue", "mimic"), addPlayer("West2", 6, "Blue", nil)}
compactPlayers[4]:SetAttribute("PlayingAsKit", "elk_master")
history[5], history[6] = {"mimic"}, {"elk_master"}
local rows = {}
for i, p in compactPlayers do
	local row = make("Frame", "Row" .. i, column)
	row.AbsoluteSize, row.AbsolutePosition = V(48, 24), V(486, 129 + (i - 1) * 24)
	row.ClipsDescendants = true
	local img = make(i == 1 and "ImageButton" or "ImageLabel", "PlayerRender", row)
	img.AbsoluteSize, img.AbsolutePosition = V(24, 24), row.AbsolutePosition
	img.Image = avatarId(p.UserId)
	rows[i] = img
end
local function compactOverlays()
	local results, count = {}, 0
	for _, obj in draft:GetChildren() do
		if obj.Name == "nyxKitOverlay" then
			local uid = obj:GetAttribute("UserId")
			assert(not results[uid], "multiple badges for a compact row")
			results[uid], count = obj, count + 1
		end
	end
	return results, count
end
local function rect(parent, obj)
	local pos, size = obj.Position, obj.Size
	return {
		x = parent.x + pos.X.Scale * parent.w + pos.X.Offset,
		y = parent.y + pos.Y.Scale * parent.h + pos.Y.Offset,
		w = size.X.Scale * parent.w + size.X.Offset,
		h = size.Y.Scale * parent.h + size.Y.Offset
	}
end
options["last match count"].Value = 5
for _, name in {"MatchDraftPlayerCard", "TeamColumn"} do
	column.Name = name
	scan(draft)
	scan(draft)
	local overlays, n = compactOverlays()
	assert(n == 4, "expected four independent compact rows, got " .. n)
	assert(empty(column) and column.ClipsDescendants, "changed the native layout")
	for i, p in compactPlayers do
		local overlay = assert(overlays[p.UserId], "missing compact avatar")
		local area = rect({x = 0, y = 36, w = 628, h = 611}, overlay)
		local current = rect(area, icon(overlay))
		assert(current.x >= 534 and current.x + current.w <= 628, "kit overlaps medal or extends past screen")
		assert(math.abs(current.y + current.h / 2 - rows[i].AbsolutePosition.Y - 12) < 0.01, "wrong row")
		assert(current.w >= 16 and current.w <= 21 and math.abs(current.w - current.h) < 0.01, "wrong badge size")
		for _, tile in overlay:GetChildren() do
			local box = rect(area, tile)
			assert(box.x >= 534 and box.x + box.w <= 628 and box.y >= rows[i].AbsolutePosition.Y
				and box.y + box.h <= rows[i].AbsolutePosition.Y + 24, "compact child exceeds row")
		end
	end
	assert(icon(overlays[6]).Image == sigrid, "single kit attribute")
end

-- Native medals vary in size and can sit slightly higher or lower than the avatar.
local function medal(parent, kind, name, x, y, size, asset)
	local obj = make(kind, name, parent)
	obj.AbsolutePosition, obj.AbsoluteSize = V(x, y), V(size, size)
	obj.Image = asset or "rbxassetid://78"
	return obj
end
local function checkRank(overlay, rank, gap)
	local tile = rect(rect({x = 0, y = 36, w = 628, h = 611}, overlay), icon(overlay))
	local distance = tile.x - rank.AbsolutePosition.X - rank.AbsoluteSize.X
	local center = rank.AbsolutePosition.Y + rank.AbsoluteSize.Y / 2
	if gap then
		assert(math.abs(distance - gap) < 0.01, "kit gap at " .. rank.Name .. " was " .. distance)
	else
		assert(distance >= 1.99 and distance <= 5, "kit too far from full-size card rank")
	end
	assert(math.abs(tile.y + tile.h / 2 - center) < 0.01, "kit not aligned with " .. rank.Name)
end
local hidden = medal(rows[1].Parent, "ImageLabel", "RankIcon", 510, 135, 12)
hidden.Visible = false
local holder = make("Frame", "Rank", rows[3].Parent)
holder.AbsolutePosition, holder.AbsoluteSize = V(510, 177), V(24, 24)
local ranks = {
	medal(rows[1].Parent, "ImageLabel", "RankIcon", 512, 131, 18),
	medal(rows[2].Parent, "ImageButton", "PlayerRank", 514, 158, 16),
	medal(holder, "ImageLabel", "Icon", 512, 180, 18),
	medal(rows[4].Parent, "ImageLabel", "3", 513, 202, 20, gold)
}
for pass = 1, 2 do
	if pass == 2 then
		ranks[1].AbsolutePosition, ranks[1].AbsoluteSize = V(518, 135), V(14, 14)
	end
	scan(draft)
	local overlays, n = compactOverlays()
	assert(n == 4, "rank detection lost a player or duplicated a badge")
	for i, rank in ranks do
		checkRank(overlays[compactPlayers[i].UserId], rank, 2)
	end
end
for _, rank in ranks do rank:Destroy() end
holder:Destroy()
hidden:Destroy()

-- Separate medal column at the screenshot's scale, with a 36px GUI inset.
local firstRow = rows[1].Parent
local prevOrigin = firstRow.AbsolutePosition
draft.AbsoluteSize = V(623, 607)
column.AbsolutePosition, column.AbsoluteSize = V(481, 114), V(53, 111)
firstRow.AbsolutePosition, rows[1].AbsolutePosition = V(481, 114), V(481, 114)
local native = medal(draft, "ImageLabel", "5", 508, 116, 20, "https://www.roblox.com/asset/?id=77")
local wrongRow = medal(draft, "ImageLabel", "RankIcon", 505, 91, 19)
scan(draft)
local mock = compactOverlays()
local bounds = rect({x = 0, y = 36, w = 623, h = 607}, mock[enemy.UserId])
local tile = rect(bounds, icon(mock[enemy.UserId]))
assert(math.abs(tile.x - 530) < 0.01 and math.abs(tile.y + tile.h / 2 - 126) < 0.01, "screenshot rank alignment")
assert(tile.h <= 20 and recent(mock[enemy.UserId]), "current kit exceeds row or hides the previous kit")
native:Destroy()
wrongRow:Destroy()
firstRow.AbsolutePosition, rows[1].AbsolutePosition = prevOrigin, prevOrigin
column.AbsolutePosition, column.AbsoluteSize = V(486, 129), V(48, 96)

-- Reflow around the edge of a narrower viewport without covering the rank or the avatar.
draft.AbsoluteSize = V(548, 611)
rows[4].Name = "AvatarHeadshot"
compactPlayers[4]:SetAttribute("PlayingAsKit", nil)
scan(draft)
local skinny = compactOverlays()
local current = icon(skinny[6])
assert(current.Image == "" and current:FindFirstChild("Unpicked"), "unavailable kit mistaken for a selection")
local narrowBox = rect(rect({x = 0, y = 36, w = 548, h = 611}, skinny[6]), current)
assert(narrowBox.x > 447 and narrowBox.x + narrowBox.w < 486, "narrow view overlaps avatar or ban tile")
assert(not recent(skinny[6]) and not level(skinny[6]), "extras overflow the available width")
compactPlayers[4]:SetAttribute("PlayingAsKits", "mimic")
draft.AbsoluteSize = V(628, 611)
scan(draft)
assert(current.Image == milo and not current:FindFirstChild("Unpicked"), "confirmed pick did not replace dash")
assert(recent(skinny[6]) and level(skinny[6]), "extras missing after viewport widens")
column.AbsoluteSize = V(48, 72)
scan(draft)
assert(select(2, compactOverlays()) == 3, "clipped row kept floating badge")
column.AbsoluteSize = V(48, 96)
rows[1].Image = avatarId(999)
rows[2].Parent.Visible = false
scan(draft)
local remaining, n = compactOverlays()
assert(n == 2 and remaining[5] and remaining[6], "hidden or unknown compact row kept badges")
column.Visible = false
scan(draft)
assert(select(2, compactOverlays()) == 0, "hidden column kept badges")
column:Destroy()
clear()

-- A named, full-size card should also follow its rank when one is visible.
b.AbsolutePosition = V(300, 250)
b.PlayerRender.AbsolutePosition = V(304, 254)
b.PlayerName.AbsolutePosition = V(365, 253)
local largeRank = medal(b, "ImageLabel", "RankIcon", 365, 272, 24)
scan(draft)
local wide, count = compactOverlays()
assert(count == 1 and wide[other.UserId] and empty(b), "ranked card kept the old in-card icon")
checkRank(wide[other.UserId], largeRank)
largeRank.Visible = false
scan(draft)
assert(select(2, compactOverlays()) == 0 and icon(b), "hidden rank retained a floating icon")
clear()

-- Enable before the draft opens, then exercise closing, re-opening and disabling.
options["Show Last Match"].Enabled, options["show party"].Enabled = false, false
draft.Parent = nil
module.toggle(true)
assert(scanner and empty(b), "scanner should wait for draft")
draft.Parent = gui
step()
assert(icon(b), "draft opened after enabling")
draft.Parent = nil
step()
assert(empty(b), "closed draft left overlays behind")
draft.Parent = gui
step()
assert(icon(b), "re-opened draft")
module.Enabled = false
module.toggle(false)
assert(not scanner and empty(b), "disable should stop scanning and clear overlays")
print("BedWars KitRender draft UI tests passed")
