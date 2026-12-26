class_name Course
extends RefCounted
## Analytic mountain course shared by terrain meshing, physics and scenery.
## One class, three sports: "ski" (snow piste), "bike" (downhill dirt trail), "wingsuit" (canyon glide).

const LEN := 640.0
const START_S := 6.0
const KICKER_LEN := 6.5
const KICKER_W := 5.6
const KICKER_H := 2.35

var sport := "ski"
var accent := Color("ff7a1a")
var accent2 := Color("35e0ff")
var par_time := 45.0
var thresholds: Array = [2000.0, 6000.0, 12000.0]

# terrain params
var grade := 0.30
var flat := 17.0
var amp := 66.0
var hill_pow := 1.25
var noise_amp := 9.0
var noise_freq := 0.02
var turn_rate := 1.9
var drag_c := 0.0075
var max_speed := 36.0
var trail_w := 4.4
var snowline := 60.0

var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var ramps: Array = []       # {s, u, base}
var rings: Array = []       # {pos: Vector3, s: float, node: MeshInstance3D, taken: bool}
var gate_s: Array = []
var ring_nodes: Array = []


func _init(kind: String = "ski") -> void:
	setup(kind)


func setup(kind: String) -> void:
	sport = kind
	noise.seed = 20261226 if kind != "wingsuit" else 77123
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 1.0
	noise.fractal_octaves = 3
	noise2.seed = 9911
	noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise2.frequency = 1.0
	ramps.clear()
	rings.clear()
	gate_s.clear()
	match sport:
		"ski":
			accent = Color("35d6ff")
			accent2 = Color("ff7a1a")
			par_time = 46.0
			thresholds = [2200.0, 6500.0, 13000.0]
			grade = 0.30
			flat = 17.0
			amp = 66.0
			hill_pow = 1.25
			noise_amp = 10.0
			noise_freq = 0.02
			turn_rate = 1.95
			drag_c = 0.0072
			max_speed = 37.0
			trail_w = 4.6
			for r in [[70.0, -2.5], [150.0, 2.5], [232.0, -3.0], [316.0, 2.0], [402.0, -2.5], [486.0, 2.5], [566.0, 0.0]]:
				add_ramp(r[0], r[1])
			gate_s = [120.0, 240.0, 360.0, 480.0, 600.0]
		"bike":
			accent = Color("ff7a1a")
			accent2 = Color("b6ff3b")
			par_time = 48.0
			thresholds = [2200.0, 6500.0, 13000.0]
			grade = 0.31
			flat = 6.8
			amp = 62.0
			hill_pow = 1.25
			noise_amp = 8.0
			noise_freq = 0.021
			turn_rate = 1.75
			drag_c = 0.0078
			max_speed = 36.0
			trail_w = 2.1
			for r in [[64.0, 1.5], [124.0, -1.5], [196.0, 1.8], [268.0, -1.8], [342.0, 1.2], [418.0, -1.6], [492.0, 1.5], [560.0, 0.0]]:
				add_ramp(r[0], r[1])
			gate_s = [100.0, 200.0, 300.0, 400.0, 500.0, 600.0]
		"wingsuit":
			accent = Color("ff3e8a")
			accent2 = Color("ffd23f")
			par_time = 42.0
			thresholds = [1800.0, 5200.0, 10500.0]
			grade = 0.145
			flat = 4.5
			amp = 104.0
			hill_pow = 1.12
			noise_amp = 17.0
			noise_freq = 0.017
			trail_w = 5.2
			var i := 0
			while i < 17:
				var s := 44.0 + i * 34.5
				var u := 7.5 * sin(i * 0.9)
				var alt := 16.0 + 6.5 * sin(i * 0.7 + 1.0) + (6.0 if i % 3 == 0 else 0.0)
				var rx := center_x(s) + u
				var pos := Vector3(rx, height(rx, -s) + alt, -s)
				rings.append({"pos": pos, "s": s, "taken": false, "node": null, "yaw": yaw_at(s)})
				i += 1
			gate_s = []
	# snowline for wingsuit from start elevation
	if sport == "wingsuit":
		snowline = height(center_x(0.0), 0.0) + 62.0


func add_ramp(s: float, u: float) -> void:
	var rx := center_x(s) + u
	ramps.append({"s": s, "u": u, "base": height(rx, -s)})


