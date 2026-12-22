## Automatic resolution uses measured frame time, independent of physics ticks.
## A change requires several sustained samples. Ignore isolated load stalls.
extends RefCounted

const HEIGHTS := [360, 420, 480, 600, 720]
const BASE := 2
const TARGET_FPS := 72.0
const SAMPLE_MS := 500.0
var step := BASE
var target := TARGET_FPS
var upgrade_threshold := TARGET_FPS * 1.35
var elapsed := 0.0
var frames := 0
var slow := 0
var fast := 0
var cooldown_ms := 0.0
var upgrade_delay_ms := 0.0

# Don't lower resolution for frames intentionally paced by V-Sync or a cap.
func set_ceiling(fps: float) -> void:
	target = minf(TARGET_FPS, fps) if fps > 0.0 else TARGET_FPS
	# A limited renderer cannot exceed its cap. Allow Auto to step back up
	# after sustained frames at the cap, keeping the normal downshift delay.
	upgrade_threshold = minf(TARGET_FPS * 1.35, fps * 0.985) if fps > 0.0 else TARGET_FPS * 1.35
	settle()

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
	slow = slow + 1 if fps < target * 0.95 else 0
	fast = fast + 1 if fps > upgrade_threshold else 0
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
