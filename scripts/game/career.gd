## Reconstruct rank from the host's existing first clears. No second save ledger.
extends RefCounted

const MILESTONES := [0, 3, 10, 25, 50, 100, 155, 206]
const TITLES := ["ROOKIE", "REGULAR", "SPECIALIST", "VETERAN", "LEAD", "CAPTAIN", "COMMANDER", "LEGEND"]
var jobs := 0
var rank := 0
var reward := ""
var reward_until := 0.0

func recovery_delay() -> float:
	return 5.0 - 0.25 * rank

func recovery_rate() -> float:
	return 22.0 + 2.0 * rank

func status() -> String:
	var next := "%d / %d" % [jobs, MILESTONES[rank + 1]] if rank + 1 < MILESTONES.size() else "MAX"
	return "%s   %s JOBS    /    RECOVERY  %.2fs   +%d HP/s" % [TITLES[rank], next, recovery_delay(), int(recovery_rate())]

func sync(world, payout := false) -> void:
	var prior := jobs
	var before := rank
	jobs = world.missions.n_done() + world.raids.n_cleared()
	rank = MILESTONES.bsearch(jobs, false) - 1
	if not payout or jobs <= prior: return
	var level = world.L
	var up := rank > before
	level.give_ammo(up, false)
	if up:
		reward = "%s  /  RESUPPLIED  /  RECOVERY IN %.2fs" % [TITLES[rank], recovery_delay()]
	elif rank == MILESTONES.size() - 1:
		reward = "+ AMMO   /   %s   /   %d JOBS CLEARED" % [TITLES[rank], jobs]
	else:
		reward = "+ AMMO   /   %d JOBS TO %s" % [MILESTONES[rank+1] - jobs, TITLES[rank+1]]
	reward_until = level.hud.clock + 4.5
