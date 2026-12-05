-- NIGHTMARK — weapon definitions.
-- Data-driven: every weapon is a plain table. The WeaponService (server) and
-- WeaponController (client) both read from this table so stats never drift.
--
-- Stat reference:
--   damage        base damage per bullet/pellet (body)
--   headMult      headshot multiplier
--   fireRate      rounds per minute (0 = semi-auto, click per shot)
--   magSize       magazine capacity
--   reserveAmmo   reserve rounds
--   reloadTime    seconds
--   spreadHip     degrees of random spread when hip-firing
--   spreadAds     degrees of spread when aiming
--   recoil        camera kick per shot (degrees, pitch)
--   recoilYaw     horizontal recoil randomness
--   range         max raycast distance (studs)
--   mobility      multiplier on walk speed while equipped (1.0 = none)
--   adsFov        field of view while aiming
--   pellets       projectiles per trigger pull (shotguns)
--   auto          true = hold to fire
--   unlockCost    Chips; 0 = starter weapon
--   category      AR | SMG | SHOTGUN | SNIPER | PISTOL | LMG | MARKSMAN | SPECIAL

local WeaponConfig = {}

WeaponConfig.Weapons = {
	-- ===== Starters (unlockCost 0) =====
	K7 = {
		displayName = "K-7 CARBINE",
		category = "AR",
		damage = 22, headMult = 1.8, fireRate = 540,
		magSize = 30, reserveAmmo = 120, reloadTime = 2.1,
		spreadHip = 1.4, spreadAds = 0.25, recoil = 0.55, recoilYaw = 0.3,
		range = 500, mobility = 1.0, adsFov = 55, pellets = 1, auto = true,
		unlockCost = 0,
		tracerColor = Color3.fromRGB(80, 220, 255),
	},
	P9 = {
		displayName = "P-9 SIDEARM",
		category = "PISTOL",
		damage = 26, headMult = 2.0, fireRate = 320,
		magSize = 12, reserveAmmo = 84, reloadTime = 1.4,
		spreadHip = 1.1, spreadAds = 0.15, recoil = 0.7, recoilYaw = 0.35,
		range = 300, mobility = 1.06, adsFov = 58, pellets = 1, auto = false,
		unlockCost = 0,
		tracerColor = Color3.fromRGB(255, 210, 120),
	},

	-- ===== Purchasable =====
	Ripper = {
		displayName = "RIPPER SMG",
		category = "SMG",
		damage = 16, headMult = 1.7, fireRate = 850,
		magSize = 36, reserveAmmo = 144, reloadTime = 1.8,
		spreadHip = 2.2, spreadAds = 0.9, recoil = 0.4, recoilYaw = 0.5,
		range = 220, mobility = 1.08, adsFov = 60, pellets = 1, auto = true,
		unlockCost = 800,
		tracerColor = Color3.fromRGB(140, 255, 140),
	},
	Judge = {
		displayName = "JUDGE-8 SHOTGUN",
		category = "SHOTGUN",
		damage = 11, headMult = 1.4, fireRate = 75,
		magSize = 6, reserveAmmo = 36, reloadTime = 2.6,
		spreadHip = 5.5, spreadAds = 4.2, recoil = 2.4, recoilYaw = 1.2,
		range = 90, mobility = 0.97, adsFov = 62, pellets = 8, auto = false,
		unlockCost = 1200,
		tracerColor = Color3.fromRGB(255, 160, 80),
	},
	Longshot = {
		displayName = "LONGSHOT DMR",
		category = "MARKSMAN",
		damage = 55, headMult = 2.2, fireRate = 180,
		magSize = 12, reserveAmmo = 60, reloadTime = 2.3,
		spreadHip = 1.8, spreadAds = 0.08, recoil = 1.3, recoilYaw = 0.4,
		range = 900, mobility = 0.98, adsFov = 40, pellets = 1, auto = false,
		unlockCost = 1500,
		tracerColor = Color3.fromRGB(200, 140, 255),
	},
	Railgun = {
		displayName = "RAILSPIKE",
		category = "SNIPER",
		damage = 110, headMult = 2.0, fireRate = 45,
		magSize = 5, reserveAmmo = 25, reloadTime = 3.1,
		spreadHip = 3.5, spreadAds = 0.02, recoil = 3.0, recoilYaw = 0.5,
		range = 1200, mobility = 0.95, adsFov = 25, pellets = 1, auto = false,
		unlockCost = 2200,
		tracerColor = Color3.fromRGB(80, 255, 200),
	},
	Bastion = {
		displayName = "BASTION LMG",
		category = "LMG",
		damage = 19, headMult = 1.6, fireRate = 650,
		magSize = 80, reserveAmmo = 160, reloadTime = 3.8,
		spreadHip = 2.6, spreadAds = 1.2, recoil = 0.7, recoilYaw = 0.6,
		range = 400, mobility = 0.9, adsFov = 58, pellets = 1, auto = true,
		unlockCost = 1800,
		tracerColor = Color3.fromRGB(255, 120, 120),
	},
	Tempest = {
		displayName = "TEMPEST-AR",
		category = "AR",
		damage = 26, headMult = 1.9, fireRate = 600,
		magSize = 24, reserveAmmo = 96, reloadTime = 2.0,
		spreadHip = 1.1, spreadAds = 0.15, recoil = 0.6, recoilYaw = 0.35,
		range = 500, mobility = 0.99, adsFov = 55, pellets = 1, auto = true,
		unlockCost = 2600,
		tracerColor = Color3.fromRGB(120, 170, 255),
	},
}

-- Loadout slots a player may equip (primary + secondary)
WeaponConfig.PrimarySlots = { "K7", "Ripper", "Judge", "Longshot", "Railgun", "Bastion", "Tempest" }
WeaponConfig.SecondarySlots = { "P9" }

function WeaponConfig.Get(id)
	return WeaponConfig.Weapons[id]
end

return WeaponConfig
