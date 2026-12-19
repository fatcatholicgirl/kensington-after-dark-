## Automatic resolution uses measured frame time, independent of physics ticks.
## A change requires several sustained samples. Ignore isolated load stalls.
extends RefCounted

const HEIGHTS := [360, 420, 480, 600, 720]
const BASE := 2
const TARGET_FPS := 72.0
const SAMPLE_MS := 500.0
var step := BASE
var elapsed := 0.0
var frames := 0
var slow := 0
var fast := 0
var cooldown_ms := 0.0
var upgrade_delay_ms := 0.0

func reset() -> void:
	step = BASE
	upgrade_delay_ms = 0.0
	settle()

func settle() -> void:
	elapsed = 0.0
	frames = 0
	fast = 0
	slow = 0
	cooldown_ms = 1000.0

func sample(ms: float) -> bool:
	if ms <= 0.0 or ms > 250.0: return false
	upgrade_delay_ms = maxf(0.0, upgrade_delay_ms - ms)
	if cooldown_ms > 0.0:
		cooldown_ms -= ms
		return false
	elapsed += ms
	frames += 1
	if elapsed < SAMPLE_MS: return false
	var fps := 1000.0 * frames / elapsed
	elapsed = 0.0
	frames = 0
	slow = slow + 1 if fps < TARGET_FPS * 0.95 else 0
	fast = fast + 1 if fps > TARGET_FPS * 1.35 else 0
	if slow >= 2 and step > 0:
		step -= 1
		# Don't immediately jump back up when the cheaper step recovers.
		upgrade_delay_ms = 6000.0
	elif fast >= 6 and step < HEIGHTS.size() - 1 and upgrade_delay_ms <= 0.0:
		step += 1
	else:
		return false
	settle()
	return true
