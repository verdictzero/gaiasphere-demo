class_name Hitch
extends RefCounted

# WHAT MADE A FRAME LONG. Each of the world's per-frame jobs is timed (its
# `_process` is called through `Hitch.add`), and for each this keeps the total,
# the worst single frame and how many frames it took more than `LONG` of.
# The console's `hitch` prints it; tests/CHECK_hitches.gd walks the island and
# reads it. It costs two readings of the clock a job a frame.
#
#   func _process(delta: float) -> void:
#       var t := Hitch.now()
#       _frame(delta)
#       Hitch.add(&"Flora", t)

## A job this long in one frame is a hitch, microseconds (4 ms: a quarter of a
## frame at 60 a second).
const LONG := 4000

static var jobs := {}            # name -> [total usec, worst usec, long frames, frames]


static func now() -> int:
	return Time.get_ticks_usec()


static func add(job: StringName, since: int) -> void:
	var took := Time.get_ticks_usec() - since
	var row: Array = jobs.get(job, [0, 0, 0, 0])
	row[0] += took
	row[1] = maxi(row[1], took)
	row[2] += 1 if took > LONG else 0
	row[3] += 1
	jobs[job] = row


static func clear() -> void:
	jobs.clear()


## The jobs, worst first: one line each.
static func report(most := 12) -> PackedStringArray:
	var names := jobs.keys()
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return int(jobs[a][1]) > int(jobs[b][1]))
	var out := PackedStringArray()
	for job: StringName in names.slice(0, most):
		var row: Array = jobs[job]
		out.append("%-16s worst %6.1f ms   mean %5.2f ms   over %d ms in %d of %d frames" % [job, float(row[1]) / 1000.0,
				float(row[0]) / 1000.0 / maxf(float(row[3]), 1.0), LONG / 1000, row[2], row[3]])
	return out
