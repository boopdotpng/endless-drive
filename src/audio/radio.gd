extends Node
var T: Array = []
func _m(k: String) -> void: T.append([k, Time.get_ticks_usec()])
## Four stations of generated music. Off until asked for: radio_next steps through them, then off.
signal station_changed(name: String)
const Composer := preload("res://src/audio/composer.gd")
const Dsp := preload("res://src/audio/dsp.gd")
const CACHE := "user://radio_v2"
const AHEAD := 2                 ## Sections kept ready beyond the one playing.

var volume := 0.8                ## 0..1, for the menu.
var station := -1                ## -1 is off.

var _player := AudioStreamPlayer.new()
var _static := AudioStreamPlayer.new()
var _playback: AudioStreamGeneratorPlayback
var _filter := AudioEffectLowPassFilter.new()
var _thread: Thread
var _wake := Semaphore.new()
var _lock := Mutex.new()
var _quit := false
var _job := -1                   ## Station the worker is filling.
var _gen := 0                    ## Bumped on every change so stale work is dropped.
var _queue: Array[PackedVector2Array] = []
var _at := 0
var _place: Array[int] = [0, 0, 0, 0] ## Section each station resumes at.
var _fade := 0.0
var _muffled := false

static func names() -> Array[String]:
	var o: Array[String] = []
	for s in Composer.STATIONS:
		o.append(s.name)
	return o

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var b := AudioServer.get_bus_index("Radio")
	if b < 0:
		b = AudioServer.bus_count
		AudioServer.add_bus(b)
		AudioServer.set_bus_name(b, "Radio")
	_filter.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(b, _filter)
	AudioServer.set_bus_effect_enabled(b, 0, false)
	var g := AudioStreamGenerator.new()
	g.mix_rate = Composer.RATE
	g.buffer_length = 0.6
	_player.stream = g
	_player.bus = "Radio"
	add_child(_player)
	_static.bus = "Radio"
	add_child(_static)

func station_name() -> String:
	return "Off" if station < 0 else Composer.STATIONS[station].name

func set_station(i: int) -> void:
	i = clampi(i, -1, Composer.STATIONS.size() - 1)
	if i == station:
		return
	station = i
	_lock.lock()
	_gen += 1
	_job = i
	_queue.clear()
	_lock.unlock()
	_at = 0
	_fade = 0.0
	if i < 0:
		_player.stop()
		_playback = null
		_static.stop()
	else:
		if _thread == null:
			_thread = Thread.new()
			_thread.start(_work, Thread.PRIORITY_NORMAL)
		_player.stop()
		_player.play()
		_playback = _player.get_stream_playback()
		if _static.stream:
			_static.volume_linear = 0.10
			_static.play(randf())
		_wake.post()
	station_changed.emit(station_name())

func _process(dt: float) -> void:
	if InputMap.has_action("radio_next") and (not Game.menu_open and Input.is_action_just_pressed("radio_next")):
		set_station(-1 if station == Composer.STATIONS.size() - 1 else station + 1)
	if station < 0:
		return
	T.clear(); _m('start')
	var b := AudioServer.get_bus_index("Radio")
	var tunnel := 0.0
	var ca := get_node_or_null("../car_audio")
	if ca:
		tunnel = ca.in_tunnel
	# Switching an effect waits for the audio thread, so only do it on a change.
	if (tunnel > 0.02) != _muffled:
		_muffled = tunnel > 0.02
		AudioServer.set_bus_effect_enabled(b, 0, _muffled)
	_filter.cutoff_hz = lerpf(9000.0, 1900.0, sqrt(tunnel))
	AudioServer.set_bus_volume_linear(b, volume * (1.0 - 0.2 * tunnel))
	_m('bus')
	_feed()
	_m('fed')
	# Static covers the gap while the first section arrives, then dips away.
	if _static.stream == null:
		_lock.lock()
		if _hiss:
			_static.stream = _hiss
			_static.volume_linear = 0.10
			_static.play()
		_lock.unlock()
	_m('hiss')
	_fade = move_toward(_fade, 1.0 if not _queue.is_empty() else 0.0, dt * 1.6)
	_player.volume_linear = _fade
	if _static.playing:
		_static.volume_linear = 0.10 * (1.0 - _fade)
		if _fade >= 1.0:
			_static.stop()
	_m('end')
	if T[-1][1] - T[0][1] > 4000: print('SLOW ', T.map(func(q): return [q[0], q[1] - T[0][1]]))