func center_x(s: float) -> float:
	if sport == "wingsuit":
		return 22.0 * sin(s * 0.0100) + 9.0 * sin(s * 0.025 + 1.5)
	return 26.0 * sin(s * 0.0105) + 11.0 * sin(s * 0.029 + 1.7)


func center_dx(s: float) -> float:
	if sport == "wingsuit":
		return 22.0 * 0.0100 * cos(s * 0.0100) + 9.0 * 0.025 * cos(s * 0.025 + 1.5)
	return 26.0 * 0.0105 * cos(s * 0.0105) + 11.0 * 0.029 * cos(s * 0.029 + 1.7)


func yaw_at(s: float) -> float:
	return atan2(-center_dx(s), 1.0)


func s_of(pos: Vector3) -> float:
	return -pos.z


func lateral(x: float, z: float) -> float:
	return x - center_x(-z)


func height(x: float, z: float) -> float:
	var s := -z
	var u := x - center_x(s)
	var h := -s * grade
	var t: float = max(0.0, abs(u) - flat)
	var hill: float = amp * pow(t / 108.0, hill_pow)
	if hill > 150.0:
		hill = 150.0
	var nf: float = clamp((abs(u) - flat * 0.55) / (flat * 1.65), 0.0, 1.0)
	var n: float = noise.get_noise_2d(x * noise_freq, z * noise_freq) * noise_amp
	n += noise2.get_noise_2d(x * noise_freq * 2.6, z * noise_freq * 2.6) * noise_amp * 0.32
	h += hill + n * nf
	if sport == "bike" and abs(u) < flat:
		h += 0.55 * sin(s * 0.11) * (1.0 - abs(u) / flat * 0.5)
	if sport == "ski" and abs(u) < flat + 8.0:
		var dune: float = noise.get_noise_2d(x * 0.11 + 31.0, z * 0.11 - 17.0)
		var fade: float = clamp(1.0 - (abs(u) - flat * 0.55) / (flat * 0.9), 0.25, 1.0)
		h += dune * 0.95 * fade
	return h


func ramp_height(x: float, z: float) -> float:
	var s := -z
	var u := x - center_x(s)
	var best := -1e9
	for r in ramps:
		var ds: float = s - r["s"]
		if ds < 0.0 or ds > KICKER_LEN:
			continue
		var du: float = abs(u - r["u"])
		if du > KICKER_W * 0.5:
			continue
		var t: float = ds / KICKER_LEN
		var y: float = r["base"] + KICKER_H * pow(t, 1.65)
		if y > best:
			best = y
	return best


func ground_height(x: float, z: float) -> float:
	var h := height(x, z)
	if ramps.size() > 0:
		var r := ramp_height(x, z)
		if r > h:
			h = r
	return h


func gradient(x: float, z: float) -> Vector2:
	var e := 0.55
	var hx: float = (ground_height(x + e, z) - ground_height(x - e, z)) / (2.0 * e)
	var hz: float = (ground_height(x, z + e) - ground_height(x, z - e)) / (2.0 * e)
	return Vector2(hx, hz)


func normal_at(x: float, z: float) -> Vector3:
	var g := gradient(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()


func start_pos() -> Vector3:
	var s := START_S
	var x := center_x(s)
	if sport == "wingsuit":
		return Vector3(x, height(x, -s) + 27.0, -s)
	return Vector3(x, ground_height(x, -s) + 0.05, -s)


func start_yaw() -> float:
	return yaw_at(START_S)


# ---------------------------------------------------------------------------
# Terrain + trail mesh
# ---------------------------------------------------------------------------
func build_terrain(parent: Node3D) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s_min := -44.0
	var s_max := LEN + 96.0
	var u_min := -118.0
	var u_max := 118.0
	var ds := 4.0
	var du := 4.0
	var rows := int((s_max - s_min) / ds) + 1
	var cols := int((u_max - u_min) / du) + 1
	for i in rows:
		var s := s_min + i * ds
		var cxs := center_x(s)
		for j in cols:
			var u := u_min + j * du
			var x := cxs + u
			var z := -s
			var y := height(x, z)
			var g := Vector2((height(x + 0.8, z) - height(x - 0.8, z)) / 1.6, (height(x, z + 0.8) - height(x, z - 0.8)) / 1.6)
			var n := Vector3(-g.x, 1.0, -g.y).normalized()
			st.set_color(terrain_color(x, z, s, u, y, n.y))
			st.set_normal(n)
			st.add_vertex(Vector3(x, y, z))
	for i in rows - 1:
		for j in cols - 1:
			var a := i * cols + j
			var b := a + 1
			var c := a + cols
			var d := c + 1
			st.add_index(a)
			st.add_index(c)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c)
			st.add_index(d)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.94
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _snow_caps(st: SurfaceTool, center: Vector3, b: Basis, scale: float) -> void:
	pass


