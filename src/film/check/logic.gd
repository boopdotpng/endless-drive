extends Node
## tools/run.sh cpu res://src/film/check/logic.tscn   Buttons, dissolve time, longer evening, 1986 calendar, clean exit.
var fails := 0

func _ready() -> void:
	InputMap.add_action("film")
	var film: Node = load("res://src/film/film_mode.gd").new()
	add_child(film)
	var seen := []
	film.changed.connect(func(on: bool) -> void: seen.append(on))
	await _press(5)
	_ok(film.enabled and film.look == 0, "tap turns it on")
	await _press(70)
	_ok(film.enabled and film.look == 1, "hold steps to the next look")
	await _frames(200)
	_ok(film._amount == 1.0 and film._blend == 1.0, "dissolve is done")
	film.look = 5
	_ok(film.look == 1, "look wraps")
	Game.day_length_min = 24.0
	Game.time_of_day = 17.8
	await _frames(1200)
	var on := Game.time_of_day - 17.8
	Game.time_of_day = 23.999
	await _frames(30)
	film.date_stamp = film.Stamp.ON
	await _frames(2)
	_ok("AUG. 24 1986" in film._stamp.text and film._stamp.text.begins_with("AM 12:"), "midnight turns the date: " + film._stamp.text.replace("\n", " "))
	await _press(5)
	await _frames(200)
	_ok(not film.enabled and not film._pass.visible and not film._under.visible and film._world._where.is_empty(), "off leaves nothing behind")
	Game.time_of_day = 17.8
	await _frames(1200)
	_ok(on / (Game.time_of_day - 17.8) < 0.5, "evening lasts %.1f times longer" % ((Game.time_of_day - 17.8) / on))
	_ok(seen == [true, false], "changed signal")
	print("FILM LOGIC ", "FAILED" if fails else "OK")
	get_tree().quit(fails)

func _ok(good: bool, what: String) -> void:
	print("  ", "ok   " if good else "FAIL ", what)
	fails += int(not good)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _press(n: int) -> void:
	Input.action_press("film")
	await _frames(n)
	Input.action_release("film")
	await _frames(3)
