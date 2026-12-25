extends RefCounted
## Hazier air, a lower and warmer sun, rose sunsets and headlight beams, laid over whatever atmosphere.gd set.
## Each touched property remembers its base value. A value we did not write is a new base from the atmosphere,
## so the two never compound, and release() puts the exact bases back.

var _base := {}   ## key -> value the atmosphere wants
var _mine := {}   ## key -> value we left there, as read back
var _where := {}  ## key -> [object, property, is shader parameter]
var _beams: MeshInstance3D
var _beam_mat: ShaderMaterial
var _time := -1.0

func update(atmo: Node, look: Dictionary, k: float) -> void:
	_stretch_evening(k)
	if atmo == null or not "env" in atmo:
		_update_beams(look, k, false)
		return
	var env: Environment = atmo.env
	var night := Game.night_amount()
	var gold := _golden()
	var warm: float = look.sun_warm
	var rose: float = look.rose * gold

	# Air. Less extra haze at noon, and rain already brings its own.
	_put(env, &"fog_density", func(v: float) -> float: return v * lerpf(1.0, lerpf(look.haze, 1.0 + (look.haze - 1.0) * 0.4, Game.rain), k))
	_put(env, &"fog_light_color", func(c: Color) -> Color: return _tint(c, (look.haze_color as Vector3).lerp(Vector3(1.06, 0.92, 1.02), rose * 0.5), k))
	_put(env, &"fog_sun_scatter", func(v: float) -> float: return v * lerpf(1.0, 2.2, k))
	_put(env, &"volumetric_fog_density", func(v: float) -> float: return v * lerpf(1.0, 1.0 + (look.haze - 1.0) * 0.5, k))

	# The picture pass makes its own bloom from film_light.gd, which buys most of its cost back.
	_put(env, &"glow_intensity", func(v: float) -> float: return v * (1.0 - k))
	_put(env, &"glow_enabled", func(v: bool) -> bool: return v and k < 1.0)

	# Sky. Orange low, magenta in the clouds, violet overhead.
	if env.sky and env.sky.sky_material is ShaderMaterial:
		var m: ShaderMaterial = env.sky.sky_material
		_put(m, &"horizon", func(v: Vector3) -> Vector3: return v * _k3(Vector3(1.0 + warm * 0.10, 1.0, 1.0 - warm * 0.14) * Vector3.ONE.lerp(Vector3(1.12, 1.04, 0.84), rose), k), true)
		_put(m, &"zenith", func(v: Vector3) -> Vector3: return v * _k3(Vector3(1.0 + warm * 0.12, 1.0, 1.0 - warm * 0.12) * Vector3.ONE.lerp(Vector3(1.12, 0.94, 1.12), rose), k), true)
		_put(m, &"glow", func(v: Vector3) -> Vector3: return v * _k3(Vector3.ONE.lerp(Vector3(1.30, 1.06, 0.80), maxf(rose, warm * 0.5)), k), true)
		_put(m, &"cloud_lit", func(v: Vector3) -> Vector3: return v * _k3(Vector3(1.0 + warm * 0.06, 1.0, 1.0 - warm * 0.10) * Vector3.ONE.lerp(Vector3(1.18, 0.78, 1.02), rose), k), true)
		_put(m, &"sun_dir", func(v: Vector3) -> Vector3: return _lower(v, look.sun_drop, k), true)

	var sun: DirectionalLight3D = atmo.sun
	var is_sun := sun.light_color.r > 0.9
	_put(sun, &"light_color", func(c: Color) -> Color: return _tint(c, Vector3(1.0, 1.0 - warm * 0.10, 1.0 - warm * 0.34), k) if is_sun else _tint(c, Vector3(1.0, 1.02, 0.94), k))
	_put(sun, &"light_energy", func(v: float) -> float: return v * lerpf(1.0, 1.08, k))
	_put(sun, &"basis", func(b: Basis) -> Basis: return Basis.looking_at(-_lower(b.z, look.sun_drop, k), Vector3.UP) if is_sun else b)
	_update_beams(look, k, env.volumetric_fog_enabled)

func release() -> void:
	for key: String in _where:
		var w: Array = _where[key]
		if is_instance_valid(w[0]) and _read(w) == _mine[key]:
			_write(w, _base[key])
	_base.clear()
	_mine.clear()
	_where.clear()
	_time = -1.0
	if is_instance_valid(_beams):
		_beams.queue_free()
	_beams = null

func _put(obj: Object, prop: StringName, change: Callable, param := false) -> void:
	var key := "%d:%s" % [obj.get_instance_id(), prop]
	if not _where.has(key):
		_where[key] = [obj, prop, param]
	var w: Array = _where[key]
	var now: Variant = _read(w)
	if now == null:
		return
	if not _mine.has(key) or now != _mine[key]:
		_base[key] = now
	var want: Variant = change.call(_base[key])
	if want != now:
		_write(w, want)
		now = _read(w)
	_mine[key] = now

func _read(w: Array) -> Variant:
	return w[0].get_shader_parameter(w[1]) if w[2] else w[0].get(w[1])

func _write(w: Array, v: Variant) -> void:
	if w[2]:
		w[0].set_shader_parameter(w[1], v)
	else:
		w[0].set(w[1], v)

func _k3(v: Vector3, k: float) -> Vector3:
	return Vector3.ONE.lerp(v, k)

func _tint(c: Color, by: Vector3, k: float) -> Color:
	var m := _k3(by, k)
	return Color(c.r * m.x, c.g * m.y, c.b * m.z, c.a)

func _lower(d: Vector3, drop: float, k: float) -> Vector3:
	if d.y <= 0.0:
		return d
	return Vector3(d.x, d.y * lerpf(1.0, drop, k), d.z).normalized()

## 1 around sunset, 0.6 around sunrise.
func _golden() -> float:
	var t := Game.time_of_day
	return maxf(smoothstep(16.4, 18.2, t) * (1.0 - smoothstep(19.6, 20.6, t)), 0.6 * smoothstep(5.0, 5.9, t) * (1.0 - smoothstep(6.8, 8.2, t)))

## Golden hour and dusk pass at 40% speed.
func _stretch_evening(k: float) -> void:
	var t := Game.time_of_day
	var step := t - _time
	if _time >= 0.0 and Game.day_length_min > 0.0 and step > 0.0 and step < 0.05:
		t -= step * 0.6 * k * smoothstep(16.6, 17.3, t) * (1.0 - smoothstep(19.6, 20.2, t))
		Game.time_of_day = t
	_time = t

func _update_beams(look: Dictionary, k: float, foggy: bool) -> void:
	var on: float = look.beams * k * maxf(Game.night_amount(), Game.rain * 0.5) * (0.4 if foggy else 1.0)
	if on < 0.005 or Game.car == null:
		if is_instance_valid(_beams):
			_beams.visible = false
		return
	if not is_instance_valid(_beams):
		_beam_mat = ShaderMaterial.new()
		_beam_mat.shader = load("res://src/film/beams.gdshader")
		var box := BoxMesh.new()
		box.size = Vector3(12, 4, 30)
		box.material = _beam_mat
		_beams = MeshInstance3D.new()
		_beams.mesh = box
		_beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beams.position = Vector3(0, 2.0, -17.1)
		Game.car.add_child(_beams)
	_beams.visible = true
	_beam_mat.set_shader_parameter("strength", on * 0.06)
