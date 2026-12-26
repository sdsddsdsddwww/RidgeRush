class_name GameUI
extends CanvasLayer
## Menu (live 3D showcase cards), HUD, trick feed, results — all built in code with a glassy sporty look.

signal sport_chosen(kind: String)
signal retry_pressed
signal menu_pressed
signal ui_sound(name: String)

const SPORTS := ["ski", "bike", "wingsuit"]
const SPORT_NAMES := {"ski": "高山滑雪", "bike": "速降单车", "wingsuit": "翼装飞行"}
const SPORT_SUBS := {
	"ski": "雪道疾驰 · 转体 / 后空翻 / 抓板",
	"bike": "林间飞包 · 转体 / 后空翻 / 抓把",
	"wingsuit": "峡谷穿梭 · 穿环 / 横滚 / 贴地飞行",
}
const SPORT_COLORS := {
	"ski": Color("35d6ff"),
	"bike": Color("ff7a1a"),
	"wingsuit": Color("ff3e8a"),
}
const SPORT_KEYS := {"ski": "1", "bike": "2", "wingsuit": "3"}
## GamRef-style design tokens: one palette / radius / spacing scale across menu, HUD and settlement.
const TOKENS := {
	"surface": Color("0b1124"),
	"surface_hi": Color("141d38"),
	"text": Color("fff7ea"),
	"text_dim": Color(1, 1, 1, 0.72),
	"gold": Color("ffd23f"),
	"radius": 22,
	"margin": 34,
}
const DEFAULT_THRESHOLDS := {
	"ski": [2200.0, 6500.0, 13000.0],
	"bike": [2200.0, 6500.0, 13000.0],
	"wingsuit": [1800.0, 5200.0, 10500.0],
}

var _font: FontFile
var _num_font: FontFile
var root: Control

# menu
var menu: Control
var cards := {}
var card_vps := {}
var card_bests := {}
var menu_total_label: Label
var menu_hint: Label

# hud
var hud: Control
var hud_sport_label: Label
var hud_timer: Label
var hud_score: Label
var hud_score_shown := 0.0
var hud_score_target := 0.0
var hud_stars: StarRow
var hud_combo: Label
var hud_speed: Label
var hud_speed_unit: Label
var hud_speed_bar: ProgressBar
var hud_alt: Label
var hud_feed: VBoxContainer
var hud_progress: ProgressTrack
var hud_center: Label
var hud_dash_bar: ProgressBar
var hud_dash_label: Label
var hud_keys: Label
var hud_star_track: StarTrack
var hud_next_star: Label
var _hud_time := 0.0
var _center_tween: Tween

# results
var results: Control
var results_sport: Label
var results_stars: StarRow
var results_score: Label
var results_breakdown: VBoxContainer
var results_hint: Label
var results_badge: Label
var results_panel: PanelContainer
var results_header: Label
var results_star_track: StarTrack
var results_next_star: Label
var b_retry: Button
var b_menu: Button

var shown_sound_cb: Callable


func _ready() -> void:
	layer = 10
	_font = load("res://assets/fonts/ZCOOLKuaiLe-Regular.ttf")
	_num_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	if _num_font != null and _font != null:
		var fb: Array[Font] = [_font]
		_num_font.fallbacks = fb
	root = Control.new()
	root.name = "UIRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = _num_font if _num_font != null else _font
	th.default_font_size = 22
	root.theme = th
	add_child(root)
	_build_menu()
	_build_hud()
	_build_results()
	show_menu()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _lbl(text: String, fsize: int, col: Color = Color.WHITE, shadow: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _num_font if _num_font != null else _font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("shadow_offset_x", 3)
		l.add_theme_constant_override("shadow_offset_y", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _glass(accent: Color, radius: int = 22, bg_alpha: float = 0.62, border_alpha: float = 0.34, margin_h: int = 26, margin_v: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var surf: Color = TOKENS["surface"]
	sb.bg_color = Color(surf.r, surf.g, surf.b, bg_alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(accent.r, accent.g, accent.b, border_alpha)
	sb.set_border_width_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.32)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0, 6)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	return sb


func _card_style(accent: Color, selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.075, 0.18, 0.88) if not selected else Color(0.075, 0.10, 0.23, 0.92)
	sb.set_corner_radius_all(26)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.45 if not selected else 1.0)
	sb.set_border_width_all(2 if not selected else 4)
	sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.18 if not selected else 0.45)
	sb.shadow_size = 16 if not selected else 28
	sb.shadow_offset = Vector2(0, 8)
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


func _grad_tex(c0: Color, c1: Color, horizontal: bool = true, mid: Color = Color(0, 0, 0, 0)) -> GradientTexture2D:
	var g := Gradient.new()
	if mid.a > 0.0 or mid.r > 0.0 or mid.g > 0.0 or mid.b > 0.0:
		g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		g.colors = PackedColorArray([c0, mid, c1])
	else:
		g.offsets = PackedFloat32Array([0.0, 1.0])
		g.colors = PackedColorArray([c0, c1])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 4
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	return gt


