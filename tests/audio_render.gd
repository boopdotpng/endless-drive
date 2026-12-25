extends Node
## Renders driving sounds and radio excerpts to WAV for tests/audio_check.py. After "--": --out=DIR --sections=N
const Sounds := preload("res://src/audio/car_sounds.gd")
const Composer := preload("res://src/audio/composer.gd")
const Dsp := preload("res://src/audio/dsp.gd")

func _ready() -> void:
	var out := "/tmp/audio_check"
	var secs := 5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		if a.begins_with("--sections="): secs = int(a.substr(11))
	DirAccess.make_dir_recursive_absolute(out)
	for id in Sounds.LOOPS + Sounds.SHOTS:
		var t := Time.get_ticks_msec()
		var s := Sounds.make(id)
		print("%-9s %5d ms" % [id, Time.get_ticks_msec() - t])
		s.save_to_wav("%s/%s_%s.wav" % [out, "loop" if id in Sounds.LOOPS else "shot", id])
	var tasks: Array[int] = []
	for i in Composer.STATIONS.size():
		tasks.append(WorkerThreadPool.add_task(_station.bind(i, secs, out)))
	for t in tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	get_tree().quit()

func _station(i: int, secs: int, out: String) -> void:
	var c := Composer.new(i)
	var all := PackedVector2Array()
	var t := Time.get_ticks_msec()
	for k in secs:
		all.append_array(c.render(k))
	var took := Time.get_ticks_msec() - t
	print("station %d: %.0f s of music in %d ms" % [i, all.size() / 44100.0, took])
	var b := PackedByteArray()
	b.resize(all.size() * 4)
	for k in all.size():
		b.encode_s16(k * 4, int(all[k].x * 32767.0))
		b.encode_s16(k * 4 + 2, int(all[k].y * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	s.stereo = true
	s.data = b
	s.save_to_wav("%s/radio_%d.wav" % [out, i])
