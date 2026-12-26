extends Node3D
## Ridge Rush (峰境狂飙) — main glue: menu showcase, world building, race flow, scoring, stars, camera, audio.

const SAVE_PATH := "user://ridge_save.cfg"
const SPORTS := ["ski", "bike", "wingsuit"]
const SPORT_NAMES := {"ski": "高山滑雪", "bike": "速降单车", "wingsuit": "翼装飞行"}
const SPORT_ACCENT := {
	"ski": Color("35d6ff"),
	"bike": Color("ff7a1a"),
	"wingsuit": Color("ff3e8a"),
}
const SfxNames := ["click", "whoosh", "land", "trick", "combo", "star", "crash", "ring", "dash", "beep", "go", "finish"]
const BGM_FILES := {"menu": "menu", "ski": "ride", "bike": "ride", "wingsuit": "air"}

var ui: GameUI
var world: Node3D
var course: Course
var rider: Rider
var cam: Camera3D
var sun: DirectionalLight3D

var state := "menu"          # menu / play / results
var phase := "countdown"     # countdown / run
var cur_sport := "ski"
var selected_sport := "ski"
var race_time := 0.0
var countdown_t := 0.0
var countdown_step := -1

# scoring
var score := 0
var trick_pts := 0
var ring_pts := 0
var prox_pts := 0
var time_bonus := 0
var finish_bonus := 0
var cur_stars := 0
var _last_star_count := 0
var _next_gate_idx := 0
var gate_ratios: Array = []

# camera
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _shake_t := 0.0
var _menu_t := 0.0
var _menu_cam_base := Vector3.ZERO
var _menu_cam_target := Vector3.ZERO
var _orbit_center := Vector3.ZERO
var _result_orbit_t := 0.0

# fx
var _spray: CPUParticles3D
var _confetti: CPUParticles3D

# audio
var _bgm: AudioStreamPlayer
var _bgm_key := ""
var _sfx_players: Array = []
var _sfx_streams := {}
var _streams_cache := {}

# progress
var progress := {}


func _ready() -> void:
	_setup_input()
	_load_progress()
	_setup_audio()
	ui = GameUI.new()
	ui.name = "UI"
	add_child(ui)
	ui.sport_chosen.connect(_on_sport_chosen)
	ui.retry_pressed.connect(_on_retry)
	ui.menu_pressed.connect(go_menu)
	ui.ui_sound.connect(_on_ui_sound)
	selected_sport = "ski"
	ui.select_sport(selected_sport)
	_build_menu_world()
	ui.refresh_menu(progress)
	ui.show_menu()
	_play_bgm("menu")


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _setup_input() -> void:
	_bind_action("rr_left", [KEY_A, KEY_LEFT])
	_bind_action("rr_right", [KEY_D, KEY_RIGHT])
	_bind_action("rr_accel", [KEY_W, KEY_UP])
	_bind_action("rr_brake", [KEY_S, KEY_DOWN])
	_bind_action("rr_jump", [KEY_SPACE])
	_bind_action("rr_dash", [KEY_SHIFT])


func _bind_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ek := event as InputEventKey
		if not ek.pressed or ek.echo:
			return
		var k := ek.physical_keycode
		match state:
			"menu":
				if k == KEY_1 or k == KEY_KP_1:
					_on_sport_chosen("ski")
				elif k == KEY_2 or k == KEY_KP_2:
					_on_sport_chosen("bike")
				elif k == KEY_3 or k == KEY_KP_3:
					_on_sport_chosen("wingsuit")
				elif k == KEY_LEFT or k == KEY_A:
					_cycle_select(-1)
				elif k == KEY_RIGHT or k == KEY_D:
					_cycle_select(1)
				elif k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE:
					_on_sport_chosen(selected_sport)
			"play":
				if k == KEY_ESCAPE:
					go_menu()
				elif k == KEY_R and phase == "run":
					_on_retry()
			"results":
				if k == KEY_ENTER or k == KEY_KP_ENTER or k == KEY_SPACE or k == KEY_R:
					_on_retry()
				elif k == KEY_ESCAPE:
					go_menu()