func _full_rect(c: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.offset_left = 0
	c.offset_top = 0
	c.offset_right = 0
	c.offset_bottom = 0


func _make_button(text: String, accent: Color, primary: bool, min_size: Vector2 = Vector2(280, 64)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 28)
	var n := StyleBoxFlat.new()
	n.set_corner_radius_all(18)
	n.content_margin_left = 26
	n.content_margin_right = 26
	n.content_margin_top = 8
	n.content_margin_bottom = 10
	if primary:
		n.bg_color = accent
		n.shadow_color = Color(accent.r, accent.g, accent.b, 0.45)
		n.shadow_size = 16
		n.shadow_offset = Vector2(0, 6)
	else:
		n.bg_color = Color(1, 1, 1, 0.08)
		n.border_color = Color(1, 1, 1, 0.32)
		n.set_border_width_all(2)
	var h: StyleBoxFlat = n.duplicate()
	if primary:
		h.bg_color = accent.lightened(0.18)
	else:
		h.bg_color = Color(1, 1, 1, 0.18)
	var p: StyleBoxFlat = n.duplicate()
	p.bg_color = accent.darkened(0.18) if primary else Color(1, 1, 1, 0.26)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var fcol := Color("0c1226") if primary else Color.WHITE
	b.add_theme_color_override("font_color", fcol)
	b.add_theme_color_override("font_hover_color", fcol)
	b.add_theme_color_override("font_pressed_color", fcol)
	b.mouse_entered.connect(func() -> void: ui_sound.emit("hover"))
	return b


func _make_stars(px: float, filled: int = 0) -> StarRow:
	var s := StarRow.new()
	s.star_size = px
	s.max_stars = 3
	s.filled = filled
	s.custom_minimum_size = Vector2(px * 1.28 * 3.0, px * 1.25)
	return s


# ---------------------------------------------------------------------------
# MENU
# ---------------------------------------------------------------------------
func _build_menu() -> void:
	menu = Control.new()
	menu.name = "Menu"
	_full_rect(menu)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu)

	# left shade
	var shade := TextureRect.new()
	shade.texture = _grad_tex(Color(0.02, 0.035, 0.10, 0.90), Color(0.02, 0.035, 0.10, 0.05))
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(shade)
	menu.add_child(shade)

	# bottom shade for cards
	var bshade := TextureRect.new()
	bshade.texture = _grad_tex(Color(0.02, 0.03, 0.09, 0.0), Color(0.02, 0.03, 0.09, 0.92), false, Color(0.02, 0.03, 0.09, 0.55))
	bshade.stretch_mode = TextureRect.STRETCH_SCALE
	bshade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bshade.anchor_left = 0.0
	bshade.anchor_right = 1.0
	bshade.anchor_top = 0.45
	bshade.anchor_bottom = 1.0
	menu.add_child(bshade)

	# --- header ---
	var head := VBoxContainer.new()
	head.position = Vector2(64, 40)
	head.size = Vector2(760, 300)
	head.add_theme_constant_override("separation", 2)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(head)

	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(1.0, 0.80, 0.30, 0.16)
	psb.border_color = Color(1.0, 0.80, 0.30, 0.65)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(16)
	psb.content_margin_left = 18
	psb.content_margin_right = 18
	psb.content_margin_top = 4
	psb.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", psb)
	pill.add_child(_lbl("RIDGE RUSH  ·  山地极限三项赛", 21, Color("ffd76a")))
	var pill_wrap := HBoxContainer.new()
	pill_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_wrap.add_child(pill)
	head.add_child(pill_wrap)

	var title := _lbl("峰境狂飙", 108, Color("fff7ea"), true)
	title.add_theme_constant_override("line_spacing", 0)
	head.add_child(title)

	var sub := _lbl("滑雪  ·  速降单车  ·  翼装飞行    —    用特技点燃整座山", 26, Color(1, 1, 1, 0.92), true)
	head.add_child(sub)

	# --- total stars pill (top right) ---
	var total_panel := PanelContainer.new()
	total_panel.add_theme_stylebox_override("panel", _glass(Color("ffd23f"), 24, 0.55, 0.45, 22, 8))
	total_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	total_panel.anchor_left = 1.0
	total_panel.anchor_right = 1.0
	total_panel.offset_left = -320
	total_panel.offset_right = -40
	total_panel.offset_top = 40
	total_panel.offset_bottom = 96
	menu.add_child(total_panel)
	menu_total_label = _lbl("★  累计星数  0 / 9", 26, Color("ffd76a"))
	menu_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_total_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	total_panel.add_child(menu_total_label)

	# --- cards ---
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.anchor_left = 0.5
	row.anchor_right = 0.5
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -566
	row.offset_right = 566
	row.offset_top = -368
	row.offset_bottom = -70
	menu.add_child(row)

	for kind in SPORTS:
		row.add_child(_build_card(kind))

	# --- footer hint ---
	var footer := PanelContainer.new()
	footer.add_theme_stylebox_override("panel", _glass(Color("ffffff"), 18, 0.45, 0.16, 24, 8))
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.anchor_left = 0.5
	footer.anchor_right = 0.5
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = -566
	footer.offset_right = 566
	footer.offset_top = -56
	footer.offset_bottom = -18
	menu.add_child(footer)
	menu_hint = _lbl("A/D 转向   ·   W 俯冲 / 抓板   ·   S 刹车 / 后空翻   ·   空格 跳跃   ·   Shift 冲刺 / 横滚   ·   R 重来   ·   Esc 返回菜单", 19, Color(1, 1, 1, 0.82))
	menu_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(menu_hint)