func terrain_color(x: float, z: float, s: float, u: float, y: float, ny: float) -> Color:
	var n1 := noise.get_noise_2d(x * 0.055 + 11.0, z * 0.055 - 4.0)
	match sport:
		"ski":
			var snow_hi := Color("cbdaf2")
			var snow_sh := Color("8aa7d6")
			var c: Color = snow_sh.lerp(snow_hi, clamp(0.58 + n1 * 0.45 + (1.0 - ny) * 0.25, 0.0, 1.0))
			if abs(u) < flat * 0.78:
				c = c.lerp(Color("d9e5f7"), 0.30)
				# subtle corduroy grooming ridges
				c = c.darkened(0.035 * (0.5 + 0.5 * sin(u * 3.4)))
			if ny < 0.80:
				var rk: float = clamp((0.80 - ny) / 0.24, 0.0, 1.0)
				var rock := Color("7e8aab").lerp(Color("525d7e"), clamp(0.5 + n1 * 0.8, 0.0, 1.0))
				c = c.lerp(rock, rk)
			return c
		"bike":
			var ga := Color("5f8f52")
			var gb := Color("3a6e4a")
			var c: Color = ga.lerp(gb, clamp(0.5 + n1 * 0.9, 0.0, 1.0))
			var n2 := noise2.get_noise_2d(x * 0.028, z * 0.028 + 20.0)
			if n2 > 0.20:
				c = c.lerp(Color("d29a5c"), clamp((n2 - 0.20) * 2.4, 0.0, 0.80))
			if ny < 0.83:
				var rk: float = clamp((0.83 - ny) / 0.24, 0.0, 1.0)
				c = c.lerp(Color("6f7562").lerp(Color("4a4f43"), clamp(0.5 + n1 * 0.7, 0.0, 1.0)), rk)
			if abs(u) < flat * 0.72 and ny > 0.72:
				c = Color("9a5f2f").lerp(Color("b76f38"), clamp(0.5 + n1 * 0.6, 0.0, 1.0))
			return c
		"wingsuit":
			var band: float = 0.5 + 0.5 * sin(y * 0.40 + n1 * 2.4)
			var c: Color = Color("9a5a40").lerp(Color("c68f62"), band)
			var n2 := noise2.get_noise_2d(x * 0.024, z * 0.024 + 5.0)
			c = c.lerp(Color("54342a"), clamp(0.30 + n2, 0.0, 1.0) * 0.40)
			if ny < 0.74:
				c = c.lerp(Color("54342a"), clamp((0.74 - ny) / 0.22, 0.0, 1.0) * 0.50)
			if y > snowline:
				c = c.lerp(Color("e8effc"), clamp((y - snowline) / 24.0, 0.0, 1.0))
			elif ny > 0.88 and abs(u) > flat + 14.0:
				c = c.lerp(Color("4f7d40"), clamp(0.35 + n1 * 0.3, 0.0, 0.6))
			if abs(u) < flat + 2.4 and y < height(center_x(s), -s) + 2.2:
				c = Color("b8844e")
			return c
	return Color.WHITE


func build_trail(parent: Node3D) -> MeshInstance3D:
	# ribbon along the centre line: snow piste / dirt trail / canyon river
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2.5
	var s0 := -30.0
	var s1 := LEN + 60.0
	var cols := 5
	var half := trail_w
	var rows := int((s1 - s0) / step) + 1
	for i in rows:
		var s := s0 + i * step
		var cx := center_x(s)
		# perpendicular to course tangent (x,z): tangent = (dcx, -1)/len; perp = (1, dcx)
		var dx := center_dx(s)
		var inv := 1.0 / sqrt(1.0 + dx * dx)
		var px := 1.0 * inv
		var pz := dx * inv
		for j in cols:
			var t := -1.0 + 2.0 * float(j) / float(cols - 1)
			var x := cx + px * half * t
			var z := -s + pz * half * t
			var y := height(x, z) + (0.11 if sport != "wingsuit" else 0.32)
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, y, z))
	for i in rows - 1:
		for j in cols - 1:
			var a := i * cols + j
			var b := a + 1
			var c := a + cols
			var d := c + 1
			st.add_index(a)
			st.add_index(c)
			st.add_index(b)
			st.add_index(b)
			st.add_index(c)
			st.add_index(d)
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	match sport:
		"ski":
			mat.albedo_color = Color("d6e3f6")
			mat.roughness = 0.55
		"bike":
			mat.albedo_color = Color("a96b38")
			mat.roughness = 0.9
		"wingsuit":
			mat.albedo_color = Color("35aad0")
			mat.roughness = 0.12
			mat.metallic = 0.15
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED if sport != "wingsuit" else BaseMaterial3D.SPECULAR_SCHLICK_GGX
	var mi := MeshInstance3D.new()
	mi.name = "Trail"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------
