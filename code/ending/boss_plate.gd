extends Node2D

## 老板结局后半：CEO 办公室桌上那块铭牌 —— **写着玩家自己的名字**（用户令 2026-09-10）
##
##     「当字幕点到一半后是 ceo 的办公室 并且有一个 ceo 的牌子写玩家的名字」
##
## 牌子本身是 Blender 渲进办公室那两张图里的（黄铜面 + 黑边 + 木底座，
## `art/script/build_boss_office.nameplate`），**上面没有字**。名字是玩家起的、
## 运行时才知道，所以字在这儿写：
##
##     SubViewport（一块小画布）   Label 写名字 + 「CEO」
##     MeshInstance2D              一张 12x4 的网格，四个角对上 Blender 投影出来的
##                                 牌面四角（`layout.json` 的 office.plate），
##                                 把那块小画布"贴"到牌面上
##
## ## 网格是按**单应**摆的，不是四个角直接连
##
## 牌面在透视里是个梯形。两个三角形直接连四个角的话，贴图沿对角线会折一下
## （每个三角形各自是仿射的），字会从中间歪掉。所以按单应矩阵
## （单位正方形 -> 那四个角）算出网格上每一个点，12x4 格之后每一小格的仿射误差
## 小到看不出来。
##
## ## 字体
##
## 名字可能是中文也可能是英文 —— 不管界面是哪种语言，都用 `cjk.ttf`
## （fusion-pixel，中英都有）。`term5x7` 只有 85 个字形，写不了任意的名字。
## 字号取 12 的倍数（像素字原生倍数），名字太长就往下退一档。
##
## ## 字是"刻"进去的
##
## 深棕色的字 + 下面一像素的浅色高光 = 凹刻的样子。整块跟着屋里的灯走
## （`set_light`）：灯亮之前牌子是暗的，字也是暗的。

const FONT := preload("res://2d/ui/font/cjk.ttf")
## 小画布多大（像素）。**跟牌面在屏幕上的大小差不多**：牌面投影出来三百多像素宽，
## 画布大太多会被缩小、像素字糊成一团；小了放大又是马赛克。
const VP := Vector2i(512, 104)
## 名字的字号，从大往小试（12 的倍数）
const NAME_SIZES := [60, 48, 36, 24]
const TITLE_SIZE := 24
const PAD := 22
const C_INK := Color(0.13, 0.085, 0.035)
const C_HI := Color(1.0, 0.88, 0.60, 0.40)
const GX := 12
const GY := 4
## 那一道反光扫过去要多久
const GLINT_T := 1.1

var _vp: SubViewport
var _root: Control
var _name: Label
var _title: Label
var _glint: TextureRect
var _mesh: MeshInstance2D
var _glint_t := -1.0


## `corners` = 牌面四角（左上、右上、右下、左下），宿主 Sprite2D 的局部坐标。
func setup(corners: PackedVector2Array) -> void:
	_vp = SubViewport.new()
	_vp.name = "canvas"
	_vp.size = VP
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_root = Control.new()
	_root.size = Vector2(VP)
	_vp.add_child(_root)
	_name = _mk_label()
	_title = _mk_label()
	var fv := FontVariation.new()
	fv.base_font = FONT
	fv.spacing_glyph = 6            # 「C E O」拉开一点，读作头衔不读作缩写
	_title.add_theme_font_override(&"font", fv)
	_title.add_theme_font_size_override(&"font_size", TITLE_SIZE)

	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1.0, 0.97, 0.88, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 8
	_glint = TextureRect.new()
	_glint.texture = gt
	_glint.stretch_mode = TextureRect.STRETCH_SCALE
	_glint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_glint.size = Vector2(70, VP.y * 1.8)
	_glint.pivot_offset = _glint.size * 0.5
	_glint.rotation = deg_to_rad(22.0)
	_glint.visible = false
	_root.add_child(_glint)

	_mesh = MeshInstance2D.new()
	_mesh.name = "face"
	_mesh.mesh = _grid(corners)
	_mesh.texture = _vp.get_texture()
	_mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_mesh)