func _cycle_select(dir: int) -> void:
	var i := SPORTS.find(selected_sport)
	i = (i + dir + SPORTS.size()) % SPORTS.size()
	selected_sport = SPORTS[i]
	ui.select_sport(selected_sport)
	sfx("click", 0.35, 1.25)


func _on_sport_chosen(kind: String) -> void:
	if state != "menu":
		return
	selected_sport = kind
	start_sport(kind)


func _on_retry() -> void:
	if state == "results" or state == "play":
		start_sport(cur_sport)


# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------
func _setup_audio() -> void:
	_bgm = AudioStreamPlayer.new()
	_bgm.name = "BGM"
	_bgm.volume_db = -8.0
	add_child(_bgm)
	for n in SfxNames:
		var path := "res://assets/audio/sfx_%s.wav" % n
		if ResourceLoader.exists(path):
			_sfx_streams[n] = load(path)
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx%d" % i
		add_child(p)
		_sfx_players.append(p)


func _load_bgm(key: String) -> AudioStream:
	var file: String = BGM_FILES.get(key, "menu")
	if _streams_cache.has(file):
		return _streams_cache[file]
	var path := "res://assets/audio/bgm_%s.ogg" % file
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_streams_cache[file] = s
	return s


func _play_bgm(key: String) -> void:
	if _bgm_key == key and _bgm.playing:
		return
	_bgm_key = key
	var s := _load_bgm(key)
	if s == null:
		return
	_bgm.stream = s
	_bgm.pitch_scale = 1.0
	match key:
		"menu":
			_bgm.volume_db = -7.0
		"ski":
			_bgm.volume_db = -10.0
			_bgm.pitch_scale = 1.02
		"bike":
			_bgm.volume_db = -10.0
			_bgm.pitch_scale = 1.08
		"wingsuit":
			_bgm.volume_db = -10.0
			_bgm.pitch_scale = 0.96
	_bgm.play()


func sfx(sname: String, vol: float = 0.85, pitch: float = 1.0) -> void:
	var key: String = sname.trim_prefix("sfx_")
	if not _sfx_streams.has(key):
		return
	var stream: AudioStream = _sfx_streams[key]
	var chosen: AudioStreamPlayer = null
	for p in _sfx_players:
		if not (p as AudioStreamPlayer).playing:
			chosen = p
			break
	if chosen == null:
		chosen = _sfx_players[0]
	chosen.stream = stream
	chosen.volume_db = linear_to_db(clamp(vol, 0.01, 1.0))
	chosen.pitch_scale = pitch
	chosen.play()


func _on_ui_sound(sname: String) -> void:
	match sname:
		"hover":
			sfx("click", 0.22, 1.5)
		"click":
			sfx("click", 0.55, 1.05)
		"star":
			sfx("star", 0.9, 1.0)
		"crash":
			sfx("crash", 0.45, 0.9)


# ---------------------------------------------------------------------------
# Progress
# ---------------------------------------------------------------------------
func _load_progress() -> void:
	progress = {}
	for k in SPORTS:
		progress[k] = {"best_score": 0, "stars": 0, "runs": 0}
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		for k in SPORTS:
			progress[k]["best_score"] = int(cf.get_value(k, "best_score", 0))
			progress[k]["stars"] = int(cf.get_value(k, "stars", 0))
			progress[k]["runs"] = int(cf.get_value(k, "runs", 0))


func _save_progress() -> void:
	var cf := ConfigFile.new()
	for k in SPORTS:
		cf.set_value(k, "best_score", int(progress[k]["best_score"]))
		cf.set_value(k, "stars", int(progress[k]["stars"]))
		cf.set_value(k, "runs", int(progress[k]["runs"]))
	cf.save(SAVE_PATH)


func _stars_for(sc: int, th: Array) -> int:
	var n := 0
	for t in th:
		if float(sc) >= float(t):
			n += 1
	return n


# ---------------------------------------------------------------------------
# World
# ---------------------------------------------------------------------------
func _clear_world() -> void:
	_spray = null
	_confetti = null
	rider = null
	cam = null
	sun = null
	if world != null:
		world.queue_free()
		world = null


