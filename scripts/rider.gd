class_name Rider
extends Node3D
## Player controller for all three sports. Pure kinematic, driven by the analytic Course height field.
## Ground modes (ski / bike): carve downhill, ollie, launch off kickers, spin / flip / grab in the air.
## Wingsuit mode: glide the canyon, dive & flare, thread rings, barrel roll for style points.

signal jumped
signal trick_made(trick_name: String, pts: int, mult: int)
signal landed(pts: int, chain: int, names: PackedStringArray)
signal crashed
signal respawned
signal ring_result(pts: int, chain: int, passed: bool)
signal prox_gain(pts: int)
signal dash_started
signal finished_run
signal combo_changed(chain: int)

const GRAV := 17.0
const SPIN_RATE := 5.4      # rad/s in air
const FLIP_RATE := 400.0    # deg/s
const FLOOR_EPS := 0.02

var course: Course
var sport := "ski"
var model: Node3D
var tilt: Node3D

var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var vy := 0.0
var climb_rate := 0.0
var on_ground := true
var state := "idle"          # idle / countdown / run / finished
var input_enabled := true

# air / tricks
var air_time := 0.0
var spin_total := 0.0
var spin_units := 0
var flip_acc := 0.0
var flip_units := 0
var grab_time := 0.0
var grab_done := false
var pending_pts := 0
var pending_names := PackedStringArray()
var pending_mult := 1
var settle_timer := 0.0

# combo chain
var combo_chain := 1
var chain_timer := 0.0

# timers
var crash_timer := 0.0
var invuln := 0.0
var dash_cd := 0.0
var dash_t := 0.0
var respawn_pos := Vector3.ZERO
var respawn_yaw := 0.0
var safe_timer := 0.0
var respawns := 0

# wingsuit
var pitch := -0.1
var bank := 0.0
var roll_t := -1.0
var roll_cd := 0.0
var next_ring := 0
var ring_chain := 1
var ring_chain_t := 0.0
var prox_t := 0.0
var agl := 100.0
var best_agl := 999.0

# visual smoothing
var lean := 0.0
var flip_vis := 0.0
var crash_spin := 0.0
var time_alive := 0.0
var _prev_jump := false
var _prev_dash := false


func setup(c: Course) -> void:
	course = c
	sport = c.sport
	if model != null:
		model.queue_free()
	tilt = Node3D.new()
	tilt.name = "Tilt"
	add_child(tilt)
	var mname := "rider_ski" if sport == "ski" else ("rider_bike" if sport == "bike" else "rider_wingsuit")
	model = Course.spawn_model(tilt, mname, Vector3.ZERO, 0.0, 1.0)
	reset_run()


func reset_run() -> void:
	pos = course.start_pos()
	prev_pos = pos
	yaw = course.start_yaw()
	on_ground = true
	air_time = 0.0
	spin_total = 0.0
	spin_units = 0
	flip_acc = 0.0
	flip_units = 0
	pending_flip_units = 0
	grab_time = 0.0
	grab_done = false
	pending_pts = 0
	pending_names = PackedStringArray()
	pending_mult = 1
	settle_timer = 0.0
	combo_chain = 1
	chain_timer = 0.0
	crash_timer = 0.0
	invuln = 0.0
	dash_cd = 0.0
	dash_t = 0.0
	respawn_pos = pos
	respawn_yaw = yaw
	safe_timer = 0.0
	respawns = 0
	pitch = -0.1
	bank = 0.0
	roll_t = -1.0
	roll_cd = 0.0
	next_ring = 0
	ring_chain = 1
	ring_chain_t = 0.0
	prox_t = 0.0
	best_agl = 999.0
	lean = 0.0
	_prev_jump = true
	_prev_dash = true
	flip_vis = 0.0
	crash_spin = 0.0
	time_alive = 0.0
	vy = 0.0
	climb_rate = 0.0
	agl = 100.0
	if sport == "wingsuit":
		speed = 30.0
		on_ground = false
	else:
		speed = 0.0
		on_ground = true
	position = pos
	rotation.y = yaw
	_apply_visual(0.0)


func begin_run() -> void:
	state = "run"


func _unhandled_disabled() -> void:
	pass


