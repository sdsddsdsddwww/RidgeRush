extends SceneTree
## Ridge Rush smoke / visual runner (run with real rendering):
##   godot --path E:\GODOT\RidgeRush --script res://tests/smoke_runner.gd
## Drives all three sports with simulated inputs, checks trick scoring, crashes, rings, stars, save,
## and writes screenshots to res://docs/shots/.

var main: Node3D
var passes := 0
var fails := 0
var events: Array = []
var jumps := 0
var crashes := 0
var tricks: Array = []
var shots_dir := ""
var save_path := "user://ridge_save.cfg"


func _initialize() -> void:
	shots_dir = ProjectSettings.globalize_path("res://docs/shots")
	DirAccess.make_dir_recursive_absolute(shots_dir)
	call_deferred("_run")


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		passes += 1
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "   ", detail)


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout * 1000.0):
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _shot(shot_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(shots_dir + "/" + shot_name + ".png")
	print("SHOT  ", shot_name)


func _release_all() -> void:
	for a in ["rr_left", "rr_right", "rr_accel", "rr_brake", "rr_jump", "rr_dash"]:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)


func _pilot_tick(look: float = 7.0, aim_u: float = 0.0) -> void:
	var r: Rider = main.rider
	var c: Course = main.course
	var s: float = c.s_of(r.pos)
	var s2: float = s + look
	var dx: float = c.center_x(s2) + aim_u - r.pos.x
	var dz: float = -(s2 - s)
	var desired: float = atan2(-dx, -dz)
	var err: float = wrapf(desired - r.yaw, -PI, PI)
	Input.action_release("rr_left")
	Input.action_release("rr_right")
	if err > 0.02:
		Input.action_press("rr_left")
	elif err < -0.02:
		Input.action_press("rr_right")


func _drive_until(cond: Callable, timeout: float, aim_u: float = 0.0, look: float = 7.0) -> bool:
	var t0 := Time.get_ticks_msec()
	Input.action_press("rr_accel")
	while Time.get_ticks_msec() - t0 < int(timeout * 1000.0):
		_pilot_tick(look, aim_u)
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _teleport_near_finish(dist: float = 26.0) -> void:
	var r: Rider = main.rider
	var c: Course = main.course
	var s: float = Course.LEN - dist
	var x: float = c.center_x(s)
	r.pos = Vector3(x, c.ground_height(x, -s) + 0.05, -s)
	r.prev_pos = r.pos
	r.yaw = c.yaw_at(s)
	r.speed = 20.0
	r.vy = 0.0
	r.on_ground = true
	r.crash_timer = 0.0
	r.invuln = 0.0
	r.respawn_pos = r.pos
	r.respawn_yaw = r.yaw
	r.state = "run"


