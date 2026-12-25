class_name SignalControl extends RoadControl
## A light whose approaches share one cycle but not one length: long greens on the avenue, short ones on the side street.
## The lamp shader in signal_head.gdshader does the same sum, so lamps, traffic and autopilot agree.

const LATE_FROM := 0.5       ## Hours between which minor junctions blink.
const LATE_TO := 5.0

var start := 0.0             ## Second of the cycle at which this approach turns green.
var cycle := 72.0
var main_road := false
var blinks := false          ## Minor junction: blinks amber (main road) and red (side street) late at night.
var given_kind := Kind.SIGNAL
var asleep := false:         ## Blinking now. The main road runs free and the side street treats it as a stop sign.
	set(v):
		asleep = v and blinks and given_kind == Kind.SIGNAL
		kind = Kind.STOP if asleep and not main_road else given_kind

func state(time: float) -> int:
	if kind != Kind.SIGNAL:
		return RED
	if asleep:
		return GREEN
	var t := fposmod(time - start, cycle)
	if t < green:
		return GREEN
	return AMBER if t < green + AMBER_TIME else RED

static func is_late(hour: float) -> bool:
	return hour >= LATE_FROM and hour < LATE_TO