func _build_card(kind: String) -> PanelContainer:
	var accent: Color = SPORT_COLORS[kind]
	var card := PanelContainer.new()
	card.name = "Card_" + kind
	card.custom_minimum_size = Vector2(360, 296)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("panel", _card_style(accent, false))
	card.mouse_entered.connect(_on_card_hover.bind(kind))
	card.gui_input.connect(_on_card_input.bind(kind))
	cards[kind] = card

	var content := Control.new()
	content.custom_minimum_size = Vector2(356, 292)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.clip_contents = true
	card.add_child(content)

	# gradient backdrop
	var bg := TextureRect.new()
	bg.texture = _grad_tex(
		Color(accent.r, accent.g, accent.b, 0.55),
		Color(0.035, 0.05, 0.13, 0.96),
		false,
		Color(0.07, 0.09, 0.22, 0.35))
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(bg)
	content.add_child(bg)

	# live 3D model viewport
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vpc.anchor_left = 0.0
	vpc.anchor_right = 1.0
	vpc.anchor_top = 0.0
	vpc.anchor_bottom = 1.0
	vpc.offset_bottom = -96
	content.add_child(vpc)

	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.gui_disable_input = true
	vpc.add_child(vp)

	var cam := Camera3D.new()
	cam.fov = 30.0
	if kind == "wingsuit":
		cam.position = Vector3(0, 1.25, 4.5)
		cam.rotation_degrees = Vector3(-5.5, 0, 0)
	else:
		cam.position = Vector3(0, 1.22, 3.7)
		cam.rotation_degrees = Vector3(-6.5, 0, 0)
	cam.current = true
	vp.add_child(cam)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, -28, 0)
	key.light_energy = 1.45
	key.light_color = Color(1.0, 0.96, 0.9)
	vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-12, 145, 0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.65, 0.8, 1.0)
	vp.add_child(fill)

	var mname := "rider_ski" if kind == "ski" else ("rider_bike" if kind == "bike" else "rider_wingsuit")
	var mdl := Course.spawn_model(vp, mname, Vector3.ZERO, -0.45, 1.0)
	card_vps[kind] = {"vp": vp, "model": mdl, "angle": -0.45}

	# info footer
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.anchor_left = 0.0
	info.anchor_right = 1.0
	info.anchor_top = 1.0
	info.anchor_bottom = 1.0
	info.offset_left = 22
	info.offset_right = -22
	info.offset_top = -100
	info.offset_bottom = -12
	info.add_theme_constant_override("separation", 0)
	content.add_child(info)

	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_theme_constant_override("separation", 10)
	info.add_child(name_row)
	var nl := _lbl(SPORT_NAMES[kind], 36, Color.WHITE, true)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(nl)
	var key_badge := PanelContainer.new()
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ksb := StyleBoxFlat.new()
	ksb.bg_color = Color(accent.r, accent.g, accent.b, 0.28)
	ksb.border_color = Color(accent.r, accent.g, accent.b, 0.9)
	ksb.set_border_width_all(2)
	ksb.set_corner_radius_all(10)
	ksb.content_margin_left = 12
	ksb.content_margin_right = 12
	ksb.content_margin_top = 0
	ksb.content_margin_bottom = 2
	key_badge.add_theme_stylebox_override("panel", ksb)
	key_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_badge.add_child(_lbl("按 " + SPORT_KEYS[kind], 18, Color.WHITE))
	name_row.add_child(key_badge)

	info.add_child(_lbl(SPORT_SUBS[kind], 17, Color(1, 1, 1, 0.82)))

	var star_row := HBoxContainer.new()
	star_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	star_row.add_theme_constant_override("separation", 12)
	info.add_child(star_row)
	var st := _make_stars(26, 0)
	st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_row.add_child(st)
	var bl := _lbl("最佳 0 分", 17, Color(1, 1, 1, 0.72))
	bl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	star_row.add_child(bl)
	card_bests[kind] = {"stars": st, "label": bl}
	return card


func _on_card_hover(kind: String) -> void:
	ui_sound.emit("hover")


