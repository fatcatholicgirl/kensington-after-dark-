## Green tactical HUD (matches reference/target_shot_1..4): thin health bar top-left, teal-green minimap top-right
## (green player arrow, red enemy dots), weapon panel bottom-right (icon + ammo ticks), squad panel bottom-left
## (portraits + health bars, or silhouette icons), optional binocular icon, world-space red enemy triangles and
## yellow interaction brackets. Lives inside the 854x480 (16:9) SubViewport so it pixelates with the scene.
extends Control

const AS = preload("res://scripts/assets.gd")
const PANEL := Color(0.04, 0.09, 0.07, 0.82)
const EDGE := Color(0.62, 0.82, 0.66, 0.95)
const FILL := Color(0.46, 0.76, 0.55)
const TAN := Color(0.62, 0.56, 0.40)
const MAP_BG := Color(0.05, 0.12, 0.10, 0.88)
const MAP_FG := Color(0.27, 0.55, 0.45)

var health := 0.82
var weapon := "m4a1_sd"
var ammo := 12          # ticks lit
var ammo_max := 12
var squad := [["reid", 0.85], ["choi", 0.78], ["miller", 0.95]]
var squad_style := "portraits"     # "portraits" | "silhouettes"
var show_binoculars := false
var cam: Camera3D
var enemies: Array = []            # Node3D (marker drawn above head)
var interact: Array = []           # Vector3 world points (yellow brackets)
var map_blocks := [Rect2(-46, -50, 18, 40), Rect2(-46, -4, 18, 30), Rect2(-6, -50, 10, 100), Rect2(16, -50, 30, 22), Rect2(16, 30, 30, 22)]
var map_mates: Array = []        # t98u co-op partner on the minimap (relative, like map_dots)
var map_dots := [Vector2(14, -38), Vector2(26, -26), Vector2(20, -12)]
var tex := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _t(path: String) -> Texture2D:
	if not tex.has(path):
		var img := Image.load_from_file(AS.path_abs(path))
		tex[path] = ImageTexture.create_from_image(img) if img else null
	return tex[path]

func _process(_dt: float) -> void:
	queue_redraw()

func _frame(r: Rect2) -> void:
	draw_rect(r, PANEL)
	draw_rect(r, EDGE, false, 1.0)

func _bar(r: Rect2, v: float) -> void:
	draw_rect(r, Color(0.02, 0.05, 0.04, 0.9))
	var w: float = (r.size.x - 2) * clamp(v, 0.0, 1.0)
	var steps := 8
	for i in steps:   # tan -> green gradient like the reference bars
		var x0: float = r.position.x + 1 + w * i / steps
		draw_rect(Rect2(x0, r.position.y + 1, w / steps + 0.5, r.size.y - 2), TAN.lerp(FILL, min(1.0, float(i) / 3.0)))
	draw_rect(r, EDGE, false, 1.0)

func _draw() -> void:
	var W := size.x; var H := size.y
	# health (top-left)
	_bar(Rect2(14, 12, 170, 9), health)
	# minimap (top-right)
	var mr := Rect2(W - 104, 10, 92, 84)
	draw_rect(mr, MAP_BG); 
	var c := mr.get_center()
	for b in map_blocks:
		var rr: Rect2 = b; rr.position += c
		rr = rr.intersection(mr.grow(-2))
		if rr.size.x > 0 and rr.size.y > 0: draw_rect(rr, MAP_FG)
	for d in map_dots:
		draw_rect(Rect2(c + d - Vector2(2, 2), Vector2(4, 4)), Color(0.9, 0.2, 0.2))
	for d in map_mates:      # t98u co-op partner (cyan)
		draw_circle(c + d, 3.0, Color(0.3, 0.9, 1.0))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 5), c + Vector2(-6, 5)]), Color(0.45, 0.95, 0.6))
	draw_rect(mr, EDGE, false, 1.0)
	# weapon (bottom-right)
	var wr := Rect2(W - 136, H - 56, 124, 44)
	_frame(wr)
	var ic := _t("assets/hud/hud_icon_%s.png" % weapon)
	if ic:
		var sz := ic.get_size(); var sc: float = min(96.0 / sz.x, 22.0 / sz.y)
		draw_texture_rect(ic, Rect2(wr.position + Vector2((wr.size.x - sz.x * sc) * 0.5, 5), sz * sc), false)
	for i in ammo_max:
		var tr := Rect2(wr.position + Vector2(10 + i * 8.6, 32), Vector2(5, 8))
		draw_rect(tr, FILL if i < ammo else Color(0.12, 0.2, 0.16))
	# squad (bottom-left)
	if show_binoculars:
		var br := Rect2(14, H - 50, 46, 38); _frame(br)
		var bc := br.get_center() + Vector2(0, -3)
		for sx in [-1, 1]:
			draw_circle(bc + Vector2(sx * 8, 3), 7, FILL)
			draw_rect(Rect2(bc + Vector2(sx * 8 - 5, -8), Vector2(10, 10)), FILL)
		draw_rect(Rect2(bc + Vector2(-3, -4), Vector2(6, 6)), FILL.darkened(0.3))
		for i in 2: draw_rect(Rect2(br.position + Vector2(6 + i * 7, 31), Vector2(5, 4)), FILL)
	elif squad_style == "portraits":
		for i in squad.size():
			var y := H - 14 - (squad.size() - i) * 30
			var pr := Rect2(14, y, 26, 26); _frame(pr)
			var pt := _t("assets/hud/hud_portrait_%s.png" % squad[i][0])
			if pt: draw_texture_rect(pt, pr.grow(-1), false)
			_bar(Rect2(46, y + 9, 62, 8), squad[i][1])
	else:
		var sr := Rect2(14, H - 52, 104, 40); _frame(sr)
		for i in squad.size():
			var p := sr.position + Vector2(18 + i * 34, 8)
			draw_circle(p + Vector2(0, 4), 4, FILL)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 20), p + Vector2(-6, 9), p + Vector2(6, 9), p + Vector2(8, 20)]), FILL)
			draw_rect(Rect2(p + Vector2(-10, 24), Vector2(20, 3)), FILL if squad[i][1] > 0.3 else Color(0.8, 0.2, 0.2))
	# world markers
	if cam:
		for e in enemies:
			var n := e as Node3D
			var wp := n.global_position + Vector3(0, 2.15, 0)
			if cam.is_position_behind(wp): continue
			var sp := cam.unproject_position(wp) * (size / Vector2(cam.get_viewport().size))
			if not Rect2(Vector2(-40, -40), size + Vector2(80, 80)).has_point(sp): continue     # t108u: off-screen / degenerate projection -> no triangulation error
			draw_colored_polygon(PackedVector2Array([sp + Vector2(-4, -6), sp + Vector2(4, -6), sp + Vector2(0, 1)]), Color(0.95, 0.15, 0.12))
		for p in interact:
			if cam.is_position_behind(p): continue
			var q := cam.unproject_position(p) * (size / Vector2(cam.get_viewport().size))
			var y := Color(0.95, 0.85, 0.2); var s := 9.0; var l := 4.0
			for cx in [-1, 1]:
				for cy in [-1, 1]:
					var k := q + Vector2(cx * s, cy * s)
					draw_line(k, k - Vector2(cx * l, 0), y, 1.0); draw_line(k, k - Vector2(0, cy * l), y, 1.0)
