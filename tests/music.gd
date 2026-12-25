extends Node
## Run in real time (no --fixed-fps) with SPOT_SOCK pointing at fake_spot.py.
func _ready() -> void:
	for a in ["music_pause", "music_next", "music_prev", "music_seek_on", "music_seek_back"]:
		InputMap.add_action(a)
	var m: Node = load("res://src/audio/music.gd").new()
	add_child(m)
	var beats := 0
	var frames := 0
	var was := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
		frames += 1
		if m.beat > 0.8 and was <= 0.8:
			beats += 1
		was = m.beat
	for press: Array in [["music_seek_on", 0.1], ["music_seek_back", 1.0], ["music_next", 0.1], ["music_prev", 0.1], ["music_pause", 0.1]]:
		_send(press[0], true)
		await get_tree().create_timer(press[1]).timeout
		_send(press[0], false)
		await get_tree().create_timer(0.15).timeout
	await get_tree().create_timer(0.5).timeout
	var ok: bool = m.connected and m.playing and m.title == "Test Song" and beats >= 7 and beats <= 11 and m.bands[8] > 0.02
	print("FPS ", frames / 5)
	print("MUSIC %s connected=%s song=%s beats=%d band8=%.2f" % ["OK" if ok else "FAILED", m.connected, m.title, beats, m.bands[8]])
	get_tree().quit(0 if ok else 1)

func _send(action: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)