func _on_card_input(event: InputEvent, kind: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			ui_sound.emit("click")
			sport_chosen.emit(kind)


func refresh_menu(progress: Dictionary) -> void:
	var total := 0
	for kind in SPORTS:
		var p: Dictionary = progress.get(kind, {})
		var stars: int = int(p.get("stars", 0))
		var best: int = int(p.get("best_score", 0))
		total += stars
		if card_bests.has(kind):
			var entry: Dictionary = card_bests[kind]
			(entry["stars"] as StarRow).set_filled(stars, true)
			var th: Array = DEFAULT_THRESHOLDS.get(kind, [2200.0, 6500.0, 13000.0])
			(entry["label"] as Label).text = "最佳 %d 分" % best if best > 0 else "目标 %s 分起 ★" % _thousands(int(th[0]))
	if menu_total_label != null:
		menu_total_label.text = "★  累计星数  %d / 9" % total


func select_sport(kind: String) -> void:
	for k in SPORTS:
		if cards.has(k):
			(cards[k] as PanelContainer).add_theme_stylebox_override("panel", _card_style(SPORT_COLORS[k], k == kind))
			(card_vps[k] as Dictionary)["selected"] = (k == kind)


func show_menu() -> void:
	menu.visible = true
	hud.visible = false
	results.visible = false


func show_hud(kind: String, thresholds: Array = []) -> void:
	menu.visible = false
	results.visible = false
	hud.visible = true
	var accent: Color = SPORT_COLORS[kind]
	hud_sport_label.text = SPORT_NAMES[kind]
	hud_sport_label.add_theme_color_override("font_color", accent)
	hud_score_target = 0.0
	hud_score_shown = 0.0
	hud_score.text = "0"
	hud_stars.set_filled(0, true)
	hud_combo.text = ""
	_hud_time = 0.0
	hud_keys.modulate.a = 1.0
	hud_star_track.thresholds = thresholds if not thresholds.is_empty() else DEFAULT_THRESHOLDS.get(kind, DEFAULT_THRESHOLDS["ski"])
	hud_star_track.score = 0.0
	hud_star_track.queue_redraw()
	hud_next_star.text = "距 1★ 还差 %s" % _thousands(int(hud_star_track.thresholds[0]))
	hud_progress.accent = accent
	hud_progress.progress = 0.0
	hud_progress.queue_redraw()
	for c in hud_feed.get_children():
		c.queue_free()
	if kind == "wingsuit":
		hud_speed_unit.text = "km/h"
		hud_alt.text = "离地 27 m"
		hud_dash_label.text = "Shift  横滚特技"
		hud_keys.text = "A/D 转向  W 俯冲  S 拉升  Shift 横滚  Esc 菜单"
	else:
		hud_speed_unit.text = "km/h"
		hud_alt.text = ""
		hud_dash_label.text = "Shift  极限冲刺"
		hud_keys.text = "A/D 转向  W 抓板  S 后空翻  空格 跳  Shift 冲刺  Esc 菜单"
	hud_center.text = ""


func _build_hud() -> void:
	hud = Control.new()
	hud.name = "HUD"
	_full_rect(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	root.add_child(hud)

	# top-left: sport + timer
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", _glass(Color("35d6ff"), 22, 0.58, 0.35, 24, 10))
	tl.position = Vector2(34, 26)
	tl.size = Vector2(300, 118)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tl)
	var tlv := VBoxContainer.new()
	tlv.add_theme_constant_override("separation", -2)
	tlv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(tlv)
	hud_sport_label = _lbl("高山滑雪", 24, Color("35d6ff"))
	tlv.add_child(hud_sport_label)
	hud_timer = _lbl("00:00.0", 46, Color.WHITE, true)
	tlv.add_child(hud_timer)

	# top-center: progress
	hud_progress = ProgressTrack.new()
	hud_progress.anchor_left = 0.5
	hud_progress.anchor_right = 0.5
	hud_progress.offset_left = -260
	hud_progress.offset_right = 260
	hud_progress.offset_top = 30
	hud_progress.offset_bottom = 76
	hud.add_child(hud_progress)

	# top-right: score, stars, combo
	var tr := PanelContainer.new()
	tr.add_theme_stylebox_override("panel", _glass(Color("ffd23f"), 22, 0.58, 0.38, 24, 10))
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -372
	tr.offset_right = -34
	tr.offset_top = 26
	tr.offset_bottom = 228
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tr)
	var trv := VBoxContainer.new()
	trv.add_theme_constant_override("separation", -4)
	trv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_child(trv)
	var cap := HBoxContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trv.add_child(cap)
	var sl := _lbl("得分", 20, Color(1, 1, 1, 0.7))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap.add_child(sl)
	hud_combo = _lbl("", 24, Color("ffd76a"))
	cap.add_child(hud_combo)
	hud_score = _lbl("0", 54, Color("fff3c4"), true)
	hud_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	trv.add_child(hud_score)
	var swrap := HBoxContainer.new()
	swrap.alignment = BoxContainer.ALIGNMENT_END
	swrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trv.add_child(swrap)
	hud_stars = _make_stars(32, 0)
	swrap.add_child(hud_stars)

	# GamRef HUD pattern: key reward goal stays pinned with the score, never in a separate popup
	hud_star_track = StarTrack.new()
	hud_star_track.custom_minimum_size = Vector2(300, 30)
	trv.add_child(hud_star_track)
	hud_next_star = _lbl("距 1★ 还差 2,200", 17, Color(1, 1, 1, 0.78))
	hud_next_star.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	trv.add_child(hud_next_star)

	# trick feed (right)
	hud_feed = VBoxContainer.new()
	hud_feed.anchor_left = 1.0
	hud_feed.anchor_right = 1.0
	hud_feed.offset_left = -430
	hud_feed.offset_right = -36
	hud_feed.offset_top = 244
	hud_feed.offset_bottom = 560
	hud_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	hud_feed.add_theme_constant_override("separation", 4)
	hud_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_feed)

	# bottom-left: speed
	var bl := PanelContainer.new()
	bl.add_theme_stylebox_override("panel", _glass(Color("ffffff"), 22, 0.58, 0.22, 24, 10))
	bl.anchor_top = 1.0
	bl.anchor_bottom = 1.0
	bl.offset_left = 34
	bl.offset_right = 360
	bl.offset_top = -142
	bl.offset_bottom = -26
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bl)
	var blv := VBoxContainer.new()
	blv.add_theme_constant_override("separation", 2)
	blv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(blv)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blv.add_child(srow)
	hud_speed = _lbl("0", 52, Color.WHITE, true)
	srow.add_child(hud_speed)
	var su := VBoxContainer.new()
	su.mouse_filter = Control.MOUSE_FILTER_IGNORE
	su.size_flags_vertical = Control.SIZE_SHRINK_END
	su.add_theme_constant_override("separation", -2)
	srow.add_child(su)
	hud_speed_unit = _lbl("km/h", 20, Color(1, 1, 1, 0.72))
	su.add_child(hud_speed_unit)
	hud_alt = _lbl("", 18, Color("ffd76a"))
	su.add_child(hud_alt)
	hud_speed_bar = _make_bar(Color("35d6ff"))
	blv.add_child(hud_speed_bar)

	# bottom-right: dash + hints
	var br := PanelContainer.new()
	br.add_theme_stylebox_override("panel", _glass(Color("ffffff"), 22, 0.58, 0.22, 24, 10))
	br.anchor_left = 1.0
	br.anchor_right = 1.0
	br.anchor_top = 1.0
	br.anchor_bottom = 1.0
	br.offset_left = -552
	br.offset_right = -34
	br.offset_top = -142
	br.offset_bottom = -26
	br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(br)
	var brv := VBoxContainer.new()
	brv.add_theme_constant_override("separation", 4)
	brv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	br.add_child(brv)
	hud_dash_label = _lbl("Shift  极限冲刺", 24, Color("ffd76a"))
	brv.add_child(hud_dash_label)
	hud_dash_bar = _make_bar(Color("ffd23f"))
	brv.add_child(hud_dash_bar)
	hud_keys = _lbl("", 16, Color(1, 1, 1, 0.76))
	brv.add_child(hud_keys)

	# center message
	hud_center = _lbl("", 140, Color.WHITE, true)
	hud_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_center.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	hud_center.add_theme_constant_override("shadow_offset_x", 5)
	hud_center.add_theme_constant_override("shadow_offset_y", 7)
	hud.add_child(hud_center)


