-- NIGHTMARK — shared utilities.

local Utils = {}

function Utils.Round(n, decimals)
	local m = 10 ^ (decimals or 0)
	return math.floor(n * m + 0.5) / m
end

-- Deterministic-ish random direction inside a cone of `spreadDeg` degrees.
function Utils.RandomConeDirection(baseDir, spreadDeg)
	local spreadRad = math.rad(spreadDeg)
	-- Random point in a disc, then tilt baseDir toward it.
	local theta = math.random() * math.pi * 2
	local r = math.sqrt(math.random()) * math.tan(spreadRad)
	local offset = Vector3.new(math.cos(theta) * r, math.sin(theta) * r, 0)
	local cf = CFrame.lookAt(Vector3.zero, baseDir)
	local tilted = (cf * CFrame.new(offset)).LookVector
	return tilted.Unit
end

function Utils.FormatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function Utils.TableCopy(t)
	local c = {}
	for k, v in pairs(t) do c[k] = v end
	return c
end

return Utils