func _mk_label() -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override(&"font", FONT)
	l.add_theme_color_override(&"font_color", C_INK)
	l.add_theme_color_override(&"font_shadow_color", C_HI)
	l.add_theme_constant_override(&"shadow_offset_x", 0)
	l.add_theme_constant_override(&"shadow_offset_y", 2)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_root.add_child(l)
	return l


## 写字。名字太长就退字号；最小一档还放不下就让 Label 自己裁（不会溢出牌子）。
func set_text(who: String, title: String) -> void:
	var sz: int = NAME_SIZES[NAME_SIZES.size() - 1]
	for s: int in NAME_SIZES:
		if FONT.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x <= VP.x - PAD * 2:
			sz = s
			break
	_name.text = who
	_name.add_theme_font_size_override(&"font_size", sz)
	_name.clip_text = true
	_name.position = Vector2(PAD, 4)
	_name.size = Vector2(VP.x - PAD * 2, VP.y - TITLE_SIZE - 14)
	_title.text = title
	_title.position = Vector2(PAD, VP.y - TITLE_SIZE - 10)
	_title.size = Vector2(VP.x - PAD * 2, TITLE_SIZE + 6)


## 屋里的灯开到几成（0..1），字跟着暗 / 亮。
func set_light(k: float) -> void:
	_mesh.modulate = Color(k, k, k, 1.0)


## 一道反光从左往右扫过牌面（第七句「今晨任命新任董事长」那一下）。
func glint() -> void:
	_glint_t = 0.0
	_glint.visible = true


func _process(delta: float) -> void:
	if _glint_t < 0.0:
		return
	_glint_t += delta
	var u := _glint_t / GLINT_T
	if u >= 1.0:
		_glint_t = -1.0
		_glint.visible = false
		return
	var e := u * u * (3.0 - 2.0 * u)
	_glint.position = Vector2(lerpf(-120.0, VP.x + 40.0, e), -VP.y * 0.4)


# ============================================================================
#  网格
# ============================================================================
## 单位正方形 (u, v) -> 四角围成的四边形（Heckbert 的公式）。
static func _homography(p: PackedVector2Array) -> PackedFloat32Array:
	var x0 := p[0].x
	var y0 := p[0].y
	var x1 := p[1].x
	var y1 := p[1].y
	var x2 := p[2].x
	var y2 := p[2].y
	var x3 := p[3].x
	var y3 := p[3].y
	var sx := x0 - x1 + x2 - x3
	var sy := y0 - y1 + y2 - y3
	var g := 0.0
	var h := 0.0
	if absf(sx) > 1e-6 or absf(sy) > 1e-6:
		var dx1 := x1 - x2
		var dx2 := x3 - x2
		var dy1 := y1 - y2
		var dy2 := y3 - y2
		var den := dx1 * dy2 - dx2 * dy1
		g = (sx * dy2 - dx2 * sy) / den
		h = (dx1 * sy - sx * dy1) / den
	var a := x1 - x0 + g * x1
	var b := x3 - x0 + h * x3
	var d := y1 - y0 + g * y1
	var e := y3 - y0 + h * y3
	return PackedFloat32Array([a, b, x0, d, e, y0, g, h])


static func _map(m: PackedFloat32Array, u: float, v: float) -> Vector2:
	var w := m[6] * u + m[7] * v + 1.0
	return Vector2((m[0] * u + m[1] * v + m[2]) / w, (m[3] * u + m[4] * v + m[5]) / w)


func _grid(corners: PackedVector2Array) -> ArrayMesh:
	var m := _homography(corners)
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in GY + 1:
		for i in GX + 1:
			var u := float(i) / float(GX)
			var v := float(j) / float(GY)
			verts.append(_map(m, u, v))
			uvs.append(Vector2(u, v))
	for j in GY:
		for i in GX:
			var a := j * (GX + 1) + i
			var b := a + 1
			var c := a + GX + 1
			var d := c + 1
			idx.append_array(PackedInt32Array([a, b, d, a, d, c]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