func _make_bar(col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(100, 12)
	pb.max_value = 100.0
	pb.value = 100.0
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.14)
	bg.set_corner_radius_all(6)
	var fg := StyleBoxFlat.new()
	fg.bg_color = col
	fg.set_corner_radius_all(6)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


# ---------------------------------------------------------------------------
# HUD runtime
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	# live 3D preview rotation in menu cards
	if menu != null and menu.visible:
		for kind in card_vps:
			var e: Dictionary = card_vps[kind]
			var mdl: Node3D = e["model"]
			if mdl != null:
				e["angle"] = float(e["angle"]) + delta * 0.55
				mdl.rotation.y = e["angle"]
	# score count-up
	if hud != null and hud.visible:
		if abs(hud_score_shown - hud_score_target) > 0.5:
			hud_score_shown = lerp(hud_score_shown, hud_score_target, clamp(delta * 7.0, 0.0, 1.0))
			hud_score.text = _thousands(int(round(hud_score_shown)))
		elif hud_score.text != _thousands(int(hud_score_target)):
			hud_score_shown = hud_score_target
			hud_score.text = _thousands(int(hud_score_target))
		# contextual shell: key hints fade once the player is in the flow
		_hud_time += delta
		if _hud_time > 9.0 and hud_keys.modulate.a > 0.28:
			hud_keys.modulate.a = max(0.28, hud_keys.modulate.a - delta * 0.9)


func _next_star_text(score: int, th: Array) -> String:
	if th.is_empty():
		return ""
	for i in th.size():
		if score < float(th[i]):
			return "距 %d★ 还差 %s" % [i + 1, _thousands(int(float(th[i]) - score))]
	return "三星达成 · 刷新你的纪录！"


func _thousands(n: int) -> String:
	var s := str(n)
	var out := ""
	var count := 0
	var i := s.length() - 1
	while i >= 0:
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
		i -= 1
	return out


