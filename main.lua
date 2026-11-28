local License = ... or {}
if type(setthreadidentity) == 'function' then
    pcall(setthreadidentity, 8)
end
if shared.vapedeveloper ~= nil then
    shared.VapeDeveloper = shared.vapedeveloper
end
local Directory: string = shared.VapeDeveloper and "nyxdev" or "nyx"
if not game:IsLoaded() then
    game.Loaded:Wait()
end
if shared.vapeloading and coroutine.status(shared.vapeloading) ~= "dead" then
    return
end
shared.vapeloading = coroutine.running()
if shared.vape then
    shared.vape:Uninject()
end
License.Key = License.Key or "_key"
local Executor: string = identifyexecutor ~= nil and ({identifyexecutor()})[1] or ""
local IsMadium: boolean = Executor == "Madium"
local CanHook: boolean = not table.find({"Madium", "Solara", "Xeno"}, Executor)

for _, Folder: string in {Directory, `{Directory}/games`, `{Directory}/profiles`, `{Directory}/assets`, `{Directory}/libraries`, `{Directory}/guis`} do
    if not isfolder(Folder) then
        makefolder(Folder)
    end
end

if not shared.VapeDeveloper and isfolder("catrewrite") and isfolder("catrewrite/profiles") then
    for _, v: string in listfiles("catrewrite/profiles") do
        if not v:find("commit.txt") then
            local OldPath: string = v
            v = v:gsub("catrewrite", Directory)
            writefile(v, readfile(OldPath))
        end
    end
    delfolder("catrewrite/profiles")
end

getgenv().matchDodgeActive = false
for _, Flag: string in {"matchdodge", "regionlock"} do
    if isfile(`{Directory}/profiles/{Flag}.txt`) and readfile(`{Directory}/profiles/{Flag}.txt`) == "true" then
        getgenv().matchDodgeActive = true
    end
end
if getgenv().matchDodgeActive and not getgenv().runv2 and hookmetamethod and CanHook then
    getgenv().runv2 = true
    getgenv().matchDodgeHold = {Held = true, Started = os.clock()}
    getgenv().matchDodgeHold.Release = function()
        local Hold = getgenv().matchDodgeHold
        if not Hold.Held then
            return
        end
        Hold.Held = false
        Hold.Block = nil
        getgenv().dodged = false
        getgenv().Dodged = false
        if Hold.Connect then
            local Connect = Hold.Connect
            Hold.Connect = nil
            Connect.Remote:FireServer(table.unpack(Connect.Args, 1, Connect.Args.n))
        end
        if Hold.Remote then
            Hold.Remote:FireServer()
            Hold.Remote = nil
        end
    end
    local Old
    Old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        local Hold = getgenv().matchDodgeHold
        if Hold.Held and not checkcaller() and getnamecallmethod() == "FireServer" then
            local Name: string = tostring(self)
            if Name == "PlayerConnect" then
                Hold.Connect = {Remote = self, Args = table.pack(...)}
                getgenv().Dodged = true
                return
            elseif Name == "PlayerReady" then
                Hold.Remote = self
                getgenv().dodged = true
                return
            end
        end
        return Old(self, ...)
    end))
    task.delay(45, function()
        if not getgenv().matchDodgeHold.Claimed then
            getgenv().matchDodgeHold.Release()
        end
    end)
end

local vape, RunPremium
local loadstring = function(...)
    local Chunk, Error = loadstring(...)
    if not Chunk then
        if Error and vape then
            vape:CreateNotification("Vape", `Failed to load : {Error}`, 30, "alert")
        end
        error(Error or "Failed to load script", 0)
    end
    return Chunk
end
local queue_on_teleport = queue_on_teleport or function() end
local isfile = isfile or function(FilePath: string)
    local Success, Contents = pcall(function()
        return readfile(FilePath)
    end)
    return Success and Contents ~= nil and Contents ~= ""
end
local cloneref = cloneref or function(Reference: Instance)
    return Reference
end
local Players: Players = cloneref(game:GetService("Players"))
local HttpService: HttpService = cloneref(game:GetService("HttpService"))

if not shared.VapeDeveloper then
    local Disabled: boolean = false
    pcall(function()
        Disabled = HttpService:JSONDecode(game:HttpGet("https://script-whitelist.nyx178bedwars.workers.dev/status", true)).enabled == false
    end)
    if Disabled then
        Players.LocalPlayer:Kick("nyx is temporarily disabled")
        return
    end
end

if IsMadium and game.GameId == 2619619496 and not Players.LocalPlayer:GetAttribute("PlayerConnected") then
    local LogService: LogService = cloneref(game:GetService("LogService"))
    local SetupLine: string = "[SETUP] Set up Flamework Client"
    local SetupDone: boolean = false
    local SetupConnection = LogService.MessageOut:Connect(function(Message: string)
        if string.find(Message, SetupLine, 1, true) then
            SetupDone = true
        end
    end)

    for _, Entry: any in LogService:GetLogHistory() do
        if string.find(Entry.message, SetupLine, 1, true) then
            SetupDone = true
            break
        end
    end

    local WaitStarted: number = os.clock()
    repeat
        task.wait(0.25)
    until SetupDone or os.clock() - WaitStarted > 20
    SetupConnection:Disconnect()
