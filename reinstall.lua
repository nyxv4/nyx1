local commit
pcall(function()
	commit = readfile('nyx/profiles/commit.txt')
end)

local function wipe(path)
	if isfolder(path) then
		for _, item in listfiles(path) do
			wipe(item)
		end
		pcall(delfolder, path)
	elseif isfile(path) then
		pcall(delfile, path)
	end
end

if isfolder('nyx') then
	wipe('nyx')
end

pcall(function()
	game:GetService('StarterGui'):SetCore('SendNotification', {
		Title = 'nyx',
		Text = 'deleted nyx, reinjecting now',
		Duration = 4
	})
end)

task.wait(0.67)

local Chunk, Error = loadstring(game:HttpGet('https://raw.githubusercontent.com/n6yx/nyx/main/main.lua', true))
if not Chunk then
	error(Error or 'Failed to load main', 0)
end
Chunk()