func update_hud(d: Dictionary) -> void:
	if not hud.visible:
		return
	hud_timer.text = _fmt_time(float(d.get("time", 0.0)))
	hud_score_target = float(d.get("score", 0))
	var st: int = int(d.get("stars", 0))
	if st != hud_stars.filled:
		hud_stars.set_filled(st, true)
		hud_stars.bump(st - 1)
	var combo: int = int(d.get("combo", 1))
	hud_combo.text = ("连击 ×%d" % combo) if combo > 1 else ""
	hud_speed.text = str(int(round(float(d.get("speed_kmh", 0.0)))))
	hud_alt.text = d.get("alt_text", "")
	hud_speed_bar.value = clamp(float(d.get("speed_ratio", 0.0)) * 100.0, 0.0, 100.0)
	hud_progress.progress = float(d.get("progress", 0.0))
	hud_progress.gates = d.get("gates", [])
	hud_progress.queue_redraw()
	hud_dash_bar.value = float(d.get("dash_ratio", 1.0)) * 100.0
	var active: bool = bool(d.get("dash_active", false))
	(hud_dash_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = Color("ff7a1a") if active else Color("ffd23f")
	var th: Array = d.get("thresholds", hud_star_track.thresholds)
	hud_star_track.thresholds = th
	hud_star_track.score = float(d.get("score", 0))
	hud_star_track.queue_redraw()
	hud_next_star.text = _next_star_text(int(d.get("score", 0)), th)


func _fmt_time(t: float) -> String:
	return "%02d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


func popup_feed(text: String, col: Color = Color.WHITE, fsize: int = 30) -> void:
	if not hud.visible:
		return
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.13, 0.66)
	sb.set_corner_radius_all(14)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 3
	sb.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", sb)
	var l := _lbl(text, fsize, col, false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pill.add_child(l)
	hud_feed.add_child(pill)
	while hud_feed.get_child_count() > 5:
		var first := hud_feed.get_child(0)
		hud_feed.remove_child(first)
		first.queue_free()
	pill.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(pill, "modulate:a", 1.0, 0.12)
	tw.tween_interval(1.5)
	tw.tween_property(pill, "modulate:a", 0.0, 0.45)
	tw.tween_callback(pill.queue_free)


func show_countdown(text: String, col: Color = Color.WHITE) -> void:
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	hud_center.text = text
	hud_center.add_theme_color_override("font_color", col)
	hud_center.modulate.a = 1.0
	hud_center.scale = Vector2(1.35, 1.35)
	hud_center.pivot_offset = Vector2(640, 360)
	_center_tween = create_tween()
	_center_tween.set_parallel(true)
	_center_tween.tween_property(hud_center, "scale", Vector2(1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if text == "GO!":
		_center_tween.tween_property(hud_center, "modulate:a", 0.0, 0.5).set_delay(0.55)
	else:
		_center_tween.tween_property(hud_center, "modulate:a", 0.0, 0.3).set_delay(0.45)


func flash_notice(text: String, col: Color = Color("ff5a4f"), hold: float = 1.0) -> void:
	if not hud.visible:
		return
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	hud_center.text = text
	hud_center.add_theme_font_size_override("font_size", 84)
	hud_center.add_theme_color_override("font_color", col)
	hud_center.modulate.a = 1.0
	hud_center.scale = Vector2(1.0, 1.0)
	_center_tween = create_tween()
	_center_tween.tween_interval(hold)
	_center_tween.tween_property(hud_center, "modulate:a", 0.0, 0.4)
	_center_tween.tween_callback(func() -> void: hud_center.add_theme_font_size_override("font_size", 140))


# ---------------------------------------------------------------------------
# RESULTS
# ---------------------------------------------------------------------------
func _build_results() -> void:
	results = Control.new()
	results.name = "Results"
	_full_rect(results)
	results.mouse_filter = Control.MOUSE_FILTER_STOP
	results.visible = false
	root.add_child(results)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.10, 0.62)
	_full_rect(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	results.add_child(dim)

	results_panel = PanelContainer.new()
	results_panel.add_theme_stylebox_override("panel", _glass(Color("ffd23f"), 30, 0.86, 0.5, 46, 26))
	results_panel.anchor_left = 0.5
	results_panel.anchor_right = 0.5
	results_panel.anchor_top = 0.5
	results_panel.anchor_bottom = 0.5
	results_panel.offset_left = -410
	results_panel.offset_right = 410
	results_panel.offset_top = -318
	results_panel.offset_bottom = 318
	results.add_child(results_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	results_panel.add_child(v)

	results_header = _lbl("RIDGE RUSH  ·  挑战完成", 22, Color("ffd76a"))
	results_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_header)

	results_sport = _lbl("高山滑雪", 52, Color.WHITE, true)
	results_sport.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_sport)

	var sw := HBoxContainer.new()
	sw.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(sw)
	results_stars = _make_stars(92, 0)
	sw.add_child(results_stars)

	results_badge = _lbl("", 26, Color("ffd76a"))
	results_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_badge)

	results_score = _lbl("0", 78, Color("fff3c4"), true)
	results_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_score)

	# GamRef settlement pattern: stars before loot, reward progress visible before CTA
	results_star_track = StarTrack.new()
	results_star_track.custom_minimum_size = Vector2(620, 38)
	v.add_child(results_star_track)
	results_next_star = _lbl("", 22, Color("ffd76a"))
	results_next_star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_next_star)

	results_breakdown = VBoxContainer.new()
	results_breakdown.add_theme_constant_override("separation", 2)
	v.add_child(results_breakdown)

	results_hint = _lbl("", 22, Color(1, 1, 1, 0.85))
	results_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(results_hint)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	v.add_child(spacer)

	# primary CTA dominates; switching sport is clearly secondary (GamRef: retry never competes)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 20)
	v.add_child(btns)
	b_retry = _make_button("再来一次  ⏎", Color("ff7a1a"), true, Vector2(350, 68))
	b_retry.pressed.connect(func() -> void: retry_pressed.emit())
	btns.add_child(b_retry)
	b_menu = _make_button("换个项目  Esc", Color("ffffff"), false, Vector2(268, 60))
	b_menu.pressed.connect(func() -> void: menu_pressed.emit())
	btns.add_child(b_menu)


func _row(label_text: String, value_text: String, col: Color = Color.WHITE) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := _lbl(label_text, 23, Color(1, 1, 1, 0.74))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(_lbl(value_text, 25, col))
	return h