end

local function RefreshCachedFiles()
    local Commit: string? = nil
    pcall(function()
        local Feed: string = game:HttpGet("https://github.com/n6yx/nyx/commits/main.atom", true)
        Commit = Feed:match("/commit/([0-9a-f]+)") or Feed:match("currentOid%\"%s*:%s*\"(%x+)\"")
    end)
    if not Commit then
        return
    end

    local CommitPath: string = `{Directory}/profiles/commit.txt`
    local Cached: string? = isfile(CommitPath) and readfile(CommitPath) or nil
    if Cached == Commit then
        return
    end
    pcall(writefile, CommitPath, Commit)

    local Delete = delfile or function(FilePath: string)
        writefile(FilePath, "")
    end
    for _, Folder: string in {`{Directory}/guis`, `{Directory}/games`, `{Directory}/libraries`} do
        if isfolder(Folder) then
            for _, File: string in listfiles(Folder) do
                if isfile(File) then
                    pcall(Delete, File)
                end
            end
        end
    end
end
RefreshCachedFiles()

local function DownloadFile(FilePath: string, Reader)
    if not isfile(FilePath) then
        local Success, Response = pcall(function()
            return game:HttpGet(`https://raw.githubusercontent.com/n6yx/nyx/main/{select(1, FilePath:gsub(`^{Directory}/`, ""))}`, true)
        end)
        if not Success or Response == "404: Not Found" then
            error(Response)
        end
        if FilePath:find(".lua") then
            Response = `--This watermark is used to delete the file if its cached, remove it to make the file persist after vape updates.\n{Response}`
        end
        writefile(FilePath, Response)
    end
    return (Reader or readfile)(FilePath)
end

local function FinishLoading()
    vape.Init = nil
    vape:Load()
    shared.vapeloading = nil

    local TeleportedServers: boolean?
    vape:Clean(Players.LocalPlayer.OnTeleport:Connect(function()
        if (not TeleportedServers) and (not shared.VapeIndependent) then
            TeleportedServers = true
            local TeleportScript: string = [[
				shared.vapereload = true
				if shared.VapeDeveloper then
					loadstring(readfile('nyxdev/main.lua'), 'main')(_scriptconfig)
				else
					loadstring(game:HttpGet('https://raw.githubusercontent.com/n6yx/nyx/main/init.lua', true), 'init')(_scriptconfig)
				end
			]]
            local TeleportConfig: string = HttpService:JSONEncode(License)
            TeleportConfig = TeleportConfig:gsub('":true', "=true"):gsub('{"', "{")
            TeleportConfig = TeleportConfig:gsub(',"', ","):gsub('":', "=")
            TeleportConfig = TeleportConfig:gsub("%[", "{"):gsub("%]", "}")
            TeleportScript = TeleportScript:gsub("_key", tostring(License.Key or "_key"))
            TeleportScript = TeleportScript:gsub("_scriptconfig", TeleportConfig)
            if shared.VapeDeveloper then
                TeleportScript = `shared.VapeDeveloper = true\n{TeleportScript}`
            end
            if shared.VapeCustomProfile then
                TeleportScript = `shared.VapeCustomProfile = "{shared.VapeCustomProfile}"\n{TeleportScript}`
            end
            vape:Save()
            queue_on_teleport(TeleportScript)
        end
    end))

    if not shared.vapereload then
        vape:CreateNotification("Finished Loading", (getgenv().catuser and `Authenticated as {getgenv().catuser} with {getgenv().catrole}, ` or "") .. (vape.VapeButton and "Press the button in the top right" or `Press {table.concat(vape.GUIBind and vape.GUIBind.Keys or {"RightShift"}, " + "):upper()}`) .. " to open GUI", 5)
        task.delay(0.05, function()
            if shared.updated then
                vape:CreateNotification("Cat", `Script has updated from {(shared.updated or ""):sub(1, 8)} to {(readfile(`{Directory}/profiles/commit.txt`) or ""):sub(1, 8)}`, 10, "info")
            end
        end)
    end
end

if not isfile(`{Directory}/profiles/gui.txt`) then
    writefile(`{Directory}/profiles/gui.txt`, "new")
end
local Gui: string = "new"

if not isfolder(`{Directory}/assets/{Gui}`) then
    makefolder(`{Directory}/assets/{Gui}`)
end
vape, RunPremium = loadstring(DownloadFile(`{Directory}/guis/{Gui}.lua`), "gui")(License)
shared.vape = vape
shared.vapesmooth = false
_G.vape = vape
getgenv().used_init = true

if shared.maincat then
    redirect()
    Players.LocalPlayer:Kick("Your script is outdated, get new one at discord.gg/nyx")
    return
end

if not shared.VapeIndependent then
    loadstring(DownloadFile(`{Directory}/games/universal.lua`), "universal")(License)
    local GameFileSuccess = pcall(DownloadFile, `{Directory}/games/{game.PlaceId}.lua`)
    if GameFileSuccess then
        loadstring(readfile(`{Directory}/games/{game.PlaceId}.lua`), tostring(game.PlaceId))(License)
    end
    loadstring(DownloadFile(`{Directory}/libraries/main.lua`), "main")(License)
    FinishLoading()
else
    vape.Init = FinishLoading
    return vape
end