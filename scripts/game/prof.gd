## Tiny per-system CPU profiler (microseconds accumulated per frame bucket); dumped into perf_*.json.
extends RefCounted
static var acc := {}
static var frames := 0
static func add(k: String, t0: int) -> void:
	acc[k] = acc.get(k, 0) + (Time.get_ticks_usec() - t0)
static func report() -> Dictionary:
	var r = {}
	for k in acc:
		r[k] = snappedf(acc[k] / 1000.0 / max(1, frames), 0.01)
	return r