func _setup_env(kind: String, showcase: bool = false) -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_curve = 0.12
	sm.ground_curve = 0.03
	sm.sun_angle_max = 26.0
	sm.sun_curve = 0.08
	match kind:
		"ski":
			sm.sky_top_color = Color("174dbb")
			sm.sky_horizon_color = Color("a5d4ff")
			sm.ground_bottom_color = Color("e6f2ff")
			sm.ground_horizon_color = Color("d5ebff")
			sun.light_color = Color("fff1d8")
			sun.light_energy = 0.88
			env.fog_light_color = Color("b9d6f7")
			env.fog_density = 0.0007
			sm.sky_energy_multiplier = 0.85
		"bike":
			sm.sky_top_color = Color("1e2f8f")
			sm.sky_horizon_color = Color("ff8a3c")
			sm.ground_bottom_color = Color("f0c488")
			sm.ground_horizon_color = Color("ffd2a0")
			sun.light_color = Color("fff0d0")
			sun.light_energy = 1.0
			env.fog_light_color = Color("ffb87a")
			env.fog_density = 0.00055
			sm.sky_energy_multiplier = 1.0
		_:
			sm.sky_top_color = Color("1d1a6e")
			sm.sky_horizon_color = Color("ff6a4d")
			sm.ground_bottom_color = Color("ffbf8c")
			sm.ground_horizon_color = Color("ffcda4")
			sun.light_color = Color("ffd0a2")
			sun.light_energy = 0.96
			env.fog_light_color = Color("ff9b7a")
			env.fog_density = 0.0008
			sm.sky_energy_multiplier = 1.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.07
	env.fog_enabled = true
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.22
	var we := WorldEnvironment.new()
	we.name = "WorldEnv"
	we.environment = env
	world.add_child(we)
	sun.rotation_degrees = Vector3(-40.0, -34.0, 0.0)
	world.add_child(sun)


func _build_world(kind: String, showcase: bool = false) -> void:
	_clear_world()
	world = Node3D.new()
	world.name = "World_" + kind
	add_child(world)
	course = Course.new(kind)
	_setup_env(kind, showcase)
	course.build_terrain(world)
	course.build_trail(world)
	course.build_props(world)
	gate_ratios.clear()
	for gs in course.gate_s:
		gate_ratios.append(clamp((gs - Course.START_S) / (Course.LEN - Course.START_S), 0.0, 1.0))


func _build_menu_world() -> void:
	state = "menu"
	_build_world("ski", true)
	# hero skier + bike companion posing on the piste
	var hs := 25.0
	var hx: float = course.center_x(hs) + 1.8
	var hero_y: float = course.ground_height(hx, -hs)
	var hero := Course.spawn_model(world, "rider_ski", Vector3(hx, hero_y, -hs), course.yaw_at(hs) + PI, 1.0)
	if hero != null:
		hero.name = "HeroSkier"
	var bs := 35.0
	var bx: float = course.center_x(bs) - 3.4
	var bike := Course.spawn_model(world, "rider_bike", Vector3(bx, course.ground_height(bx, -bs), -bs), course.yaw_at(bs) + PI + 0.5, 1.0)
	if bike != null:
		bike.name = "HeroBiker"
	# purple wingsuit hero on a rock? keep simple: balloon + arch are already placed

	cam = Camera3D.new()
	cam.name = "MenuCam"
	cam.fov = 58.0
	cam.near = 0.12
	cam.far = 1500.0
	world.add_child(cam)
	cam.current = true
	var cs := 15.0
	_menu_cam_base = Vector3(course.center_x(cs) + 8.5, course.ground_height(course.center_x(cs) + 8.5, -cs) + 2.8, -cs)
	_menu_cam_target = Vector3(hx, hero_y + 1.25, -hs)
	_menu_t = 0.0
	cam.position = _menu_cam_base
	cam.look_at(_menu_cam_target, Vector3.UP)