func _input_vec() -> Dictionary:
	var j_now: bool = Input.is_action_pressed("rr_jump")
	var d_now: bool = Input.is_action_pressed("rr_dash")
	var j_edge: bool = j_now and not _prev_jump
	var d_edge: bool = d_now and not _prev_dash
	_prev_jump = j_now
	_prev_dash = d_now
	if not input_enabled or state != "run":
		return {"steer": 0.0, "accel": false, "brake": false, "jump": false, "dash": false}
	return {
		"steer": Input.get_axis("rr_left", "rr_right"),
		"accel": Input.is_action_pressed("rr_accel"),
		"brake": Input.is_action_pressed("rr_brake"),
		"jump": j_edge,
		"dash": d_edge,
	}


func _physics_process(delta: float) -> void:
	if course == null or state == "idle":
		return
	if state == "countdown":
		_apply_visual(delta)
		return
	if state == "finished":
		_apply_visual(delta)
		return
	time_alive += delta
	prev_pos = pos
	if invuln > 0.0:
		invuln -= delta
	if dash_cd > 0.0:
		dash_cd -= delta
	if roll_cd > 0.0:
		roll_cd -= delta

	if crash_timer > 0.0:
		crash_timer -= delta
		crash_spin += delta * 13.0
		if sport != "wingsuit" and pos.y > course.ground_height(pos.x, pos.z) + 0.03:
			vy -= GRAV * delta
			pos.y += vy * delta
			pos.x += -sin(yaw) * max(speed, 4.0) * delta * 0.5
			pos.z += -cos(yaw) * max(speed, 4.0) * delta * 0.5
			speed = max(speed - 14.0 * delta, 0.0)
		if crash_timer <= 0.0:
			_respawn()
		_apply_visual(delta)
		position = pos
		rotation.y = yaw
		return

	if sport == "wingsuit":
		_physics_wingsuit(delta)
	else:
		_physics_ground(delta)

	position = pos
	rotation.y = yaw
	_apply_visual(delta)
	_check_finish()


func _check_finish() -> void:
	if state == "run" and course.s_of(pos) >= Course.LEN:
		state = "finished"
		finished_run.emit()