static func first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh
	for c in node.get_children():
		var m := first_mesh(c)
		if m != null:
			return m
	return null


static func load_mesh(model_name: String) -> Mesh:
	var ps: PackedScene = load("res://assets/models/%s.glb" % model_name)
	if ps == null:
		return null
	var inst := ps.instantiate()
	var mesh := first_mesh(inst)
	inst.free()
	return mesh


static func spawn_model(parent: Node, model_name: String, pos: Vector3, rot_y: float = 0.0, scl: float = 1.0) -> Node3D:
	var ps: PackedScene = load("res://assets/models/%s.glb" % model_name)
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate()
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = Vector3.ONE * scl
	parent.add_child(inst)
	return inst


func build_props(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242 if sport != "wingsuit" else 909090
	var props := Node3D.new()
	props.name = "Props"
	parent.add_child(props)

	# ---- pines (multimesh) ----
	var pine_name := "pine_snow" if sport == "ski" else "pine"
	var pine_mesh := load_mesh(pine_name)
	if pine_mesh != null:
		var want: int = 260 if sport == "ski" else (300 if sport == "bike" else 200)
		var placed: Array = []
		var tries := 0
		while placed.size() < want and tries < want * 12:
			tries += 1
			var s := rng.randf_range(-30.0, LEN + 80.0)
			var side := 1.0 if rng.randf() > 0.5 else -1.0
			var off := rng.randf_range(flat + 6.0, 96.0)
			var u := side * off
			var x := center_x(s) + u
			var z := -s
			if sport == "bike" and abs(u) < flat + 4.5:
				continue
			var g := Vector2((height(x + 0.8, z) - height(x - 0.8, z)) / 1.6, (height(x, z + 0.8) - height(x, z - 0.8)) / 1.6)
			var n := Vector3(-g.x, 1.0, -g.y).normalized()
			if n.y < 0.70:
				continue
			if sport == "wingsuit":
				var hc := height(center_x(s), -s)
				if height(x, z) > hc + 26.0:
					continue  # keep giant canyon walls bare
			placed.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.85, 1.9)), Vector3(x, height(x, z) - 0.18, z)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = pine_mesh
		mm.instance_count = placed.size()
		for k in placed.size():
			mm.set_instance_transform(k, placed[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Pines"
		mmi.multimesh = mm
		props.add_child(mmi)

	# ---- route flags (multimesh) ----
	if sport != "wingsuit":
		var flag_mesh := load_mesh("flag")
		if flag_mesh != null:
			var xf: Array = []
			var sf := 26.0
			while sf < LEN + 20.0:
				for side in [-1.0, 1.0]:
					var cx := center_x(sf)
					var dx := center_dx(sf)
					var inv := 1.0 / sqrt(1.0 + dx * dx)
					var off: float = (trail_w + 2.2) * side
					var fx := cx + inv * off
					var fz := -sf + dx * inv * off
					xf.append(Transform3D(Basis(Vector3.UP, yaw_at(sf) + (0.0 if side < 0.0 else PI) * 0.0).scaled(Vector3.ONE * 1.05), Vector3(fx, height(fx, fz) - 0.1, fz)))
				sf += 22.0
			var mmf := MultiMesh.new()
			mmf.transform_format = MultiMesh.TRANSFORM_3D
			mmf.mesh = flag_mesh
			mmf.instance_count = xf.size()
			for k in xf.size():
				mmf.set_instance_transform(k, xf[k])
			var mmfi := MultiMeshInstance3D.new()
			mmfi.name = "Flags"
			mmfi.multimesh = mmf
			props.add_child(mmfi)

	# ---- kickers (ski / bike) ----
	for i in ramps.size():
		var r: Dictionary = ramps[i]
		var rx: float = center_x(r["s"]) + r["u"]
		var rz: float = -r["s"] - KICKER_LEN * 0.5
		# model lip at -Z after rotation? blender lip -Y -> godot +Z, rotate PI so lip faces travel (-Z)
		spawn_model(props, "kicker", Vector3(rx, r["base"] - 0.02, rz), yaw_at(r["s"]) + PI, 1.0)

	# ---- checkpoint arches ----
	var arch_s: Array = gate_s.duplicate()
	arch_s.push_front(START_S - 1.5)
	if sport == "wingsuit":
		spawn_model(props, "gate_arch", Vector3(center_x(LEN - 6.0), height(center_x(LEN - 6.0), -(LEN - 6.0)) + 13.5, -(LEN - 6.0)), yaw_at(LEN - 6.0), 1.25)
	else:
		for gs in arch_s:
			var sc: float = 1.16 if gs > LEN - 2.0 else 1.0
			var gy: float = height(center_x(gs), -gs) - 0.35
			spawn_model(props, "gate_arch", Vector3(center_x(gs), gy, -gs), yaw_at(gs), sc)

	# ---- hot-air balloons ----
	var balloon_s := [72.0, 164.0, 258.0, 352.0, 448.0, 548.0]
	for i in balloon_s.size():
		var bs: float = balloon_s[i]
		var side := 1.0 if i % 2 == 0 else -1.0
		var bu: float = side * rng.randf_range(44.0, 72.0)
		var bx: float = center_x(bs) + bu
		var by: float = height(bx, -bs) + (52.0 if sport != "wingsuit" else 40.0) + rng.randf_range(0.0, 26.0)
		spawn_model(props, "balloon", Vector3(bx, by, -bs), rng.randf_range(0.0, TAU), rng.randf_range(0.8, 1.35))

	# ---- wingsuit rings ----
	if sport == "wingsuit":
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 5.7
		ring_mesh.outer_radius = 6.6
		ring_mesh.rings = 40
		ring_mesh.ring_segments = 14
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = accent
		ring_mat.roughness = 0.35
		ring_mat.emission_enabled = true
		ring_mat.emission = accent
		ring_mat.emission_energy_multiplier = 1.1
		for i in rings.size():
			var r: Dictionary = rings[i]
			var mi := MeshInstance3D.new()
			mi.name = "Ring%d" % i
			mi.mesh = ring_mesh
			mi.material_override = ring_mat
			mi.position = r["pos"]
			mi.rotation = Vector3(PI * 0.5, r["yaw"], 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			props.add_child(mi)
			r["node"] = mi
			ring_nodes.append(mi)

	# ---- clouds ----
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 1.4
	cloud_mesh.radial_segments = 16
	cloud_mesh.rings = 8
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(0.96, 0.97, 1.0)
	cloud_mat.roughness = 1.0
	cloud_mat.metallic = 0.0
	cloud_mat.emission_enabled = true
	cloud_mat.emission = Color(0.9, 0.93, 1.0)
	cloud_mat.emission_energy_multiplier = 0.06
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var clouds := MultiMesh.new()
	clouds.transform_format = MultiMesh.TRANSFORM_3D
	clouds.mesh = cloud_mesh
	clouds.instance_count = 16
	for i in 16:
		var cs := rng.randf_range(-80.0, LEN + 140.0)
		var cside := -1.0 if rng.randf() > 0.5 else 1.0
		var cu := cside * rng.randf_range(55.0, 190.0)
		var cx2 := center_x(clamp(cs, 0.0, LEN)) + cu
		var cy := height(center_x(clamp(cs, 0.0, LEN)), -clamp(cs, 0.0, LEN)) + (95.0 if sport == "wingsuit" else 85.0) + rng.randf_range(0.0, 40.0)
		var sc := Vector3(rng.randf_range(26.0, 46.0), rng.randf_range(6.0, 10.0), rng.randf_range(18.0, 30.0))
		clouds.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(sc), Vector3(cx2, cy, -cs)))
	var cmmi := MultiMeshInstance3D.new()
	cmmi.name = "Clouds"
	cmmi.multimesh = clouds
	cmmi.material_override = cloud_mat
	cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(cmmi)