## data: sport, accent, stars, score, best, new_best, time, time_bonus, finish_bonus, tricks, rings, prox, next_hint, run_id
func show_results(data: Dictionary) -> void:
	var kind: String = data.get("sport", "ski")
	var accent: Color = SPORT_COLORS.get(kind, Color("ffd23f"))
	hud.visible = false
	menu.visible = false
	results.visible = true
	results_panel.add_theme_stylebox_override("panel", _glass(accent, 30, 0.88, 0.55, 46, 26))
	results_header.text = "RIDGE RUSH  ·  挑战完成"
	results_header.add_theme_color_override("font_color", accent)
	results_sport.text = SPORT_NAMES.get(kind, kind)
	var stars: int = int(data.get("stars", 0))
	results_stars.set_filled(0, true)
	results_stars.pulse_idx = -1
	var score: int = int(data.get("score", 0))
	results_score.text = _thousands(score)
	var th: Array = data.get("thresholds", DEFAULT_THRESHOLDS.get(kind, DEFAULT_THRESHOLDS["ski"]))
	results_star_track.thresholds = th
	results_star_track.score = float(score)
	results_star_track.queue_redraw()
	results_next_star.text = _next_star_text(score, th)
	if b_retry != null:
		var accent_fg := Color("0c1226") if accent != SPORT_COLORS["wingsuit"] else Color.WHITE
		b_retry.add_theme_color_override("font_color", accent_fg)
		b_retry.add_theme_color_override("font_hover_color", accent_fg)
		b_retry.add_theme_color_override("font_pressed_color", accent_fg)
	results_badge.text = "★ 新纪录！" if bool(data.get("new_best", false)) else ""
	results_badge.add_theme_color_override("font_color", Color("ffd76a"))

	for c in results_breakdown.get_children():
		c.queue_free()
	var trick_pts: int = int(data.get("tricks", 0))
	var ring_pts: int = int(data.get("rings", 0))
	var prox: int = int(data.get("prox", 0))
	var time_bonus: int = int(data.get("time_bonus", 0))
	var finish_bonus: int = int(data.get("finish_bonus", 0))
	results_breakdown.add_child(_row("特技与连击", "+%s" % _thousands(trick_pts), Color("ffe08a")))
	if kind == "wingsuit":
		results_breakdown.add_child(_row("穿环与贴地飞行", "+%s" % _thousands(ring_pts + prox), Color("ffe08a")))
	results_breakdown.add_child(_row("完赛用时 %s（标准 %s）" % [_fmt_time(float(data.get("time", 0.0))), _fmt_time(float(data.get("par", 45.0)))], "+%s" % _thousands(time_bonus), Color("9be7ff")))
	results_breakdown.add_child(_row("完赛奖励", "+%s" % _thousands(finish_bonus), Color("9be7ff")))
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.14)
	sep.custom_minimum_size = Vector2(0, 2)
	results_breakdown.add_child(sep)
	results_breakdown.add_child(_row("历史最佳", "%s 分" % _thousands(int(data.get("best", score))), Color(1, 1, 1, 0.86)))
	# one reward-goal beat only: avoid repeating the same "next star" line twice
	results_hint.text = ""
	results_hint.visible = false

	# pop animation
	results_panel.modulate.a = 0.0
	results_panel.scale = Vector2(0.94, 0.94)
	results_panel.pivot_offset = Vector2(410, 318)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(results_panel, "modulate:a", 1.0, 0.22)
	tw.tween_property(results_panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# sequential stars
	tw.chain()
	for i in stars:
		tw.tween_interval(0.34)
		tw.tween_callback(_reveal_star.bind(i))
	if stars == 0:
		tw.tween_interval(0.2)
		tw.tween_callback(func() -> void: ui_sound.emit("crash"))


func _reveal_star(i: int) -> void:
	results_stars.set_filled(i + 1, true)
	results_stars.bump(i)
	ui_sound.emit("star")


# ---------------------------------------------------------------------------
# Inner custom-drawn widgets
# ---------------------------------------------------------------------------
class StarRow extends Control:
	var filled := 0
	var max_stars := 3
	var star_size := 34.0
	var gold := Color("ffd23f")
	var empty_col := Color(1, 1, 1, 0.18)
	var pulse_t := 0.0
	var pulse_idx := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_filled(v: int, redraw: bool = true) -> void:
		filled = v
		if redraw:
			queue_redraw()

	func bump(idx: int) -> void:
		pulse_idx = idx
		pulse_t = 0.55
		queue_redraw()

	func _process(delta: float) -> void:
		if pulse_t > 0.0:
			pulse_t -= delta
			if pulse_t <= 0.0:
				pulse_idx = -1
			queue_redraw()

	static func star_points(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 10:
			var ang: float = -PI * 0.5 + float(i) * PI / 5.0
			var r: float = r_out if i % 2 == 0 else r_in
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		return pts

	func _draw() -> void:
		var step: float = star_size * 1.28
		var total_w: float = step * float(max_stars - 1) + star_size
		var x0: float = (size.x - total_w) * 0.5 + star_size * 0.5
		var cy: float = size.y * 0.5
		for i in max_stars:
			var sc := 1.0
			if i == pulse_idx and pulse_t > 0.0:
				var k: float = pulse_t / 0.55
				sc = 1.0 + 0.45 * sin(k * PI)
			var c := gold if i < filled else empty_col
			var pts := star_points(Vector2(x0 + i * step, cy), star_size * 0.5 * sc, star_size * 0.23 * sc)
			if i < filled:
				var glow := star_points(Vector2(x0 + i * step, cy), star_size * 0.62 * sc, star_size * 0.29 * sc)
				draw_colored_polygon(glow, Color(gold.r, gold.g, gold.b, 0.20))
				draw_colored_polygon(pts, gold)
				var hi := star_points(Vector2(x0 + i * step - star_size * 0.04, cy - star_size * 0.05), star_size * 0.26 * sc, star_size * 0.12 * sc)
				draw_colored_polygon(hi, Color(1, 1, 0.9, 0.55))
			else:
				draw_colored_polygon(pts, c)
				var outline := PackedVector2Array(pts)
				outline.append(pts[0])
				draw_polyline(outline, Color(1, 1, 1, 0.32), 2.0, true)


class ProgressTrack extends Control:
	var accent := Color("35d6ff")
	var progress := 0.0
	var gates: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(520, 46)

	func _draw() -> void:
		var y: float = 26.0
		var bx := 8.0
		var bw: float = size.x - 16.0
		var bh := 12.0
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.04, 0.06, 0.15, 0.66)
		bg.set_corner_radius_all(8)
		bg.border_color = Color(1, 1, 1, 0.22)
		bg.set_border_width_all(1)
		bg.shadow_color = Color(0, 0, 0, 0.3)
		bg.shadow_size = 6
		draw_style_box(bg, Rect2(bx, y - bh * 0.5, bw, bh))
		var w: float = max(14.0, bw * clamp(progress, 0.0, 1.0))
		var fill := StyleBoxFlat.new()
		fill.bg_color = accent
		fill.set_corner_radius_all(8)
		draw_style_box(fill, Rect2(bx, y - bh * 0.5, w, bh))
		# gate ticks
		for g in gates:
			var gx: float = bx + bw * float(g)
			draw_line(Vector2(gx, y - 9.0), Vector2(gx, y + 9.0), Color(1, 1, 1, 0.45), 2.0)
		# start / finish dots
		draw_circle(Vector2(bx, y), 4.0, Color(1, 1, 1, 0.85))
		# finish star
		var fpts := StarRow.star_points(Vector2(bx + bw + 2.0, y), 8.0, 3.6)
		draw_colored_polygon(fpts, Color("ffd23f"))
		# player marker
		var px: float = bx + bw * clamp(progress, 0.0, 1.0)
		draw_circle(Vector2(px, y), 12.0, Color(1, 1, 1, 0.22))
		draw_circle(Vector2(px, y), 7.0, Color.WHITE)
		draw_circle(Vector2(px, y), 4.0, accent)
		# labels
		var f: Font = get_theme_default_font()
		if f != null:
			draw_string(f, Vector2(bx, 15.0), "起点", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.68))
			draw_string(f, Vector2(bx, size.y - 1.0), "终点", HORIZONTAL_ALIGNMENT_RIGHT, bw, 16, Color(1, 1, 1, 0.68))


