extends Node
## Follows the local "spot" player over its Unix socket: live frequency bands, beats and
## the current song. Read-only unless the player presses a music key. Does nothing when
## spot isn't running, and never starts it.

signal song_changed(title: String, artist: String)
signal hint(text: String)     ## Short feedback for a song control.

const BANDS := 16

var enabled := true
var connected := false
var playing := false
var title := ""
var artist := ""
var cover: Texture2D
var bands := PackedFloat32Array()
var beat := 0.0
var last_skip_msec := -10000  ## Timestamp of the latest player-initiated next/prev skip.
var tint: Color:
	get: return _tint

var _path := ""
var _levels: StreamPeerUDS
var _asked := false
var _buf := ""
var _retry := 0.0
var _wait := 2.0
var _poll := 0.0
var _burst_t := 0.0
var _burst_mode := ""
var _status_pending := false
var _target := PackedFloat32Array()
var _active := 0.0
var _uri := ""
var _seek_wait := 0.0
var _seek_run := 0
var _calls: Array[Dictionary] = [] ## Open one-shot requests.
var _img: Image
var _http: HTTPRequest
var _tint := Color(1.0, 0.15, 0.6)
var _tint_to := Color(1.0, 0.15, 0.6)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_path = OS.get_environment("SPOT_SOCK")
	if _path == "":
		var cache := OS.get_environment("XDG_CACHE_HOME")
		_path = (cache if cache != "" else OS.get_environment("HOME") + "/.cache") + "/spot/sock"
	bands.resize(BANDS)
	_target.resize(BANDS)
	_img = Image.create_empty(BANDS, 1, false, Image.FORMAT_RF)
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)
	_http.request_completed.connect(_on_cover)

func _process(dt: float) -> void:
	if enabled:
		_read_levels(dt)
		if _burst_t > 0.0:
			_burst_t = maxf(_burst_t - dt, 0.0)
			if _burst_t <= 0.0:
				_burst_mode = ""
		_poll -= dt
		if _poll <= 0.0 and connected and not _status_pending:
			_poll = 0.08 if _burst_t > 0.0 else 1.2
			if _send(["launcher", "status"], _on_status, true):
				_status_pending = true
	elif _levels:
		_drop()
	_run_calls()
	_keys(dt)
	_publish(dt)

## Song controls. Going back restarts the song first, then goes to the one before. Seeking (keyboard) repeats while held.
func _keys(dt: float) -> void:
	if Game.menu_open or not InputMap.has_action("music_seek_on"):
		return
	# On a controller: hold L1, then D-pad left, right or up.
	var mod := InputMap.has_action("music_mod") and Input.is_action_pressed("music_mod")
	if Input.is_action_just_pressed("music_pause") or (mod and Input.is_action_just_pressed("pad_up")):
		command(["set", "paused=yes" if playing else "paused=no"])
		hint.emit("Paused" if playing else "Playing")
	if Input.is_action_just_pressed("music_prev") or (mod and Input.is_action_just_pressed("pad_left")):
		command(["prev"])
	if Input.is_action_just_pressed("music_next") or (mod and Input.is_action_just_pressed("pad_right")):
		command(["next"])
	var way := int(Input.is_action_pressed("music_seek_on")) - int(Input.is_action_pressed("music_seek_back"))
	_seek_wait -= dt
	if way == 0:
		_seek_wait = 0.0
		_seek_run = 0
	elif _seek_wait <= 0.0:
		_seek_wait = 0.5 if _seek_run == 0 else 0.3
		_seek_run += 1
		command(["set", "seek=%+d" % (10 * way)])
		hint.emit("%+d seconds" % (10 * way * _seek_run))

## Send a spot command, e.g. ["next"]. Only call this for something the player asked for.
func command(args: Array) -> void:
	if not connected:
		return
	if args.size() > 0:
		var cmd := str(args[0])
		if cmd == "next" or cmd == "prev":
			last_skip_msec = Time.get_ticks_msec()
			_burst_t = 2.5
			_burst_mode = "track"
		elif cmd == "set" and args.size() > 1 and str(args[1]).begins_with("paused="):
			_burst_t = 2.5
			_burst_mode = "pause"
	_send(args, func(_t: String) -> void: _poll = 0.0)

func _open() -> StreamPeerUDS:
	if not FileAccess.file_exists(_path) and not DirAccess.dir_exists_absolute(_path.get_base_dir()):
		return null
	var s := StreamPeerUDS.new()
	return s if s.connect_to_host(_path) == OK else null

func _drop() -> void:
	if _levels:
		_levels.disconnect_from_host()
	_levels = null
	connected = false
	playing = false
	_asked = false
	_buf = ""
	_burst_t = 0.0
	_burst_mode = ""
	_status_pending = false
	_target.fill(0.0)

func _read_levels(dt: float) -> void:
	if _levels == null:
		_retry -= dt
		if _retry > 0.0:
			return
		_wait = minf(_wait * 2.0, 40.0)   ## Back off while spot is not running.
		_retry = _wait
		_levels = _open()
		if _levels == null:
			return
	_levels.poll()
	match _levels.get_status():
		StreamPeerSocket.STATUS_CONNECTING:
			return
		StreamPeerSocket.STATUS_CONNECTED:
			pass
		_:
			_drop()
			return
	if not _asked:
		_asked = true
		_levels.put_data("launcher\tlevels\n".to_utf8_buffer())
	var n := _levels.get_available_bytes()
	if n <= 0:
		return
	_buf += (_levels.get_data(n)[1] as PackedByteArray).get_string_from_ascii()
	var lines := _buf.split("\n")
	_buf = lines[lines.size() - 1]
	for i in lines.size() - 1:
		var f := lines[i].split("\t")
		if f.size() < BANDS + 1:
			continue           ## The leading "0" status line.
		connected = true
		_wait = 2.0
		for b in BANDS:
			_target[b] = float(f[b]) / 99.0
		beat = maxf(beat, float(f[BANDS]) / 99.0)