# ---------------------------------------------------------------------------
# Ground physics (ski / bike)
# ---------------------------------------------------------------------------
func _physics_ground(delta: float) -> void:
	var inp := _input_vec()
	var steer: float = inp["steer"]
	var accel: bool = inp["accel"]
	var brake: bool = inp["brake"]
	var jump: bool = inp["jump"]
	var dash: bool = inp["dash"]

	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))

	if on_ground:
		# steering (right = +X => yaw decreases)
		var turn_scale: float = clamp(speed / 12.0, 0.35, 1.0)
		yaw -= steer * course.turn_rate * turn_scale * delta
		lean = lerp(lean, -steer * 0.34 * clamp(speed / 18.0, 0.3, 1.0), clamp(delta * 8.0, 0.0, 1.0))
		fwd = Vector3(-sin(yaw), 0.0, -cos(yaw))

		var n := course.normal_at(pos.x, pos.z)
		var gv := Vector3(0.0, -GRAV, 0.0)
		var tang := gv - n * gv.dot(n)
		var along := tang.dot(fwd)
		var acc := along
		if accel:
			acc += 2.1
		acc -= course.drag_c * speed * speed
		acc -= 0.25
		if brake:
			acc -= 9.5 + speed * 0.12
		# dash boost
		if dash and dash_cd <= 0.0:
			dash_t = 1.5
			dash_cd = 4.0
			dash_started.emit()
		if dash_t > 0.0:
			dash_t -= delta
			acc += 7.0 if sport == "ski" else 6.4
		speed += acc * delta
		if brake and speed < 2.0:
			speed = 2.0 * max(0.0, 1.0 - delta * 4.0)
		speed = clamp(speed, 0.0, course.max_speed + (5.0 if dash_t > 0.0 else 0.0))

		var grad := course.gradient(pos.x, pos.z)
		var nx := pos.x + fwd.x * speed * delta
		var nz := pos.z + fwd.z * speed * delta
		# keep inside corridor bounds and past the start line
		var ns := -nz
		if ns < 1.0:
			ns = 1.0
			nz = -ns
			nx = course.center_x(ns) + course.lateral(pos.x, pos.z) * 0.9
			speed *= 0.92
		var nu := nx - course.center_x(ns)
		if abs(nu) > 96.0:
			nu = sign(nu) * 96.0
			nx = course.center_x(ns) + nu
			speed *= 0.85
		var new_g := course.ground_height(nx, nz)
		var dy := new_g - pos.y
		var expected: float = (grad.x * fwd.x + grad.y * fwd.z) * speed * delta

		# update respawn point when cruising on normal ground
		safe_timer += delta
		if safe_timer > 0.35 and speed > 4.0 and dy > expected - 0.05:
			safe_timer = 0.0
			respawn_pos = Vector3(pos.x, pos.y + 0.05, pos.z)
			respawn_yaw = yaw

		if jump:
			vy = (8.4 if sport == "ski" else 7.9) + max(0.0, climb_rate) * 0.35
			on_ground = false
			air_time = 0.0
			_begin_air()
			pos.x = nx
			pos.z = nz
			jumped.emit()
		elif speed > 6.0 and dy < expected - 0.28:
			# ground fell away faster than the slope we were riding (ramp lip / crest)
			vy = clamp(climb_rate, 0.0, 15.0) * 0.96
			if vy < 1.0:
				vy = 1.0
			on_ground = false
			air_time = 0.0
			_begin_air()
			pos.x = nx
			pos.z = nz
			pos.y += vy * delta
			jumped.emit()
		else:
			climb_rate = lerp(climb_rate, dy / max(delta, 0.0001), 0.45)
			pos.x = nx
			pos.z = nz
			pos.y = new_g
		# ground chain timer
		_tick_chain(delta)
	else:
		# ---- airborne ----
		air_time += delta
		vy -= GRAV * delta
		var hspeed := speed
		pos.x += fwd.x * hspeed * delta
		pos.z += fwd.z * hspeed * delta
		pos.y += vy * delta
		var ns2 := -pos.z
		var nu2 := pos.x - course.center_x(ns2)
		if abs(nu2) > 98.0:
			nu2 = sign(nu2) * 98.0
			pos.x = course.center_x(ns2) + nu2
			speed *= 0.9

		# spin
		if abs(steer) > 0.1:
			var dyaw: float = -steer * SPIN_RATE * delta
			yaw += dyaw
			spin_total += abs(rad_to_deg(dyaw))
			_award_spins()
		# backflip (hold brake/S)
		if brake:
			flip_acc += FLIP_RATE * delta
			flip_units += 1
			_award_flips()
		# grab (hold accel/W)
		if accel and not grab_done:
			grab_time += delta
			if grab_time >= 0.42:
				grab_done = true
				_add_trick("抓板动作" if sport == "ski" else "抓把飞跃", 260.0)
		# landing
		var g := course.ground_height(pos.x, pos.z)
		if pos.y <= g + FLOOR_EPS:
			pos.y = g
			var rem: float = fposmod(flip_acc, 360.0)
			var err: float = min(rem, 360.0 - rem)
			var bad_flip: bool = air_time > 0.22 and err > 70.0
			if bad_flip:
				_do_crash()
			else:
				on_ground = true
				vy = 0.0
				climb_rate = 0.0
				speed *= 0.96
				if dash_t > 0.0:
					dash_t = 0.0
				_land_clean()
				flip_acc = 0.0
				spin_total = 0.0
				spin_units = 0
				flip_units = 0
				air_time = 0.0
				grab_time = 0.0
				grab_done = false
		# rotating visual while in air
		lean = lerp(lean, 0.0, clamp(delta * 6.0, 0.0, 1.0))


func _begin_air() -> void:
	spin_total = 0.0
	spin_units = 0
	flip_acc = 0.0
	flip_units = 0
	pending_flip_units = 0
	grab_time = 0.0
	grab_done = false


func _award_spins() -> void:
	while spin_units < int(spin_total / 360.0):
		spin_units += 1
		_add_trick("转体 %d°" % (spin_units * 360), 420.0)


func _award_flips() -> void:
	# flip_units is just a dirty counter; real award uses flip_acc
	while pending_flip_units < int(flip_acc / 360.0):
		pending_flip_units += 1
		_add_trick("后空翻 %d°" % (pending_flip_units * 360), 560.0)


var pending_flip_units := 0


