extends "res://src/worlds/real_city/real_city.gd"
## The San Fernando Valley in the late eighties: Sherman Oaks and Encino, from the flats up to Mulholland Drive.
## Roads, decks and lanes come from the shared city engine; the ground and all that stands on it from dress.gd.
## --place= overlook (default), mulholland, canyon, pass, encino_hills, palms, flats, van_nuys, ventura, boulevard, river, freeway, interchange
const Dress := preload("res://src/worlds/valley/dress.gd")
const Backdrop := preload("res://src/worlds/valley/backdrop.gd")
const GOLDEN := 18.35

var dress: Dress
var backdrop: Backdrop

func _init() -> void:
	data_dir = "res://data/valley"

func _extras() -> void:
	_water.visible = false             # the land never comes near sea level
	pack.index.erase("far")
	dress = Dress.new(self, data_dir)
	backdrop = Backdrop.new(self, data_dir, dress.mask)
	var args := " ".join(OS.get_cmdline_user_args())
	if not args.contains("--time="):
		Game.time_of_day = GOLDEN
	if not args.contains("--wet=") and not args.contains("--rain="):
		Game.wetness = 0.0             # it has not rained since April
		Game.rain = 0.0

func _process(dt: float) -> void:
	super(dt)
	var p := Game.car.global_position if Game.car else _spawn.origin
	dress.step(p.x + Game.origin_x, p.z + Game.origin_z, Game.car.linear_velocity if Game.car else Vector3.ZERO, _ready_ok)
	backdrop.step(dt, get_parent().get_node_or_null("atmosphere"))

func ensure_ground(pos: Vector3) -> void:
	super(pos)
	if dress:
		dress.ensure(pos.x + Game.origin_x, pos.z + Game.origin_z, 40.0)

func _physics_process(dt: float) -> void:
	super(dt)
	if dress and Game.car and not Game.car.freeze:
		var p := Game.car.global_position + Game.car.linear_velocity * 0.15
		dress.ensure(p.x + Game.origin_x, p.z + Game.origin_z, 6.0)

func is_ready_to_drive() -> bool:
	return super() and dress.has_ground(_spawn.origin.x + Game.origin_x, _spawn.origin.z + Game.origin_z)

func _exit_tree() -> void:
	dress.stop()
	super()