func _feed() -> void:
	if _playback == null:
		return
	var room := _playback.get_frames_available()
	while room > 512:
		_lock.lock()
		var cur := _queue[0] if not _queue.is_empty() else PackedVector2Array()
		_lock.unlock()
		if cur.is_empty():
			return
		var n := mini(room, cur.size() - _at)
		_m('got')
		_playback.push_buffer(cur.slice(_at, _at + n))
		_m('pushed')
		_at += n
		room -= n
		if _at >= cur.size():
			_at = 0
			_lock.lock()
			_queue.pop_front()
			_place[station] = (_place[station] + 1) % Composer.count()
			_lock.unlock()
			_wake.post()

var _hiss: AudioStreamWAV

func _work() -> void:
	var h := Dsp.filter(Dsp.noise(Dsp.RATE * 2, 99), "band", 2300.0, 0.6)
	var w := Dsp.drift(h.size(), 98, 2, 30)
	for i in h.size():
		h[i] *= 0.6 + 0.4 * w[i]
	var made := Dsp.wav(Dsp.normalize(h, 0.5), true)
	_lock.lock()
	_hiss = made
	_lock.unlock()
	DirAccess.make_dir_recursive_absolute(CACHE)
	var comp: Composer = null
	var comp_at := -1            # Next section this composer can render.
	while true:
		_wake.wait()
		while true:
			_lock.lock()
			var quit := _quit
			var gen := _gen
			var job := _job
			var want := _queue.size() <= AHEAD
			var idx := (_place[job] + _queue.size()) % Composer.count() if job >= 0 else 0
			_lock.unlock()
			if quit:
				return
			if job < 0 or not want:
				break
			var path := section_path(job, idx)
			var buf := load_section(path)
			if buf.is_empty():
				if comp == null or comp.station != job or comp_at != idx:
					comp = Composer.new(job)
				buf = comp.render(idx)
				comp_at = idx + 1
				save_section(path, buf)
			_lock.lock()
			if gen == _gen:
				_queue.append(buf)
			_lock.unlock()

static func section_path(st: int, idx: int) -> String:
	return "%s/%d_%02d.qoa" % [CACHE, st, idx]

## Kept as QOA (about 35 KB a second), encoded and decoded by the engine.
static func save_section(path: String, x: PackedVector2Array) -> void:
	# A few held samples at the end absorb the decoder's two-sample lag.
	var n := x.size() + 16
	var b := PackedByteArray()
	b.resize(44 + n * 4)
	for h: Array in [[0, "RIFF"], [8, "WAVE"], [12, "fmt "], [36, "data"]]:
		for i in 4:
			b[h[0] + i] = (h[1] as String).unicode_at(i)
	b.encode_u32(4, 36 + n * 4)
	b.encode_u32(16, 16)
	b.encode_u16(20, 1)
	b.encode_u16(22, 2)
	b.encode_u32(24, Composer.RATE)
	b.encode_u32(28, Composer.RATE * 4)
	b.encode_u16(32, 4)
	b.encode_u16(34, 16)
	b.encode_u32(40, n * 4)
	var last := x.size() - 1
	for i in n:
		b.encode_s16(44 + i * 4, int(x[mini(i, last)].x * 32767.0))
		b.encode_s16(46 + i * 4, int(x[mini(i, last)].y * 32767.0))
	var w := AudioStreamWAV.load_from_buffer(b, {"compress/mode": 2, "edit/loop_mode": 0, "edit/trim": false, "edit/normalize": false})
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_32(x.size())
	f.store_buffer(w.data)
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)

static func load_section(path: String) -> PackedVector2Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return PackedVector2Array()
	var n := f.get_32()
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_QOA
	w.stereo = true
	w.mix_rate = Composer.RATE
	w.data = f.get_buffer(f.get_length() - 4)
	var p := w.instantiate_playback()
	p.start(0.0)
	var out := p.mix_audio(AudioServer.get_mix_rate() / Composer.RATE, n + 2).slice(2)
	return out if out.size() == n else PackedVector2Array()

func _exit_tree() -> void:
	if _thread:
		_lock.lock()
		_quit = true
		_lock.unlock()
		_wake.post()
		_thread.wait_to_finish()