func _add_trick(tname: String, base_pts: float) -> void:
	var pts: int = int(round(base_pts * pending_mult))
	pending_pts += pts
	pending_names.append(tname)
	trick_made.emit(tname, pts, pending_mult)
	pending_mult += 1


func _tick_chain(delta: float) -> void:
	if chain_timer > 0.0:
		chain_timer -= delta
		if chain_timer <= 0.0 and combo_chain != 1:
			combo_chain = 1
			combo_changed.emit(combo_chain)


func _land_clean() -> void:
	pending_flip_units = 0
	if pending_pts > 0:
		if chain_timer > 0.0:
			combo_chain = min(combo_chain + 1, 6)
		else:
			combo_chain = 1
		var total: int = pending_pts * combo_chain
		var names := pending_names
		landed.emit(total, combo_chain, names)
		combo_changed.emit(combo_chain)
		chain_timer = 3.4
		pending_pts = 0
		pending_names = PackedStringArray()
		pending_mult = 1
		pending_flip_units = 0


func _do_crash() -> void:
	crash_timer = 0.95
	crash_spin = 0.0
	respawns += 1
	pending_pts = 0
	pending_names = PackedStringArray()
	pending_mult = 1
	pending_flip_units = 0
	flip_acc = 0.0
	grab_time = 0.0
	grab_done = false
	combo_chain = 1
	chain_timer = 0.0
	on_ground = false
	crashed.emit()


func _respawn() -> void:
	pos = respawn_pos
	if sport != "wingsuit":
		var g := course.ground_height(pos.x, pos.z)
		pos.y = g + 0.05
		on_ground = true
		speed = 9.0
		vy = 0.0
		climb_rate = 0.0
	else:
		on_ground = false
		speed = 27.0
		pitch = -0.05
		bank = 0.0
	yaw = respawn_yaw
	invuln = 1.1
	air_time = 0.0
	flip_acc = 0.0
	grab_time = 0.0
	grab_done = false
	roll_t = -1.0
	respawned.emit()