## GamRef pattern: pinned reward-progress track with explicit star milestones.
class StarTrack extends Control:
	var thresholds: Array = [2200.0, 6500.0, 13000.0]
	var score := 0.0
	var gold := Color("ffd23f")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var bx := 6.0
		var bw: float = max(40.0, size.x - 12.0)
		var cy: float = size.y * 0.5
		var bh := 8.0
		var max_v: float = 1.0
		if thresholds.size() > 0:
			max_v = max(1.0, float(thresholds[thresholds.size() - 1]))
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.14)
		bg.set_corner_radius_all(4)
		draw_style_box(bg, Rect2(bx, cy - bh * 0.5, bw, bh))
		var ratio: float = clamp(score / max_v, 0.0, 1.0)
		if ratio > 0.005:
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(gold.r, gold.g, gold.b, 0.92)
			fill.set_corner_radius_all(4)
			draw_style_box(fill, Rect2(bx, cy - bh * 0.5, bw * ratio, bh))
		# milestone ticks + star markers (dark outline keeps them legible on the gold fill)
		var r_out: float = min(12.0, size.y * 0.38)
		for i in thresholds.size():
			var t: float = clamp(float(thresholds[i]) / max_v, 0.0, 1.0)
			var mx: float = bx + bw * t
			var earned: bool = score >= float(thresholds[i])
			draw_line(Vector2(mx, cy - r_out - 2.0), Vector2(mx, cy + r_out + 2.0), Color(1, 1, 1, 0.28 if not earned else 0.65), 1.5)
			var pts := StarRow.star_points(Vector2(mx, cy), r_out, r_out * 0.46)
			if earned:
				draw_colored_polygon(pts, gold)
				var edge := PackedVector2Array(pts)
				edge.append(pts[0])
				draw_polyline(edge, Color(0.08, 0.10, 0.22, 0.85), 2.0, true)
			else:
				draw_colored_polygon(pts, Color(1, 1, 1, 0.28))
				var outline := PackedVector2Array(pts)
				outline.append(pts[0])
				draw_polyline(outline, Color(1, 1, 1, 0.65), 1.5, true)
		# current score marker
		var px: float = bx + bw * ratio
		draw_circle(Vector2(px, cy), 4.0, Color.WHITE)