local Chunk, Error = loadstring(game:HttpGet('https://raw.githubusercontent.com/n6yx/nyx/main/main.lua', true), 'main')
if not Chunk then
	error(Error or 'Failed to load main', 0)
end
return Chunk(...)