func _update_menu_cam(delta: float) -> void:
	if cam == null or course == null:
		return
	_menu_t += delta
	var off := Vector3(sin(_menu_t * 0.11) * 2.4, sin(_menu_t * 0.19) * 0.35, cos(_menu_t * 0.09) * 1.2)
	var p := _menu_cam_base + off
	var gh: float = course.height(p.x, p.z) + 1.4
	if p.y < gh:
		p.y = gh
	cam.position = p
	cam.look_at(_menu_cam_target + Vector3(sin(_menu_t * 0.13) * 0.6, 0, 0), Vector3.UP)


# ---------------------------------------------------------------------------
# Race lifecycle
# ---------------------------------------------------------------------------
func start_sport(kind: String) -> void:
	cur_sport = kind
	state = "play"
	phase = "countdown"
	race_time = 0.0
	countdown_t = 0.0
	countdown_step = -1
	score = 0
	trick_pts = 0
	ring_pts = 0
	prox_pts = 0
	time_bonus = 0
	finish_bonus = 0
	cur_stars = 0
	_last_star_count = 0
	_next_gate_idx = 0
	_shake_t = 0.0
	_build_world(kind, false)
	cam = Camera3D.new()
	cam.name = "GameCam"
	cam.fov = 68.0
	cam.near = 0.12
	cam.far = 1500.0
	world.add_child(cam)
	cam.current = true
	rider = Rider.new()
	rider.name = "Rider"
	world.add_child(rider)
	rider.setup(course)
	rider.state = "countdown"
	rider.position = rider.pos
	rider.rotation.y = rider.yaw
	_connect_rider()
	_snap_cam()
	_attach_effects()
	ui.show_hud(kind, course.thresholds)
	_play_bgm(kind)
	ui.show_countdown("3", Color.WHITE)
	sfx("beep", 0.7, 1.0)
	countdown_step = 0


func _on_retry_or_menu_guard() -> void:
	pass


func go_menu() -> void:
	_set_release_inputs()
	_build_menu_world()
	ui.refresh_menu(progress)
	ui.show_menu()
	_play_bgm("menu")


