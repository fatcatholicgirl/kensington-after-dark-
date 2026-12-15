## The only three weapons in the game: FN FAL (assault rifle), MP5 (SMG), Glock 17 (sidearm).
## Tuned for a snappy, readable, Fortnite-style third-person feel: hitscan, first-shot accuracy, visible bloom,
## light camera kick that mostly returns, fast reloads, big hit feedback. Damage vs 100 HP enemies.
extends RefCounted

## Player magazines are larger than the NPC guns. MP5 and Glock fire suppressed.
const PLAYER_MAG := {"fn_fal": 35, "mp5": 50, "glock17": 27}
const SUPPRESSED_SFX := ["mp5", "glock"]

const W := {
	"fn_fal": {
		"name": "FN FAL", "slot": 0, "kind": "rifle", "auto": true, "rpm": 480.0,
		"dmg": 52.0, "head": 2.0, "range": [45.0, 110.0, 0.72],      # t161u TTK: 2 body / 1 head (was 34: 3 body)     # full dmg until 45 m, 72% at 110 m
		"mag": 20, "reserve": 140,
		"spread_hip": 1.6, "spread_ads": 0.2, "bloom": 0.6, "bloom_max": 4.0, "bloom_recover": 8.0,
		"kick": 1.25, "kick_yaw": 0.40, "kick_return": 0.65, "shake": 0.55,
		"reload": 2.0, "reload_empty": 2.55, "ads_fov": 46.0, "ads_time": 0.14, "move_mult": 0.97,
		"sfx": "fal", "flash": 1.25, "butt": -0.41, "sight_y": 0.084,
		"rh": Vector3(-0.018, -0.05, -0.04), "lh": Vector3(0.012, -0.035, 0.0), "charge": "fal",
		"npc_dmg": 17.0, "npc_burst": [2, 4], "npc_rpm": 380.0,     # t161u: was 10
	},
	"mp5": {
		"name": "MP5", "slot": 1, "kind": "rifle", "auto": true, "rpm": 850.0,
		"dmg": 26.0, "head": 2.0, "range": [16.0, 45.0, 0.6],      # t161u TTK: 4 body / 2 head (was 20: 5 body)
		"mag": 30, "reserve": 210,
		"spread_hip": 1.2, "spread_ads": 0.35, "bloom": 0.18, "bloom_max": 2.4, "bloom_recover": 9.0,
		"kick": 0.42, "kick_yaw": 0.30, "kick_return": 0.75, "shake": 0.25,
		"reload": 1.75, "reload_empty": 2.3, "ads_fov": 52.0, "ads_time": 0.11, "move_mult": 1.05,
		"sfx": "mp5", "flash": 0.85, "butt": -0.305, "sight_y": 0.074,
		"rh": Vector3(-0.018, -0.05, -0.035), "lh": Vector3(0.010, -0.03, 0.0), "charge": "hk",
		"npc_dmg": 10.0, "npc_burst": [4, 7], "npc_rpm": 700.0,     # t161u: was 6
	},
	"glock17": {
		"name": "GLOCK 17", "slot": 2, "kind": "pistol", "auto": false, "rpm": 420.0,
		"dmg": 34.0, "head": 2.0, "range": [20.0, 50.0, 0.7],      # t161u TTK: 3 body / 2 head (was 26: 4 body)
		"mag": 17, "reserve": 119,
		"spread_hip": 1.0, "spread_ads": 0.3, "bloom": 0.55, "bloom_max": 3.5, "bloom_recover": 10.0,
		"kick": 0.95, "kick_yaw": 0.25, "kick_return": 0.8, "shake": 0.3,
		"reload": 1.2, "reload_empty": 1.5, "ads_fov": 56.0, "ads_time": 0.09, "move_mult": 1.1,
		"sfx": "glock", "flash": 0.6, "butt": 0.0, "sight_y": 0.05,
		"rh": Vector3(0.0, -0.045, -0.035), "lh": Vector3(0.012, -0.02, 0.0), "charge": "slide",
		"npc_dmg": 12.0, "npc_burst": [1, 3], "npc_rpm": 240.0,     # t161u: was 7
	},
}
const ORDER := ["fn_fal", "mp5", "glock17"]

## Weapon placement in actor model space, [origin, euler_deg(+X = muzzle down, +Y = muzzle to char's left)].
const HOLD := {
	"rifle": {"low": [Vector3(-0.10, 1.29, 0.32), Vector3(28, 4, 0)], "aim": [Vector3(-0.085, 1.50, 0.34), Vector3(0, 0, 0)],
		"sprint": [Vector3(0.0, 1.22, 0.27), Vector3(38, 48, 10)], "blind_over": [Vector3(-0.05, 1.95, 0.30), Vector3(-6, 0, 0)],
		"blind_side": [Vector3(-0.55, 1.45, 0.42), Vector3(0, 0, -70)]},
	"pistol": {"low": [Vector3(-0.04, 1.18, 0.38), Vector3(42, 0, 0)], "aim": [Vector3(-0.03, 1.46, 0.50), Vector3(0, 0, 0)],
		"sprint": [Vector3(-0.10, 1.16, 0.22), Vector3(70, 10, 0)], "blind_over": [Vector3(-0.05, 1.98, 0.40), Vector3(-4, 0, 0)],
		"blind_side": [Vector3(-0.55, 1.45, 0.48), Vector3(0, 0, -80)]},
}
