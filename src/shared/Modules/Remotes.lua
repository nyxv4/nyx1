-- NIGHTMARK — remote event registry.
-- Server calls Ensure() at boot; clients WaitForChild() the same folder.
-- Keep the remote surface minimal and explicit — every remote is validated
-- server-side in its handler.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

Remotes.Names = {
	-- Client -> Server
	"RequestData",        -- client asks for its profile snapshot
	"RequestPurchase",    -- buy a weapon with Chips
	"EquipWeapon",        -- equip loadout slot
	"FireWeapon",         -- shot fired {weaponId, origin, direction}
	"ReloadWeapon",       -- request reload
	"RequestRespawn",     -- manual respawn (after death timer)
	"RequestMode",        -- vote/join mode
	"RequestReady",       -- ready up in lobby
	"SwitchWeaponSlot",  -- {slot = "primary"|"secondary"}
	"AimingUpdate",      -- {isAiming = bool} for spread calculation

	-- Server -> Client
	"ProfileUpdate",      -- full/partial profile snapshot
	"AmmoUpdate",         -- {weaponId, mag, reserve}
	"HealthUpdate",       -- {health, maxHealth}
	"BountyUpdate",       -- {bounty, isMarked, markHolderName}
	"KillFeed",           -- {killerName, victimName, weaponId, headshot}
	"HitMarker",          -- {killed, headshot}
	"DamageDirection",    -- {fromPosition} for directional damage indicator
	"MatchState",         -- {state, timeLeft, mode, scores}
	"MatchEnd",           -- {winnerName, rewards}
	"MarkedChanged",      -- {playerName, bounty}
	"Respawned",          -- client resets viewmodel/HUD
	"Notify",             -- {text, kind} toast message
	"ImpactEffect",       -- (position, normal) world bullet impact
	"TracerEffect",       -- (origin, hitPosition, color) visible tracer for other clients
	"MuzzleFlash",        -- (player, weaponId) brief muzzle flash for observers
}

local folder

function Remotes.GetFolder()
	if folder then return folder end
	folder = ReplicatedStorage:FindFirstChild("NightmarkRemotes")
	if not folder then
		if game:GetService("RunService"):IsServer() then
			folder = Instance.new("Folder")
			folder.Name = "NightmarkRemotes"
			folder.Parent = ReplicatedStorage
			for _, name in ipairs(Remotes.Names) do
				local r = Instance.new("RemoteEvent")
				r.Name = name
				r.Parent = folder
			end
		else
			folder = ReplicatedStorage:WaitForChild("NightmarkRemotes", 10)
		end
	end
	return folder
end

function Remotes.Get(name)
	local f = Remotes.GetFolder()
	return f and f:WaitForChild(name, 10)
end

return Remotes
