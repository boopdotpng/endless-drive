class_name RoadControl extends RefCounted
## A traffic light or stop/yield line for one approach. Its state is a pure function of
## time, so lamps, traffic and the autopilot always agree without talking to each other.
## Atmosphere, never a rule: nothing happens when the player ignores one.
enum Kind {SIGNAL, STOP, YIELD}
enum {GREEN, AMBER, RED}

var id := 0                  ## Junction id, shared by every approach of a junction.
var kind := Kind.SIGNAL
var lane := -1               ## Lane id this controls; the stop line is at its end.
var position := Vector3.ZERO ## Stop line, scene space.
var direction := Vector3.FORWARD ## Travel direction of the approach.
var phase := 0               ## Which group this approach is in.
var phases := 2              ## Groups at this junction.
var green := 16.0            ## Seconds per group.

const AMBER_TIME := 3.0
const ALL_RED := 1.5

## Seconds into the cycle offset by junction, so neighbours are not in step.
func state(time: float) -> int:
	if kind != Kind.SIGNAL:
		return RED
	var slot := green + AMBER_TIME + ALL_RED
	var t := fposmod(time + float(posmod(id * 7919, 997)) * 0.1 - phase * slot, slot * phases)
	if t < green:
		return GREEN
	return AMBER if t < green + AMBER_TIME else RED

## Shared clock for every reader.
static func now() -> float:
	# Simulation time, so lights also run at the right pace in fast headless tests.
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