func _run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	main = scene.instantiate()
	root.add_child(main)
	await _wait(1.6)

	# ---------------- MENU ----------------
	print("== MENU ==")
	_check(main.state == "menu", "menu_state")
	_check(main.ui.cards.size() == 3, "menu_has_3_cards")
	_check(main.ui.card_vps.size() == 3, "menu_has_3_live_viewports")
	_check(main.world != null and main.course != null, "menu_showcase_world_built")
	await _shot("01_menu")
	main._cycle_select(1)
	await _wait(0.1)
	_check(main.selected_sport == "bike", "menu_cycle_select")

	# ---------------- SKI ----------------
	print("== SKI ==")
	events.clear()
	main.start_sport("ski")
	await _wait(0.45)
	_check(main.state == "play" and main.phase == "countdown", "ski_countdown_started")
	_check(main.rider != null and main.course.sport == "ski", "ski_rider_and_course")
	main.rider.jumped.connect(func() -> void: jumps += 1)
	main.rider.crashed.connect(func() -> void: crashes += 1)
	main.rider.trick_made.connect(func(n: String, pts: int, mult: int) -> void: tricks.append("%s+%d" % [n, pts]))
	await _shot("02_ski_start")
	var run_ok: bool = await _wait_until(func() -> bool: return main.phase == "run", 5.0)
	_check(run_ok, "ski_run_after_countdown")

	# drive to first kicker at s=70, u=-2.5
	var ramps: Array = main.course.ramps
	var r0: Dictionary = ramps[0]
	var aim_s: float = float(r0["s"])
	var aim_u: float = float(r0["u"])
	var near_ok: bool = await _drive_until(func() -> bool: return main.course.s_of(main.rider.pos) >= aim_s - 26.0, 12.0)
	_check(near_ok, "ski_reached_ramp_approach", "s=%.1f" % main.course.s_of(main.rider.pos))
	var shot_kicker := false
	while main.course.s_of(main.rider.pos) < aim_s - 8.5 and main.rider.on_ground:
		_pilot_tick(6.0, aim_u)
		if main.course.s_of(main.rider.pos) >= aim_s - 13.5 and not shot_kicker:
			shot_kicker = true
			await _shot("15_ski_kicker_approach")
		await process_frame
	var air_ok: bool = await _drive_until(func() -> bool: return not main.rider.on_ground, 12.0, aim_u, 6.0)
	_check(air_ok, "ski_launched_from_kicker", "s=%.1f speed=%.1f" % [main.course.s_of(main.rider.pos), main.rider.speed])
	if air_ok:
		await _wait(0.12)
		# keep W (grab) and spin right for a full 360
		Input.action_press("rr_accel")
		Input.action_press("rr_right")
		await _wait(0.42)
		await _shot("03_ski_air")
		await _wait(0.86)
		Input.action_release("rr_right")
		Input.action_release("rr_accel")
		var land_ok: bool = await _wait_until(func() -> bool: return main.rider.on_ground or main.rider.crash_timer > 0.0, 3.0)
		_check(land_ok, "ski_landed")
		await _wait(0.15)
		_check(main.rider.respawns == 0, "ski_clean_landing", "respawns=%d" % main.rider.respawns)
		_check(main.trick_pts >= 600, "ski_trick_points_scored", "trick_pts=%d score=%d" % [main.trick_pts, main.score])
		# chain combo: immediate ollie + grab
		await _release_all()
		await _wait(0.3)
		await _tap("rr_jump")
		await _wait(0.1)
		await _wait(0.08)
		Input.action_press("rr_accel")
		await _wait(0.55)
		Input.action_release("rr_accel")
		await _wait_until(func() -> bool: return main.rider.on_ground, 2.0)
		await _wait(0.1)

	# crash test: half flip on purpose (state-driven so frame pacing cannot skip the jump edge)
	await _release_all()
	await _wait_until(func() -> bool: return main.rider.on_ground and main.rider.crash_timer <= 0.0, 3.0)
	await _wait(0.12)
	var pre_respawns: int = main.rider.respawns
	var pre_tricks: int = main.trick_pts
	await _wait_until(func() -> bool: return main.rider.on_ground, 1.0)
	await _tap("rr_jump")
	await _wait_until(func() -> bool: return not main.rider.on_ground, 0.5)
	Input.action_press("rr_brake")
	await _wait_until(func() -> bool: return main.rider.flip_acc >= 205.0 or main.rider.crash_timer > 0.0, 1.5)
	Input.action_release("rr_brake")
	await _wait_until(func() -> bool: return main.rider.crash_timer > 0.0 or main.rider.on_ground, 2.5)
	await _wait(0.1)
	_check(main.rider.crash_timer > 0.0 or main.rider.respawns > pre_respawns, "ski_bad_flip_crashes", "crash_timer=%.2f respawns=%d" % [main.rider.crash_timer, main.rider.respawns])
	await _wait_until(func() -> bool: return main.rider.on_ground and main.rider.crash_timer <= 0.0, 2.5)
	await _wait(0.2)
	_check(main.rider.on_ground and main.rider.respawns == pre_respawns + 1, "ski_respawn_after_crash")
	# speeding shot on piste
	Input.action_press("rr_accel")
	await _wait(1.1)
	_pilot_tick()
	await _shot("04_ski_ride")
	await _release_all()

	# finish with boosted score to check stars + results
	main.trick_pts += 9000
	main.score += 9000
	_teleport_near_finish(24.0)
	var fin_ok: bool = await _drive_until(func() -> bool: return main.state == "results", 10.0)
	_check(fin_ok, "ski_finished_results", "state=%s s=%.1f" % [main.state, main.course.s_of(main.rider.pos)])
	_check(main.cur_stars >= 2, "ski_stars_earned", "stars=%d score=%d" % [main.cur_stars, main.score])
	_check(main.progress["ski"]["best_score"] == main.score, "ski_progress_updated")
	await _wait(2.0)
	await _shot("05_ski_results")
	await _release_all()

	# ---------------- BIKE ----------------
	print("== BIKE ==")
	main.start_sport("bike")
	await _wait(0.4)
	_check(main.state == "play" and main.course.sport == "bike", "bike_started")
	await _wait_until(func() -> bool: return main.phase == "run", 5.0)
	Input.action_press("rr_accel")
	var bike_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - bike_t0 < 1500:
		_pilot_tick()
		await process_frame
	await _shot("06_bike_ride")
	await _release_all()

	var r1: Dictionary = main.course.ramps[0]
	var b_aim_s: float = float(r1["s"])
	var b_aim_u: float = float(r1["u"])
	var b_near: bool = await _drive_until(func() -> bool: return main.course.s_of(main.rider.pos) >= b_aim_s - 26.0, 12.0)
	_check(b_near, "bike_reached_ramp_approach", "s=%.1f" % main.course.s_of(main.rider.pos))
	var b_air: bool = await _drive_until(func() -> bool: return not main.rider.on_ground, 12.0, b_aim_u, 6.0)
	_check(b_air, "bike_launched_from_kicker", "s=%.1f speed=%.1f" % [main.course.s_of(main.rider.pos), main.rider.speed])
	if b_air:
		Input.action_press("rr_accel")
		Input.action_press("rr_right")
		await _wait(0.45)
		await _shot("07_bike_air")
		await _wait(0.75)
		Input.action_release("rr_right")
		Input.action_release("rr_accel")
		await _wait_until(func() -> bool: return main.rider.on_ground or main.rider.crash_timer > 0.0, 3.0)
		await _wait(0.15)
		_check(main.trick_pts >= 600, "bike_trick_points_scored", "trick_pts=%d respawns=%d" % [main.trick_pts, main.rider.respawns])
	await _release_all()

	# backflip test on ollie: hold S for ~1.09s => full flip, clean
	await _wait(0.3)
	await _tap("rr_jump")
	await _wait(0.04)
	Input.action_press("rr_brake")
	Input.action_press("rr_accel")
	await _wait(0.86)
	Input.action_release("rr_brake")
	Input.action_release("rr_accel")
	await _wait_until(func() -> bool: return main.rider.on_ground or main.rider.crash_timer > 0.0, 2.5)
	await _wait(0.12)
	await _release_all()

	main.trick_pts += 5000
	main.score += 5000
	_teleport_near_finish(22.0)
	var bfin: bool = await _drive_until(func() -> bool: return main.state == "results", 10.0)
	_check(bfin, "bike_finished_results", "state=%s" % main.state)
	_check(main.cur_stars >= 2, "bike_stars_earned", "stars=%d score=%d" % [main.cur_stars, main.score])
	await _wait(1.4)
	await _shot("08_bike_results")
	await _release_all()

	# ---------------- WINGSUIT ----------------
	print("== WINGSUIT ==")
	main.start_sport("wingsuit")
	await _wait(0.4)
	_check(main.state == "play" and main.course.sport == "wingsuit", "wingsuit_started")
	_check(main.course.rings.size() == 17, "wingsuit_rings_built", str(main.course.rings.size()))
	await _shot("09_wing_start")
	await _wait_until(func() -> bool: return main.phase == "run", 5.0)
	await _wait(0.6)
	await _shot("10_wing_fly")

	# barrel roll trick
	var pre_trick: int = main.trick_pts
	await _tap("rr_dash")
	await _wait(0.75)
	await _wait(0.9)
	_check(main.trick_pts > pre_trick, "wingsuit_barrel_roll_scored", "trick_pts=%d" % main.trick_pts)

	# steer to first ring
	var ring_ok: bool = false
	var t_r0 := Time.get_ticks_msec()
	var shot_ring := false
	while Time.get_ticks_msec() - t_r0 < 16000:
		var r: Rider = main.rider
		var ring: Dictionary = main.course.rings[mini(r.next_ring, main.course.rings.size() - 1)]
		var rp: Vector3 = ring["pos"]
		var d: Vector3 = rp - r.pos
		var desired: float = atan2(-d.x, -d.z)
		var err: float = wrapf(desired - r.yaw, -PI, PI)
		Input.action_release("rr_left")
		Input.action_release("rr_right")
		if err > 0.025:
			Input.action_press("rr_left")
		elif err < -0.025:
			Input.action_press("rr_right")
		var s_now: float = main.course.s_of(r.pos)
		var remaining: float = float(ring["s"]) - s_now
		var t_left: float = max(0.35, remaining / max(24.0, r.speed))
		var vy_needed: float = (rp.y - r.pos.y) / t_left
		Input.action_release("rr_accel")
		Input.action_release("rr_brake")
		if vy_needed < -3.0:
			Input.action_press("rr_accel")
		elif vy_needed > 0.5:
			Input.action_press("rr_brake")
		if not shot_ring and r.next_ring == 0 and s_now > float(ring["s"]) - 20.0:
			shot_ring = true
			await _shot("11_wing_approach_ring")
		if r.next_ring >= 1:
			ring_ok = true
			break
		if r.crash_timer > 0.0:
			await _wait_until(func() -> bool: return r.crash_timer <= 0.0, 2.0)
		await process_frame
	_release_all()
	_check(ring_ok, "wingsuit_ring_passed", "next_ring=%d ring_pts=%d" % [main.rider.next_ring, main.ring_pts])
	_check(main.ring_pts >= 260, "wingsuit_ring_scored", "ring_pts=%d" % main.ring_pts)
	await _shot("12_wing_after_ring")

	# teleport near finish, boost score, fly through finish
	main.trick_pts += 5000
	main.score += 5000
	var wr: Rider = main.rider
	var ws: float = Course.LEN - 30.0
	wr.pos = Vector3(main.course.center_x(ws), main.course.height(main.course.center_x(ws), -ws) + 20.0, -ws)
	wr.prev_pos = wr.pos
	wr.yaw = main.course.yaw_at(ws)
	wr.speed = 32.0
	wr.pitch = -0.05
	wr.crash_timer = 0.0
	wr.invuln = 0.0
	wr.respawn_pos = wr.pos
	wr.respawn_yaw = wr.yaw
	wr.next_ring = main.course.rings.size()
	var wfin: bool = await _wait_until(func() -> bool: return main.state == "results", 8.0)
	_check(wfin, "wingsuit_finished_results", "state=%s s=%.1f" % [main.state, main.course.s_of(main.rider.pos)])
	_check(main.cur_stars >= 2, "wingsuit_stars_earned", "stars=%d score=%d" % [main.cur_stars, main.score])
	await _wait(1.8)
	await _shot("13_wing_results")

	# ---------------- MENU AFTER (progress + save) ----------------
	print("== SAVE / MENU ==")
	var cf := ConfigFile.new()
	var load_err := cf.load(save_path)
	_check(load_err == OK, "save_file_exists")
	_check(int(cf.get_value("ski", "best_score", 0)) == int(main.progress["ski"]["best_score"]) and int(cf.get_value("ski", "best_score", 0)) > 0, "save_ski_best_persisted", "val=%s" % str(cf.get_value("ski", "best_score", 0)))
	_check(int(cf.get_value("bike", "best_score", 0)) > 0 and int(cf.get_value("wingsuit", "best_score", 0)) > 0, "save_bike_wing_persisted")
	var total_stars := 0
	for k in ["ski", "bike", "wingsuit"]:
		total_stars += int(cf.get_value(k, "stars", 0))
	_check(total_stars >= 6, "save_stars_persisted", "total=%d" % total_stars)

	main.go_menu()
	await _wait(1.2)
	_check(main.state == "menu", "back_to_menu")
	_check(main.ui.menu_total_label.text.contains(str(total_stars)), "menu_total_stars_label", main.ui.menu_total_label.text)
	await _shot("14_menu_progress")

	print("SUMMARY pass=%d fail=%d" % [passes, fails])
	quit(0 if fails == 0 else 1)