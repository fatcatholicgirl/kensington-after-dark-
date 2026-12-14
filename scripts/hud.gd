## PS2-style HUD mock (matches the street sheet's in-engine examples): LIFE segments (bottom-left),
## minimap (top-right, rotating blocks + yellow player arrow), weapon box with pistol icon and ammo (bottom-right).
## Drawn inside the 854x480 (16:9) SubViewport so it pixelates with the scene.
extends Control

var life := 5          # segments lit (of 5)
var ammo := 15
var reserve := 45
var map_rot := 0.35
var icon: Texture2D
const PANEL := Color(0.09, 0.10, 0.10, 0.78)
const EDGE := Color(0.55, 0.60, 0.55, 0.9)
const GREEN := Color(0.72, 0.86, 0.66)
const MAPG := Color(0.46, 0.55, 0.45)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img := Image.load_from_file(preload("res://scripts/assets.gd").path_abs("assets/hud/hud_pistol.png"))
	if img: icon = ImageTexture.create_from_image(img)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _txt(p: Vector2, s: String, size: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	draw_string(f, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, 0.8))
	draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw() -> void:
	var W := size.x; var H := size.y
	# LIFE
	var lp := Vector2(16, H - 58)
	draw_rect(Rect2(lp, Vector2(124, 44)), PANEL)
	_txt(lp + Vector2(6, 15), "LIFE", 14, GREEN)
	for i in 5:
		var r := Rect2(lp + Vector2(6 + i * 23, 24), Vector2(20, 11))
		draw_rect(r, GREEN if i < life else Color(0.2, 0.24, 0.2))
		draw_rect(r, Color(0.2, 0.3, 0.2), false, 1.0)
	# minimap
	var mp := Vector2(W - 112, 16); var ms := Vector2(96, 96)
	draw_rect(Rect2(mp, ms), Color(0.1, 0.12, 0.11, 0.85))
	var c := mp + ms * 0.5
	draw_set_transform(c, map_rot, Vector2.ONE)
	draw_rect(Rect2(Vector2(-40, -48), Vector2(70, 96)), MAPG)                   # street / lot
	for b in [Rect2(-36, -44, 22, 26), Rect2(8, -30, 20, 14), Rect2(-30, 6, 18, 10), Rect2(10, 18, 16, 20), Rect2(-12, -12, 12, 8)]:
		draw_rect(b, Color(0.12, 0.14, 0.13))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_rect(Rect2(mp, ms), EDGE, false, 1.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(0, 3), c + Vector2(-6, 6)]), Color(0.95, 0.8, 0.2))
	# weapon / ammo
	var ap := Vector2(W - 112, H - 74)
	draw_rect(Rect2(ap, Vector2(96, 60)), PANEL)
	draw_rect(Rect2(ap, Vector2(96, 60)), Color(0.4, 0.45, 0.42, 0.8), false, 1.0)
	if icon: draw_texture_rect(icon, Rect2(ap + Vector2(10, 4), Vector2(63, 31)), false)
	_txt(ap + Vector2(44, 54), "%d/%d" % [ammo, reserve], 15, Color(0.86, 0.9, 0.84))
