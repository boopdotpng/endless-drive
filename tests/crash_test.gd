extends Node
## Verifies tiered tactile crashes (glance, traffic shunt + 4s hazards, hard slam + camera punch),
## rolling reset, knockable bollards, and knockable road signs.
var fails := 0

func check(label: String, ok: bool, info := "") -> void:
	fails += 0 if ok else 1
	print("%s %-42s %s" % ["PASS" if ok else "FAIL", label, info])

func wait_phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func wait_proc(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _ready() -> void:
	Game.time_of_day = 22.0
	Game.day_length_min = 0.0
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	while not main.released:
		await wait_proc(1)
	if main.has_node("menu"):
		var m: Node = main.get_node("menu")
		if m.has_method("close"):
			m.close()
		elif m.get("_root"):
			m._root.visible = false
		Game.menu_open = false
	var car: Car = Game.car
	var cam: ChaseCamera = main.camera
	var audio: Node = main.get_node("car_audio")
	while not audio._ready_to_play:
		await wait_proc(1)
	check("audio has muted impact shots", audio._shots.has("slam") and audio._shots.has("shunt") and audio._shots.has("chirp") and audio._shots.has("clank"))

	# Track car.impact emissions.
	var seen_tiers := {Car.ImpactTier.GLANCE: 0, Car.ImpactTier.TRAFFIC: 0, Car.ImpactTier.SLAM: 0}
	car.impact.connect(func(tier: int, _k: float, _p: Vector3, _n: Vector3, _t: Vector3) -> void:
		seen_tiers[tier] = seen_tiers.get(tier, 0) + 1)

	car.freeze = false
	car.control_enabled = false

	# --- 1. Tier 1: Guardrail / Wall Glance (sparks, scrape_level, momentum preserved) ---
	var rail := StaticBody3D.new()
	var rcs := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(1.0, 2.2, 80.0)
	rcs.shape = rbox
	rail.add_child(rcs)
	rail.collision_layer = 1
	add_child(rail)
	rail.global_position = Vector3(2.2, 1.0, -40.0)
	car.place(Transform3D(Basis(Vector3.UP, -0.14), Vector3(0.0, 0.05, 0.0)))
	car.linear_velocity = Vector3(3.1, 0.0, -22.0)
	var peak_scrape := 0.0
	var saw_glance_sparks := false
	for i in 120:
		await wait_phys(1)
		peak_scrape = maxf(peak_scrape, car.scrape_level)
		if car._spark_mi.visible:
			saw_glance_sparks = true
	var glance_fwd := -car.linear_velocity.z
	check("glance triggers GLANCE tier", seen_tiers[Car.ImpactTier.GLANCE] > 0, "count=%d" % seen_tiers[Car.ImpactTier.GLANCE])
	check("glance drives scrape_level", peak_scrape > 0.15, "peak=%.2f" % peak_scrape)
	check("glance emits golden spark ribbon", saw_glance_sparks)
	check("glance preserves forward momentum", glance_fwd > 14.0, "fwd=%.1f m/s" % glance_fwd)
	rail.queue_free()

	# --- 2. Tier 3: Hard Wall Slam (SLAM tier, camera punch in chase & cockpit, sparks + dust) ---
	var wall := StaticBody3D.new()
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(30.0, 5.0, 1.0)
	wcs.shape = wbox
	wall.add_child(wcs)
	wall.collision_layer = 1
	add_child(wall)
	wall.global_position = Vector3(0.0, 2.0, -10.0)
	cam.view = 0
	car.place(Transform3D.IDENTITY)
	car.linear_velocity = Vector3(0.0, 0.0, -18.0)
	var peak_jolt_chase := 0.0
	var saw_slam_sparks := false
	var saw_slam_dust := false
	for i in 120:
		await wait_phys(1)
		peak_jolt_chase = maxf(peak_jolt_chase, cam._jolt_amp)
		if car._spark_mi.visible: saw_slam_sparks = true
		if car._dust_mi.visible: saw_slam_dust = true
	# Wait ~0.4s process frames so jolt decays completely.
	await wait_proc(35)
	var jolt_settled_chase: bool = cam._jolt_amp < 0.01
	check("hard slam triggers SLAM tier", seen_tiers[Car.ImpactTier.SLAM] > 0, "count=%d" % seen_tiers[Car.ImpactTier.SLAM])
	check("hard slam emits sparks and dust", saw_slam_sparks and saw_slam_dust, "sparks=%s dust=%s" % [saw_slam_sparks, saw_slam_dust])
	check("hard slam punches chase camera", peak_jolt_chase > 0.25, "amp=%.2f" % peak_jolt_chase)
	check("chase camera jolt decays cleanly", jolt_settled_chase, "rem=%.3f" % cam._jolt_amp)

	# Cockpit view comfort check on slam.
	cam.view = 3
	car.place(Transform3D.IDENTITY)
	car.linear_velocity = Vector3(0.0, 0.0, -18.0)
	var peak_jolt_fp := 0.0
	for i in 120:
		await wait_phys(1)
		peak_jolt_fp = maxf(peak_jolt_fp, cam._jolt_amp)
	await wait_proc(35)
	check("cockpit camera jolt triggers & decays", peak_jolt_fp > 0.25 and cam._jolt_amp < 0.01, "peak=%.2f rem=%.3f" % [peak_jolt_fp, cam._jolt_amp])
	cam.view = 0
	wall.queue_free()

	# --- 3. Switch to Manhattan: test Rolling Reset, Traffic Shunt + Hazards, Knockable Bollards & Signs ---
	main.start_mode("manhattan")
	var t0 := Time.get_ticks_msec()
	while (Game.world == null or not Game.world.is_scene_ready()) and Time.get_ticks_msec() - t0 < 25000:
		await wait_proc(1)
	while not main.released:
		await wait_proc(1)
	car.freeze = false
	car.control_enabled = false
	await wait_proc(20)

	# Rolling Reset check via main.reset_car()
	main.reset_car()
	var roll_spd := car.linear_velocity.dot(-car.global_basis.z)
	await wait_phys(60)
	check("rolling reset launches gently (~11 m/s)", roll_spd >= 8.0 and roll_spd <= 13.0, "v=%.1f m/s" % roll_spd)
	check("rolling reset stays upright on wheels", car.global_basis.y.y > 0.92 and car.wheel_contact.has(true), "up=%.2f" % car.global_basis.y.y)

	# Weighty Traffic Shunt + ~4s amber hazard lights check
	var traffic: Traffic = main.get_node("traffic")
	for i in 120:
		await wait_phys(1)
	var target_v: TrafficVehicle = null
	for v in traffic.vehicles:
		if v.length < 6.0 and v.slot >= 0:
			target_v = v
			break
	if target_v != null:
		target_v.pose(traffic.now)
		var vpos := target_v.global_position
		var vdir := target_v.dir
		var vright := Vector3(-vdir.z, 0.0, vdir.x).normalized()
		Game.world.ensure_ground(vpos)
		Game.world.ensure_ground(vpos - vright * 3.0)
		car.place(Transform3D(Basis.looking_at(vdir, Vector3.UP), vpos - vright * 2.8))
		car.linear_velocity = vdir * (target_v.v + 3.0) + vright * 9.5
		var saw_hazard := false
		var max_push := 0.0
		var hazard_dur := 0.0
		for i in 90:
			await wait_phys(1)
			if target_v.custom.a > 1.5:
				saw_hazard = true
				hazard_dur = maxf(hazard_dur, target_v.hazard_until - traffic.now)
			max_push = maxf(max_push, absf(target_v.push))
		check("traffic shunt fires TRAFFIC tier", seen_tiers[Car.ImpactTier.TRAFFIC] > 0, "count=%d" % seen_tiers[Car.ImpactTier.TRAFFIC])
		check("traffic shunt blinks amber hazards ~4s", saw_hazard and hazard_dur > 2.5, "a=%.1f rem=%.1fs" % [target_v.custom.a, hazard_dur])
		check("traffic shunt pushes vehicle sideways", max_push > 0.20, "push=%.2fm" % max_push)
	else:
		check("found traffic vehicle to shunt", false, "none spawned")

	# Knockable Roadside Bollard check in Manhattan
	var w := Game.world
	var b_key := ""
	var b_rec: Array = []
	for k: String in w._bollard_bases:
		for rec: Array in w._bollard_bases[k]:
			if not rec[4]:
				b_key = k
				b_rec = rec
				break
		if not b_rec.is_empty():
			break
	if not b_rec.is_empty():
		var bpos := Vector3(float(b_rec[0]) - Game.origin_x, float(b_rec[1]), float(b_rec[2]) - Game.origin_z)
		var bdir := Vector3(0.0, 0.0, -1.0)
		var bstart := bpos - bdir * 6.0 + Vector3(0.0, 0.2, 0.0)
		w.ensure_ground(bstart)
		w.ensure_ground(bpos)
		car.place(Transform3D(Basis.looking_at(bdir, Vector3.UP), bstart))
		car.linear_velocity = bdir * 16.0
		car.throttle = 0.5
		var b_hit := false
		for i in 120:
			await wait_phys(1)
			if b_rec[4]:
				b_hit = true
				break
		var b_body_ok: bool = b_hit and not w._knocked_bollards.is_empty() and is_instance_valid(w._knocked_bollards[-1].body)
		var b_flow_ok: bool = car.linear_velocity.dot(bdir) > 12.0
		check("bollard knock hides & launches physics", b_body_ok, "hit=%s count=%d" % [b_hit, w._knocked_bollards.size()])
		check("bollard knock preserves car flow", b_flow_ok, "v=%.1f m/s" % car.linear_velocity.dot(bdir))
	else:
		check("found standing curb bollard", false, "none in _bollard_bases")

	# Knockable Road Sign Post check in Manhattan RoadControls
	var rc: RoadControls = w._controls
	for i in 40:
		await wait_proc(1)
	var s_entry: Dictionary = {}
	var sdir := Vector3(0.0, 0.0, -1.0)
	if rc != null:
		var space := car.get_world_3d().direct_space_state
		for e: Dictionary in rc._knock_entries:
			if e.knocked:
				continue
			var sp := Vector3(float(e.x) - Game.origin_x, float(e.y), float(e.z) - Game.origin_z)
			# Approach along the street direction the sign faces (-basis.z is traffic travel dir).
			var d := Vector3(-e.basis.z.x, 0.0, -e.basis.z.z)
			if d.length_squared() < 0.01:
				continue
			d = d.normalized()
			var from_p := sp - d * 6.0 + Vector3(0.0, 0.8, 0.0)
			var to_p := sp + Vector3(0.0, 0.8, 0.0)
			w.ensure_ground(from_p)
			w.ensure_ground(sp)
			var q := PhysicsRayQueryParameters3D.create(from_p, to_p, 1)
			if space.intersect_ray(q).is_empty():
				s_entry = e
				sdir = d
				break
	if not s_entry.is_empty():
		var spos := Vector3(float(s_entry.x) - Game.origin_x, float(s_entry.y), float(s_entry.z) - Game.origin_z)
		var sstart := spos - sdir * 6.0 + Vector3(0.0, 0.2, 0.0)
		w.ensure_ground(sstart)
		w.ensure_ground(spos)
		car.place(Transform3D(Basis.looking_at(sdir, Vector3.UP), sstart))
		car.linear_velocity = sdir * 16.0
		car.throttle = 0.5
		var s_hit := false
		for i in 120:
			await wait_phys(1)
			if rc._knocked_keys.has(s_entry.key):
				s_hit = true
				break
		var s_body_ok: bool = s_hit and not rc._knocked_bodies.is_empty() and is_instance_valid(rc._knocked_bodies[-1].body) and rc._knocked_keys.has(s_entry.key)
		var s_flow_ok: bool = car.linear_velocity.dot(sdir) > 12.0
		check("road sign knock hides & launches physics", s_body_ok, "hit=%s count=%d" % [s_hit, rc._knocked_bodies.size()])
		check("road sign knock preserves car flow", s_flow_ok, "v=%.1f m/s" % car.linear_velocity.dot(sdir))
	else:
		check("found standing road sign post", false, "entries=%d" % (rc._knock_entries.size() if rc else -1))

	print("CRASH_TEST %s (fails=%d)" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(0 if fails == 0 else 1)