func _send(args: Array, done: Callable, is_status := false) -> bool:
	var s := _open()
	if s:
		_calls.append({"s": s, "line": "\t".join(args) + "\n", "sent": false, "data": PackedByteArray(), "done": done, "is_status": is_status, "until": Time.get_ticks_msec() + 4000})
		return true
	return false

func _run_calls() -> void:
	for i in range(_calls.size() - 1, -1, -1):
		var c := _calls[i]
		var s: StreamPeerUDS = c.s
		s.poll()
		var st := s.get_status()
		if st == StreamPeerSocket.STATUS_CONNECTED:
			if not c.sent:
				c.sent = true
				s.put_data((c.line as String).to_utf8_buffer())
			var n := s.get_available_bytes()
			if n > 0:
				c.data.append_array(s.get_data(n)[1])
		if (c.sent and st != StreamPeerSocket.STATUS_CONNECTED) or st == StreamPeerSocket.STATUS_ERROR or Time.get_ticks_msec() > c.until:
			_calls.remove_at(i)
			if c.is_status:
				_status_pending = false
			var text: String = c.data.get_string_from_utf8()
			if text.begins_with("0\n"):
				c.done.call(text.substr(2))

func _on_status(text: String) -> void:
	var f := text.strip_edges(false, true).split("\n")[0].split("\t")
	if f.size() < 5:
		playing = false
		return
	var was_playing := playing
	playing = f[0] == "1"
	if _burst_mode == "pause" and playing != was_playing:
		_burst_t = 0.0
		_burst_mode = ""
		_poll = 1.2
	var new_uri := f[3]
	var new_title := _calm(f[1])
	if new_uri == _uri and new_title == title:
		return
	_uri = new_uri
	title = new_title
	artist = f[2]
	cover = null
	if _burst_mode == "track":
		_burst_t = 0.0
		_burst_mode = ""
		_poll = 1.2
	song_changed.emit(title, artist)
	_http.cancel_request()
	if f[4].begins_with("https://"):
		_http.request(f[4])

## A title in capitals only is a wall in script lettering: give it normal case.
func _calm(t: String) -> String:
	if t != t.to_upper() or t == t.to_lower() or t.length() < 5:
		return t
	var words := t.to_lower().split(" ")
	for i in words.size():
		if i == 0 or not words[i] in ["a", "an", "and", "at", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with"]:
			for j in words[i].length():
				if words[i][j].to_upper() != words[i][j]:
					words[i] = words[i].substr(0, j) + words[i][j].to_upper() + words[i].substr(j + 1)
					break
	return " ".join(words)

func _on_cover(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var img := Image.new()
	if img.load_jpg_from_buffer(body) != OK and img.load_png_from_buffer(body) != OK:
		return
	cover = ImageTexture.create_from_image(img)
	_tint_to = _accent(img)

## The most vivid common hue, pushed to neon brightness.
func _accent(src: Image) -> Color:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGB8)
	img.resize(24, 24, Image.INTERPOLATE_BILINEAR)
	var score := PackedFloat32Array()
	score.resize(24)
	for y in 24:
		for x in 24:
			var c := img.get_pixel(x, y)
			score[int(c.h * 23.99)] += c.s * c.s * c.v
	var best := 0
	for i in 24:
		if score[i] > score[best]:
			best = i
	if score[best] < 1.5:
		return Color(0.75, 0.85, 1.0)   ## A grey cover gets cool white.
	return Color.from_hsv((best + 0.5) / 24.0, 0.85, 1.0)

func _publish(dt: float) -> void:
	_active = move_toward(_active, 1.0 if connected and playing and enabled else 0.0, dt * 0.7)
	beat *= exp(-dt * 6.0)
	var k := 1.0 - exp(-dt * 22.0)  ## Spot sends 20 Hz; glide between lines.
	var sum := [0.0, 0.0, 0.0]
	for b in BANDS:
		bands[b] += (_target[b] - bands[b]) * k
		sum[0 if b < 4 else (1 if b < 10 else 2)] += bands[b]
		_img.set_pixel(b, 0, Color(bands[b] * _active, 0, 0))
	Game.spectrum.update(_img)
	_tint = _tint.lerp(_tint_to, 1.0 - exp(-dt * 1.2))
	var bass: float = sum[0] / 4.0 * _active
	var mid: float = sum[1] / 6.0 * _active
	var treble: float = sum[2] / 6.0 * _active
	var rs := RenderingServer
	rs.global_shader_parameter_set(&"music_active", _active)
	rs.global_shader_parameter_set(&"music_bass", bass)
	rs.global_shader_parameter_set(&"music_mid", mid)
	rs.global_shader_parameter_set(&"music_treble", treble)
	rs.global_shader_parameter_set(&"music_level", (bass + mid + treble) / 3.0)
	rs.global_shader_parameter_set(&"music_beat", beat * _active)
	rs.global_shader_parameter_set(&"music_tint", _tint)
