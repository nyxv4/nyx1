local _args = ...
if type(_args) ~= "table" then _args = {} end

local isfile = isfile or function(file)
	local suc, res = pcall(function() return readfile(file) end)
	return suc and res ~= nil and res ~= ''
end
local delfile = delfile or function(file) writefile(file, '') end

local function downloadFile(path, func)
	if not isfile(path) then
		local suc, res = pcall(function()
			return game:HttpGet('https://raw.githubusercontent.com/n6yx/nyx/'..readfile('nyx/profiles/commit.txt')..'/'..select(1, path:gsub('nyx/', '')), true)
		end)
		if not suc or res == '404: Not Found' then error(res) end
		if path:find('%.lua') then
			res = '--This watermark is used to delete the file if its cached, remove it to make the file persist after vape updates.\n'..res
		end
		writefile(path, res)
	end
	return (func or readfile)(path)
end

local function wipeFolder(path)
	if not isfolder(path) then return end
	for _, file in listfiles(path) do
		if file:find('loader') then continue end
		if isfile(file) and select(1, readfile(file):find('--This watermark is used to delete the file if its cached, remove it to make the file persist after vape updates.')) == 1 then
			delfile(file)
		end
	end
end

for _, folder in {'nyx', 'nyx/games', 'nyx/profiles', 'nyx/assets', 'nyx/libraries', 'nyx/guis'} do
	if not isfolder(folder) then makefolder(folder) end
end

if not isfile('nyx/profiles/commit.txt') then
	writefile('nyx/profiles/commit.txt', 'main')
end

local function downloadPremadeProfiles(commit)
	local httpService = game:GetService('HttpService')
	if isfolder('nyx/profiles/premade') then
		for _, file in listfiles('nyx/profiles/premade') do
			pcall(function() if isfile(file) then delfile(file) end end)
		end
	else
		makefolder('nyx/profiles/premade')
	end
	local success, response = pcall(function()
		return game:HttpGet('https://api.github.com/repos/n6yx/nyx/contents/profiles/premade?ref=' .. commit)
	end)
	if success and response then
		local ok, files = pcall(function() return httpService:JSONDecode(response) end)
		if ok and type(files) == 'table' then
			for _, file in pairs(files) do
				if file.name and file.name:find('.txt') and file.name ~= 'commit.txt' then
					local baseName = (file.name:match('^(.-)%.txt$') or file.name):gsub('%d+$', '')
					local fileId = (game.GameId == 2619619496) and game.GameId or game.PlaceId
					local filePath = 'nyx/profiles/premade/' .. baseName .. tostring(fileId) .. '.txt'
					local ds, dc = pcall(function() return game:HttpGet(file.download_url, true) end)
					if ds and dc and dc ~= '404: Not Found' then writefile(filePath, dc) end
				end
			end
		end
	end
end

if not shared.VapeDeveloper then
	local commit = isfile('nyx/profiles/commit.txt') and readfile('nyx/profiles/commit.txt') or ''
	local latest = isfile('nyx/profiles/latest.txt') and readfile('nyx/profiles/latest.txt') or ''
	local ok, res = pcall(function()
		return game:HttpGet('https://api.github.com/repos/n6yx/nyx/commits/main', true)
	end)
	local h = ok and res and res:match('"sha"%s*:%s*"(%x+)"')
	if h and #h == 40 then
		commit = h
		pcall(writefile, 'nyx/profiles/latest.txt', h)
	elseif #latest == 40 then
		commit = latest
	elseif #commit ~= 40 then
		commit = 'main'
	end
	if commit ~= 'main' and (isfile('nyx/profiles/commit.txt') and readfile('nyx/profiles/commit.txt') or '') ~= commit then
		wipeFolder('nyx')
		wipeFolder('nyx/games')
		wipeFolder('nyx/guis')
		pcall(function() if isfile('nyx/guis/new.lua') then delfile('nyx/guis/new.lua') end end)
		wipeFolder('nyx/libraries')
		if isfolder('nyx/profiles/premade') then
			for _, file in listfiles('nyx/profiles/premade') do
				pcall(function() if isfile(file) then delfile(file) end end)
			end
		end
	end
	local oldCommit = isfile('nyx/profiles/commit.txt') and readfile('nyx/profiles/commit.txt') or ''
	writefile('nyx/profiles/commit.txt', commit)
	local needPremade = (oldCommit ~= commit)
	if not needPremade then
		needPremade = true
		if isfolder('nyx/profiles/premade') then
			for _ in listfiles('nyx/profiles/premade') do
				needPremade = false
				break
			end
		end
	end
	if needPremade then
		pcall(downloadPremadeProfiles, commit)
	end
end

return loadstring(downloadFile('nyx/main.lua'), 'main')({
	Closet = _args.Closet,
})