# ---------------------------------------------------------------------------
# Wingsuit physics
# ---------------------------------------------------------------------------
func _physics_wingsuit(delta: float) -> void:
	var inp := _input_vec()
	var steer: float = inp["steer"]
	var accel: bool = inp["accel"]
	var brake: bool = inp["brake"]
	var dash: bool = inp["dash"]

	# pitch: W dive, S flare
	if accel:
		pitch = lerp(pitch, -0.56, clamp(4.0 * delta, 0.0, 1.0))
	elif brake:
		pitch = lerp(pitch, 0.24, clamp(4.0 * delta, 0.0, 1.0))
	else:
		pitch = lerp(pitch, -0.11, clamp(3.0 * delta, 0.0, 1.0))

	if abs(steer) > 0.1:
		yaw -= steer * 1.08 * delta
		bank = lerp(bank, -steer * 0.72, clamp(5.0 * delta, 0.0, 1.0))
	else:
		bank = lerp(bank, 0.0, clamp(4.0 * delta, 0.0, 1.0))

	# barrel roll
	if dash and roll_cd <= 0.0 and roll_t < 0.0:
		roll_t = 0.0
		roll_cd = 1.3
		dash_started.emit()
	if roll_t >= 0.0:
		roll_t += delta / 0.62
		if roll_t >= 1.0:
			roll_t = -1.0
			_add_trick("横滚 360°", 320.0)
			settle_timer = 1.1
	var roll_ang: float = 0.0
	if roll_t >= 0.0:
		roll_ang = roll_t * TAU

	var target_speed: float = 30.0 - pitch * 27.0
	speed = lerp(speed, target_speed, clamp(2.3 * delta, 0.0, 1.0))
	var cp := cos(pitch)
	var dir := Vector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
	pos += dir * speed * delta

	var ns := -pos.z
	if abs(pos.x - course.center_x(ns)) > 108.0:
		pos.x = course.center_x(ns) + sign(pos.x - course.center_x(ns)) * 108.0
	var th := course.height(pos.x, pos.z)
	agl = pos.y - th
	if agl < best_agl:
		best_agl = agl

	# safe respawn point (high above terrain, steady flight)
	safe_timer += delta
	if safe_timer > 0.4 and agl > 9.0:
		safe_timer = 0.0
		respawn_pos = pos
		respawn_yaw = yaw

	# proximity bonus: hug the canyon
	if agl < 7.5 and agl > 1.2 and invuln <= 0.0:
		prox_t += delta
		if prox_t >= 0.5:
			prox_t -= 0.5
			prox_gain.emit(55)
	else:
		prox_t = 0.0

	# rings
	if ring_chain_t > 0.0:
		ring_chain_t -= delta
		if ring_chain_t <= 0.0:
			ring_chain = 1
	while next_ring < course.rings.size():
		var r: Dictionary = course.rings[next_ring]
		if ns < r["s"]:
			break
		var denom: float = ns - (-prev_pos.z)
		var frac: float = 0.0
		if denom > 0.0001:
			frac = clamp((r["s"] - (-prev_pos.z)) / denom, 0.0, 1.0)
		var cpx: float = lerp(prev_pos.x, pos.x, frac)
		var cpy: float = lerp(prev_pos.y, pos.y, frac)
		var rp: Vector3 = r["pos"]
		var dist: float = Vector2(cpx - rp.x, cpy - rp.y).length()
		var node: MeshInstance3D = r["node"]
		if dist <= 6.3:
			r["taken"] = true
			var pts: int = 260 * ring_chain
			ring_result.emit(pts, ring_chain, true)
			ring_chain = min(ring_chain + 1, 5)
			ring_chain_t = 6.0
			if node != null:
				node.visible = false
		else:
			ring_result.emit(0, ring_chain, false)
			if node != null and node.material_override != null:
				var mat: StandardMaterial3D = (node.material_override as StandardMaterial3D).duplicate()
				mat.albedo_color = Color(0.5, 0.45, 0.5, 0.45)
				mat.emission_enabled = false
				node.material_override = mat
		next_ring += 1

	# pending trick settle (barrel rolls)
	if pending_pts > 0:
		settle_timer -= delta
		if settle_timer <= 0.0:
			if chain_timer > 0.0:
				combo_chain = min(combo_chain + 1, 6)
			else:
				combo_chain = 1
			var total: int = pending_pts * combo_chain
			var names := pending_names
			landed.emit(total, combo_chain, names)
			combo_changed.emit(combo_chain)
			chain_timer = 3.6
			pending_pts = 0
			pending_names = PackedStringArray()
			pending_mult = 1
	_tick_chain(delta)

	# terrain impact
	if agl < 1.05:
		if invuln > 0.0:
			pos.y = th + 2.0
			agl = 2.0
		else:
			pos.y = th + 1.2
			_do_crash()
	# keep within canyon walls height
	if pos.y > course.snowline + 70.0:
		pos.y = course.snowline + 70.0
		pitch = min(pitch, 0.0)


# ---------------------------------------------------------------------------
# Visuals
# ---------------------------------------------------------------------------
func _apply_visual(delta: float) -> void:
	if tilt == null or model == null:
		return
	var k: float = clamp(delta * 10.0, 0.0, 1.0)
	if sport == "wingsuit":
		var roll_ang: float = 0.0
		if roll_t >= 0.0:
			roll_ang = roll_t * TAU
		else:
			roll_ang = crash_spin
		var rx: float = -1.18 + pitch * 0.55
		model.basis = Basis(Vector3.RIGHT, rx) * Basis(Vector3.UP, PI)
		tilt.rotation.z = lerp(tilt.rotation.z, bank + roll_ang, clamp(delta * 12.0, 0.0, 1.0))
		tilt.rotation.x = 0.0
	else:
		model.basis = Basis(Vector3.UP, PI)
		var target_flip: float = 0.0
		if crash_timer > 0.0:
			target_flip = crash_spin
		elif not on_ground:
			target_flip = deg_to_rad(flip_acc)
		flip_vis = target_flip
		tilt.rotation.x = flip_vis
		tilt.rotation.z = lean


func progress01() -> float:
	return clamp((course.s_of(pos) - Course.START_S) / (Course.LEN - Course.START_S), 0.0, 1.0)


func speed_kmh() -> float:
	return speed * 3.6


func dash_ratio() -> float:
	return 1.0 - clamp(dash_cd / 4.0, 0.0, 1.0)


func current_flip_deg() -> float:
	return flip_acc