func _set_release_inputs() -> void:
	for a in ["rr_left", "rr_right", "rr_accel", "rr_brake", "rr_jump", "rr_dash"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _connect_rider() -> void:
	rider.jumped.connect(_on_jumped)
	rider.trick_made.connect(_on_trick_made)
	rider.landed.connect(_on_landed)
	rider.crashed.connect(_on_crashed)
	rider.respawned.connect(_on_respawned)
	rider.ring_result.connect(_on_ring_result)
	rider.prox_gain.connect(_on_prox_gain)
	rider.dash_started.connect(_on_dash_started)
	rider.finished_run.connect(_on_finished_run)
	rider.combo_changed.connect(_on_combo_changed)


func _attach_effects() -> void:
	if course.sport == "wingsuit":
		return
	_spray = CPUParticles3D.new()
	_spray.name = "Spray"
	_spray.amount = 42
	_spray.lifetime = 0.55
	_spray.local_coords = false
	_spray.emitting = false
	_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_spray.emission_box_extents = Vector3(0.32, 0.08, 0.35)
	_spray.direction = Vector3(0.0, 0.85, 0.65)
	_spray.spread = 26.0
	_spray.initial_velocity_min = 2.2
	_spray.initial_velocity_max = 5.5
	_spray.gravity = Vector3(0.0, -10.0, 0.0)
	_spray.scale_amount_min = 0.10
	_spray.scale_amount_max = 0.26
	_spray.color = Color(0.97, 0.98, 1.0, 0.85) if course.sport == "ski" else Color(0.86, 0.68, 0.45, 0.8)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	_spray.color_ramp = ramp
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var pm := StandardMaterial3D.new()
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.billboard_keep_scale = true
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.vertex_color_use_as_albedo = true
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(1, 1, 1, 0.9)
	qm.material = pm
	_spray.mesh = qm
	_spray.position = Vector3(0.0, 0.12, 0.55)
	rider.add_child(_spray)


func _confetti_burst(at: Vector3) -> void:
	if _confetti != null and is_instance_valid(_confetti):
		_confetti.queue_free()
	_confetti = CPUParticles3D.new()
	_confetti.name = "Confetti"
	world.add_child(_confetti)
	_confetti.position = at + Vector3(0, 3.0, 0)
	_confetti.amount = 220
	_confetti.lifetime = 3.0
	_confetti.one_shot = true
	_confetti.explosiveness = 0.92
	_confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_confetti.emission_sphere_radius = 2.4
	_confetti.direction = Vector3(0, 1, 0)
	_confetti.spread = 75.0
	_confetti.initial_velocity_min = 5.0
	_confetti.initial_velocity_max = 12.0
	_confetti.gravity = Vector3(0, -7.5, 0)
	_confetti.damping_min = 1.2
	_confetti.damping_max = 2.2
	_confetti.angular_velocity_min = -320.0
	_confetti.angular_velocity_max = 320.0
	_confetti.scale_amount_min = 0.10
	_confetti.scale_amount_max = 0.26
	var cr := Gradient.new()
	cr.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	cr.colors = PackedColorArray([Color("ffd23f"), Color("ff5a1f"), Color("35d6ff"), Color("ff3e8a"), Color("ffffff")])
	_confetti.color_initial_ramp = cr
	var cm := BoxMesh.new()
	cm.size = Vector3(0.22, 0.06, 0.14)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	cm.material = mat
	_confetti.mesh = cm
	_confetti.emitting = true


# ---------------------------------------------------------------------------
# Rider signal handlers
# ---------------------------------------------------------------------------
func _on_jumped() -> void:
	sfx("whoosh", 0.55, randf_range(0.92, 1.1))


func _on_dash_started() -> void:
	sfx("dash", 0.65, 1.0)


func _on_trick_made(tname: String, pts: int, mult: int) -> void:
	ui.popup_feed("+%d  %s  ×%d" % [pts, tname, mult], Color("ffe08a"), 30)
	sfx("trick", 0.75, 1.0 + 0.07 * float(mult - 1))


func _on_landed(pts: int, chain: int, _names: PackedStringArray) -> void:
	trick_pts += pts
	score += pts
	var col := Color("ffd76a") if chain > 1 else Color("ffffff")
	ui.popup_feed("落地 +%s%s" % [_thousands(pts), ("  连击 ×%d" % chain) if chain > 1 else ""], col, 34)
	sfx("land", 0.6, randf_range(0.95, 1.05))
	sfx("combo", 0.7, 1.0 + 0.06 * float(chain - 1))
	_check_stars()


func _on_crashed() -> void:
	ui.popup_feed("失误！连击中断", Color("ff8a7a"), 30)
	ui.flash_notice("失误！", Color("ff5a4f"), 0.75)
	sfx("crash", 0.75, 0.95)
	_shake_t = 0.55


func _on_respawned() -> void:
	ui.popup_feed("回到赛道", Color(1, 1, 1, 0.8), 24)


func _on_ring_result(pts: int, chain: int, passed: bool) -> void:
	if passed:
		ring_pts += pts
		score += pts
		ui.popup_feed("穿环 +%s%s" % [_thousands(pts), ("  ×%d" % chain) if chain > 1 else ""], Color("ff9bc0"), 32)
		sfx("ring", 0.8, 1.0 + 0.08 * float(chain - 1))
		_check_stars()
	else:
		ui.popup_feed("错过圆环…", Color(1, 1, 1, 0.6), 24)


func _on_prox_gain(pts: int) -> void:
	prox_pts += pts
	score += pts
	ui.popup_feed("贴地飞行 +%d" % pts, Color("ffd23f"), 24)
	_check_stars()


func _on_combo_changed(_chain: int) -> void:
	pass


func _check_stars() -> void:
	var n := _stars_for(score, course.thresholds)
	if n > _last_star_count:
		_last_star_count = n
		ui.popup_feed("★ 达成 %d 星评价！" % n, Color("ffd23f"), 36)
		sfx("star", 0.85, 1.0 + 0.1 * float(n - 1))


func _on_finished_run() -> void:
	if state != "play":
		return
	phase = "finished"
	var th: Array = course.thresholds
	time_bonus = int(max(0.0, course.par_time - race_time) * 55.0)
	finish_bonus = 800
	score += time_bonus + finish_bonus
	cur_stars = max(1, _stars_for(score, th))
	var entry: Dictionary = progress[cur_sport]
	var prev_best: int = int(entry["best_score"])
	var new_best := score > prev_best
	entry["runs"] = int(entry["runs"]) + 1
	if new_best:
		entry["best_score"] = score
	if cur_stars > int(entry["stars"]):
		entry["stars"] = cur_stars
	_save_progress()

	var next_hint := ""
	if cur_stars >= 3:
		next_hint = "完美三星！试试刷新更高分或挑战另外两个项目吧"
	else:
		var nxt: float = float(th[cur_stars])
		next_hint = "再得 %s 分即可获得 %d 星评价！" % [_thousands(int(nxt - score)), cur_stars + 1]

	var data := {
		"sport": cur_sport,
		"stars": cur_stars,
		"score": score,
		"best": int(entry["best_score"]),
		"new_best": new_best,
		"time": race_time,
		"par": course.par_time,
		"time_bonus": time_bonus,
		"finish_bonus": finish_bonus,
		"tricks": trick_pts,
		"rings": ring_pts,
		"prox": prox_pts,
		"thresholds": th,
		"next_hint": next_hint,
	}
	state = "results"
	_result_orbit_t = 0.0
	_orbit_center = rider.pos
	_set_release_inputs()
	_confetti_burst(rider.pos)
	sfx("finish", 0.85, 1.0)
	ui.show_results(data)


func _thousands(n: int) -> String:
	var s := str(max(n, 0))
	var out := ""
	var c := 0
	var i := s.length() - 1
	while i >= 0:
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
		i -= 1
	return out


# ---------------------------------------------------------------------------
# Camera
# ---------------------------------------------------------------------------
func _snap_cam() -> void:
	if cam == null or rider == null:
		return
	var fwd := Vector3(-sin(rider.yaw), 0.0, -cos(rider.yaw))
	var wing: bool = course.sport == "wingsuit"
	_cam_pos = rider.pos - fwd * (7.0 if wing else 6.6) + Vector3(0.0, 2.25 if wing else 2.9, 0.0)
	cam.position = _cam_pos
	_cam_look = rider.pos + fwd * (3.6 if wing else 2.0) + Vector3(0.0, 0.9 if wing else 1.3, 0.0)
	cam.look_at(_cam_look, Vector3.UP)


func _update_cam(delta: float) -> void:
	if cam == null or rider == null:
		return
	var wing: bool = course.sport == "wingsuit"
	var fwd := Vector3(-sin(rider.yaw), 0.0, -cos(rider.yaw))
	var dist: float = 7.0 if wing else 6.6
	var up: float = 2.25 if wing else 2.9
	var look_ahead: float = 3.6 if wing else 2.0
	var desired: Vector3 = rider.pos - fwd * dist + Vector3(0.0, up, 0.0)
	var gh: float = course.ground_height(desired.x, desired.z) + 1.25
	if desired.y < gh:
		desired.y = gh
	var k: float = 1.0 - exp(-delta * (4.6 if wing else 5.6))
	_cam_pos = _cam_pos.lerp(desired, k)
	var gh2: float = course.ground_height(_cam_pos.x, _cam_pos.z) + 1.05
	if _cam_pos.y < gh2:
		_cam_pos.y = gh2
	var target: Vector3 = rider.pos + fwd * look_ahead + Vector3(0.0, 1.1 if wing else 1.35, 0.0)
	_cam_look = _cam_look.lerp(target, 1.0 - exp(-delta * 7.0))
	var shake := Vector3.ZERO
	if _shake_t > 0.0:
		_shake_t -= delta
		shake = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake_t * 0.55
	cam.position = _cam_pos + shake
	cam.look_at(_cam_look + shake * 0.5, Vector3.UP)
	var fov_target: float
	if wing:
		fov_target = 72.0 + (rider.speed - 28.0) * 0.8
		if rider.roll_t >= 0.0:
			fov_target += 6.0
	else:
		fov_target = 64.0 + (rider.speed - 14.0) * 0.85
		if rider.dash_t > 0.0:
			fov_target += 8.0
	fov_target = clamp(fov_target, 58.0, 96.0)
	cam.fov = lerp(cam.fov, fov_target, clamp(delta * 4.0, 0.0, 1.0))


func _update_result_cam(delta: float) -> void:
	if cam == null or rider == null:
		return
	_result_orbit_t += delta
	var ang := _result_orbit_t * 0.35
	var rad := 8.0
	var p: Vector3 = _orbit_center + Vector3(cos(ang) * rad, 3.4, sin(ang) * rad)
	var gh: float = course.ground_height(p.x, p.z) + 1.3
	if p.y < gh:
		p.y = gh
	cam.position = cam.position.lerp(p, clamp(delta * 3.0, 0.0, 1.0))
	cam.look_at(_orbit_center + Vector3(0, 1.3, 0), Vector3.UP)


# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	match state:
		"menu":
			_update_menu_cam(delta)
		"play":
			if phase == "countdown":
				_tick_countdown(delta)
				_update_cam(delta)
			elif phase == "run":
				race_time += delta
				_update_cam(delta)
				_update_hud()
				_update_spray()
				_check_checkpoints()
		"results":
			_update_result_cam(delta)


func _tick_countdown(delta: float) -> void:
	countdown_t += delta
	if countdown_step == 0 and countdown_t >= 0.9:
		countdown_step = 1
		ui.show_countdown("2", Color.WHITE)
		sfx("beep", 0.7, 1.0)
	elif countdown_step == 1 and countdown_t >= 1.8:
		countdown_step = 2
		ui.show_countdown("1", Color.WHITE)
		sfx("beep", 0.7, 1.0)
	elif countdown_step == 2 and countdown_t >= 2.7:
		countdown_step = 3
		ui.show_countdown("GO!", SPORT_ACCENT[cur_sport])
		sfx("go", 0.8, 1.0)
		phase = "run"
		race_time = 0.0
		rider.begin_run()


func _check_checkpoints() -> void:
	if rider == null or course == null:
		return
	var s: float = course.s_of(rider.pos)
	while _next_gate_idx < course.gate_s.size() and s >= float(course.gate_s[_next_gate_idx]):
		_next_gate_idx += 1
		ui.popup_feed("✓ 通过检查点 %d / %d" % [_next_gate_idx, course.gate_s.size()], Color("8ff0ff"), 28)
		sfx("ring", 0.45, 0.85)


func _update_spray() -> void:
	if _spray == null or rider == null:
		return
	var on := rider.on_ground and rider.speed > 5.0 and rider.crash_timer <= 0.0
	_spray.emitting = on
	if on and rider.dash_t > 0.0:
		_spray.amount = 64
	else:
		_spray.amount = 42


func _update_hud() -> void:
	if rider == null or course == null:
		return
	var wing: bool = course.sport == "wingsuit"
	var combo: int = rider.combo_chain if (rider.chain_timer > 0.0 or rider.pending_pts > 0) else 1
	var dash_ratio: float = rider.dash_ratio()
	if wing:
		dash_ratio = 1.0 - clamp(rider.roll_cd / 1.3, 0.0, 1.0)
	var alt_text := ""
	if wing:
		alt_text = "离地 %d m" % int(max(0.0, rider.agl))
	ui.update_hud({
		"time": race_time,
		"score": score,
		"stars": _stars_for(score, course.thresholds),
		"combo": combo,
		"speed_kmh": rider.speed_kmh(),
		"alt_text": alt_text,
		"speed_ratio": clamp(rider.speed / (46.0 if wing else float(course.max_speed)), 0.0, 1.0),
		"progress": rider.progress01(),
		"gates": gate_ratios,
		"dash_ratio": dash_ratio,
		"dash_active": (rider.dash_t > 0.0) or (rider.roll_t >= 0.0),
		"thresholds": course.thresholds,
	})