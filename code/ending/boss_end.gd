extends Node2D

## 老板结局 —— `ending/you are boss.tscn` 的根
##
## 用户令，分两次给的：
##
##     2026-09-09  「点击举报后会跳转一个场景 这个场景有警车的声音和警车的打光 +
##                   黑色背景 并且说明你成功举报了老板 每一句文字是打字机特效 +
##                   点击显示下一句 达成了 老板结局」
##     2026-09-10  「警车停在楼下 并且添加警戒条 + 在黑暗中随机踱步的警察」
##                 「A+B 当字幕点到一半后是 ceo 的办公室 并且有一个 ceo 的牌子写玩家的名字」
##                 「这几个我给的指示全部都要」
##                 「ceo 的办公室切换使用两场景的同时淡入淡出」
##
## ## 两场戏，字幕翻到一半换场
##
##     前一半  门口：主菜单那栋楼（断电），警车开到楼下，警戒带拉起来，
##             警察打着手电在黑地里踱步，警灯的红蓝真的打在楼上
##     后一半  6F CEO 办公室的清晨：天亮了，灯亮起来，桌上的铭牌写着你的名字
##
## 换场是**两场同时淡**（交叉淡化）：门口淡出的同时办公室淡进来，中间不过黑。
##
## ## 画面全是 Blender 渲的，这儿只负责叠和摆（跟自爆结局同一条路）
##
##     底板       2d/gate/gate.png（主菜单那张） + 2d/ending/boom/dark_<层>.png 全开 = 断电的楼
##     警灯 / 车灯  2d/ending/boss/rl_{red,blue,beam}.png   加法图层，按 police_light 的双闪调亮度
##     警车       2d/ending/boss/car/f###.png                逐帧，只有车（带 alpha）
##     警戒带     2d/ending/boss/tape*.png                    本体 + 三张加法光，一起飘
##     警察       2d/ending/boss/cop_{amb,key}.png            图集；`boss_cop.gd` 管走和画
##     深度图     2d/ending/boss/depth.png                    警察被桩 / 椅子 / 带子挡住
##     办公室     2d/ending/boss/office_{dim,lit}.png          灯灭 / 灯亮两张
##     铭牌上的字  `boss_plate.gd`                              运行时写，贴到牌面四角上
##
## 所有像素坐标都从 `2d/ending/boss/layout.json` 读（Blender 那边投影出来的），
## **这儿一个都不手敲**。管线见 `art/script/build_boss_end.py` 文件头。
##
## ## 画面按**句子**排，不按秒排
##
## 字幕是点着翻的，玩家读多快不知道。所以每一拍挂在 `typer.line_started` 上：
##
##     第 2 句  「六条街外，一辆车打开了警灯……」   远处先有红蓝在楼上闪，然后车开进来刹停，
##                                                  警笛响起来、车门两声、四个警察下车
##     第 3 句  「他们先搬走了账本……」             一下暗场（时间过去了）—— 亮起来时警戒带
##                                                  已经拉上、警察散在带子里，楼一层一层亮灯（搜楼）
##     第 4 句  「董事长要求打一个电话……」          六楼那一格灯灭
##     一半     （8 句的第 5 句）                   交叉淡化到办公室，警笛淡掉；过一会儿灯亮起来，
##                                                  镜头慢慢推向铭牌
##     一半+2   「……今晨任命新任董事长」             铭牌上扫过一道反光
##
## 玩家点得比画面快也不会乱：第 3 句的暗场会把还没演完的那些**直接跳到位**
## （车停好、人散开、带子拉上），后面几拍不依赖前面有没有演完。
##
## ## 存档那几件事**不在这儿做主**
##
## 升职、市场局那两封信、记结局，全在 `PlayersData.win_boss()` 里，
## 而且**在切场景之前就已经调过了**（`app_mail._on_send`）。这里再调一次是兜底：
## 那个函数是幂等的，而"直接从编辑器运行这一屏"也会走到这儿。

const LIGHT := preload("res://code/ending/police_light.gd")
const TYPER := preload("res://code/ending/typer.gd")
const END := preload("res://code/endings.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")
const COP := preload("res://code/ending/boss_cop.gd")
const PLATE := preload("res://code/ending/boss_plate.gd")
const TAPE_SH := preload("res://code/ending/boss_tape.gdshader")
const TAPE_ADD_SH := preload("res://code/ending/boss_tape_add.gdshader")

const BG_PATH := "res://2d/gate/gate.png"
const BOOM_DIR := "res://2d/ending/boom/"
const DIR := "res://2d/ending/boss/"

## 警笛（合成的，能无缝循环）/ 警车开到楼下刹停 / 车门。见 art/script/gen_ending_sfx.py。
const S_SIREN := preload("res://audio/ending/police_siren.wav")
const S_ARRIVE := preload("res://audio/ending/police_arrive.wav")
const S_DOOR := preload("res://audio/ending/car_door.wav")
## 警笛是背景，字才是主角。-9 dB 是「听得见但盖不住读字」那一档；停好之后再退一点。
const SIREN_DB := -9.0
const SIREN_PARK_DB := -12.0
const ARRIVE_DB := -5.0
const DOOR_DB := -9.0

const KEY_PRE := "END_BOSS"

# ---------------------------------------------------------------- 节奏（秒）
const FADE_IN := 1.2
## 进来之后先只有楼，隔这么久才出第一句。
const LEAD_IN := 1.7
const FADE_OUT := 1.8
## 第二句一出：车还没进画，楼上先有红蓝在闪（光从画外照过来）—— 多久、闪到几成。
const GLIMMER := 2.2
const GLIMMER_A := 0.30
## 刹停之后：两声车门、四个人下车（秒，从刹停那一刻算）。
const DOOR_AT := [0.40, 0.95]
const COP_AT := [0.30, 0.55, 1.05, 1.30]
## 第三句那一下暗场：压黑多久、黑着停多久、亮回来多久、压到多黑。
const DIP_IN := 0.35
const DIP_HOLD := 0.18
const DIP_OUT := 0.60
const DIP_A := 0.90
## 搜楼：一层隔多久亮一层 / 每层亮起来多久
const FLOOR_STEP := 0.75
const FLOOR_FADE := 0.55
## 第四句：六楼灭灯前等多久 / 灭多久
const CHAIR_WAIT := 0.8
const CHAIR_FADE := 0.9
## 换场：交叉淡化多久；淡完多久灯亮 / 灯亮用多久
const CROSS := 2.8
const LIGHTS_WAIT := 1.3
const LIGHTS_UP := 1.5
## 镜头推向铭牌：用多久推到多大
const PUSH_T := 28.0
const PUSH_Z := 1.16
## 字幕摆多高（占屏幕高的比例）。**两场都放在画面顶上**：
##   · 门口那一场，打字机默认的 0.62 压在门头招牌和一二层立面上 —— 警灯照得最红的
##     正是那一片，车、带子、警察又全在底下 250 像素里，字幕放顶上一样都不挡；
##   · 办公室那一场，0.62 正好压在桌上那块铭牌上（牌子在画面 62%~66% 高）。
## 两场同一个高度，换场的时候字幕不跳。
const TEXT_Y := 0.075

# ---------------------------------------------------------------- 画面
## 底板比视口大多少（留给飘移）。主菜单是 1.04。
const OVERSCAN := 1.035
## 门口镜头的轻微飘移（视口像素 / 一圈几秒）。不晃 8 字 —— 这一场是站在街对面看，不是爆炸。
const DRIFT_X := 12.0
const DRIFT_Y := 6.0
const DRIFT_T := 13.0
## 灯排上那两团光晕（底板像素）
const GLOW_CORE := 30.0
const GLOW_HALO := 150.0
const C_RED := Color(1.0, 0.12, 0.10)
const C_BLUE := Color(0.22, 0.40, 1.0)
## 警察身上被警灯照到多少：强度 / 离车多远衰减到一半（米）
const COP_KEY := 1.6
const COP_FALL := 8.0
const COP_AMB := 1.0
## 警察人数和活动区（layout 的 zones）
## 两个在警戒带前片（离镜头近、看得清；左右各一片，不许都挤到一边去）、
## 一个在台阶前（在搜楼的样子）、一个在带子外守着车 —— 见 build_boss_end.ZONES。
const COP_ZONES := ["front_l", "front_r", "back", "outside"]

# ---------------------------------------------------------------- 给 boss_cop.gd 用的
var cop_meta: Dictionary = {}
var cop_amb: Texture2D
var cop_key: Texture2D
var depth_tex: Texture2D
var depth_rect := Vector4(0, 0, 1, 1)
var depth_step := 0.25
var obstacles: Array = []
var cops: Array[Node2D] = []
var half := Vector2(1440, 900)
var cam_pos := Vector3.ZERO
var tape_on := 0.0
var cop_amb_gain := COP_AMB

# ---------------------------------------------------------------- 内部
var _lay: Dictionary = {}
var _cam_r: Array[Vector3] = []
var _cam_f := 1.0
var _cam_cx := 1440.0
var _cam_cy := 900.0
var _bar_w := Vector2.ZERO

var _ext: Node2D
var _bg: Sprite2D
var _home := Vector2.ZERO
var _dark: Array[Sprite2D] = []
var _dark_names: Array[String] = []
var _dark_tw: Array = []
var _rl: Dictionary = {}                ## beam / red / blue -> Sprite2D
var _tape: Sprite2D
var _tape_rl: Dictionary = {}
var _car: Sprite2D
var _car_tex: Array[Texture2D] = []
var _car_frames: Array = []
var _car_fps := 24.0
var _car_stop_t := 2.7
var _car_last := 0
var _glow: Array[Sprite2D] = []         ## 红核 / 红晕 / 蓝核 / 蓝晕
var _g_cops: Node2D

var _office: Node2D
var _ob: Sprite2D
var _olit: Sprite2D
var _plate: Node2D
var _plate_c := Vector2.ZERO
var _plate_lum := Vector2(0.4, 1.0)     ## 灯灭 / 灯亮时铭牌那一块多亮
var _lit_a := 0.0

var _dip: ColorRect
var _siren: AudioStreamPlayer
var _arrive: AudioStreamPlayer
var _door: AudioStreamPlayer
var _typer: CanvasLayer

var _t := 0.0
var _raid := 0.0                        ## 警灯照在楼上开到几成
var _beam := 0.0                        ## 车灯
var _tape_a := 0.0
var _glimmer_t := -1.0
var _car_t := -1.0
var _parked := false
var _park_t := -1.0                     ## 停好之后过了多久（车门 / 下车按它排）
var _doors_done := 0
var _cops_out := 0
var _cross := 0.0
var _push_t := -1.0
var _half_at := 4
var _leaving := false


func _ready() -> void:
	# 兜底，见文件头。已经记过结局就一个字节都不动。
	PlayersData.win_boss()

	_lay = _json(DIR + "layout.json")
	_read_cam()
	_build_ext()
	_build_office()
	_build_dip()
	_build_audio()

	_typer = TYPER.new()
	_typer.name = "typer"
	add_child(_typer)
	_typer.finished.connect(_on_done)
	_typer.line_started.connect(_on_line)
	_typer.call("set_y_ratio", TEXT_Y)

	get_viewport().size_changed.connect(_fit)
	_fit()
	SCENE_FADE.play(self, FADE_IN)
	await get_tree().create_timer(LEAD_IN).timeout
	if not is_inside_tree():
		return
	var lines: PackedStringArray = END.lines(KEY_PRE)
	_half_at = maxi(1, int(floor(float(lines.size()) * 0.5)))
	_typer.call("play", lines)


static func _json(p: String) -> Dictionary:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		push_warning("boss: 没有 %s —— 先跑 art/script/post_boss_end.py" % p)
		return {}
	var v: Variant = JSON.parse_string(f.get_as_text())
	return v if v is Dictionary else {}


static func _tex(p: String) -> Texture2D:
	if not ResourceLoader.exists(p):
		push_warning("boss: 没有 %s" % p)
		return null
	return load(p) as Texture2D


static func _r(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


# ============================================================================
#  相机：世界坐标 -> 底板像素（给警察用）
# ============================================================================
func _read_cam() -> void:
	var c: Dictionary = _lay.get("cam", {})
	if c.is_empty():
		return
	var cc: Array = c["C"]
	cam_pos = Vector3(float(cc[0]), float(cc[1]), float(cc[2]))
	for row: Array in c["R"]:
		_cam_r.append(Vector3(float(row[0]), float(row[1]), float(row[2])))
	_cam_f = float(c["f"])
	_cam_cx = float(c["cx"])
	_cam_cy = float(c["cy"])
	var br: Array = (_lay.get("bar", {}) as Dictionary).get("red", [0, 0, 0])
	_bar_w = Vector2(float(br[0]), float(br[1]))
	obstacles = _lay.get("obstacles", [])


## 世界坐标（米）投影到底板像素（左上原点）。跟 build_boss_end.cam_export 同一个针孔模型。
func project(p: Vector3) -> Vector2:
	if _cam_r.size() < 3:
		return Vector2.ZERO
	var d := p - cam_pos
	var x := _cam_r[0].dot(d)
	var y := _cam_r[1].dot(d)
	var z := _cam_r[2].dot(d)
	if z > -0.01:
		z = -0.01
	return Vector2(_cam_cx + _cam_f * x / -z, _cam_cy - _cam_f * y / -z)


## 这个位置上的警察被警灯（+ 车灯）照成什么颜色。
func light_at(w: Vector2) -> Color:
	var d := w.distance_to(_bar_w) / COP_FALL
	var fall := 1.0 / (1.0 + d * d)
	var rb := LIGHT.pair(_t)
	var k := _raid * fall * COP_KEY
	var c := C_RED * (rb.x * k) + C_BLUE * (rb.y * k)
	# 车灯朝着广场左前方打：站在车头前面那一片的人多一层暖白
	c += Color(1.0, 0.95, 0.85) * (_beam * fall * 0.35)
	return Color(c.r, c.g, c.b, 1.0)


# ============================================================================
#  门口
# ============================================================================
func _build_ext() -> void:
	_ext = Node2D.new()
	_ext.name = "street"
	add_child(_ext)
	_bg = Sprite2D.new()
	_bg.name = "bg"
	_bg.centered = true
	_bg.texture = _tex(BG_PATH)
	_ext.add_child(_bg)
	if _bg.texture != null:
		half = Vector2(_bg.texture.get_size()) * 0.5
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# ---- 楼断电：自爆结局那几张"灭"图层全开
	var g_dark := _group("dark")
	var boom := _json(BOOM_DIR + "layout.json")
	for d: Dictionary in boom.get("floors", []):
		var s := _sprite(g_dark, BOOM_DIR + String(d["dark"]), _r(d["rect"]))
		_dark.append(s)
		_dark_names.append(String(d["name"]))
		_dark_tw.append(null)

	# ---- 警灯 / 车灯打在楼上（加法）
	var g_light := _group("light")
	var li: Dictionary = _lay.get("light", {})
	for nm in ["beam", "red", "blue"]:
		if not li.has(nm):
			continue
		var e: Dictionary = li[nm]
		var s := _sprite(g_light, DIR + String(e["file"]), _r(e["rect"]))
		s.material = add
		s.modulate.a = 0.0
		_rl[nm] = s

	# ---- 警戒带：本体 + 三张加法光，四层同一个飘法
	var g_tape := _group("tape")
	var tp: Dictionary = _lay.get("tape", {})
	if not tp.is_empty():
		var rect := _r(tp["rect"])
		var posts := _post_xs(rect)
		_tape = _sprite(g_tape, DIR + String(tp["base"]), rect)
		_tape.material = _tape_mat(TAPE_SH, posts)
		_tape.modulate.a = 0.0
		var tl: Dictionary = tp.get("light", {})
		for nm: String in tl:
			var s := _sprite(g_tape, DIR + String(tl[nm]), rect)
			s.material = _tape_mat(TAPE_ADD_SH, posts)
			s.modulate.a = 0.0
			_tape_rl[nm] = s

	# ---- 警察
	_g_cops = _group("cops")
	var cm: Dictionary = _lay.get("cop", {})
	var dp: Dictionary = _lay.get("depth", {})
	if not cm.is_empty() and not dp.is_empty():
		cop_meta = cm
		cop_amb = _tex(DIR + String(cm["amb"]))
		cop_key = _tex(DIR + String(cm["key"]))
		depth_tex = _tex(DIR + String(dp["file"]))
		var dr := _r(dp["rect"])
		depth_rect = Vector4(dr.position.x, dr.position.y, dr.size.x, dr.size.y)
		depth_step = float(dp.get("scale", 0.25))
		var zones: Dictionary = _lay.get("zones", {})
		for i in COP_ZONES.size():
			var z: Array = zones.get(COP_ZONES[i], [0, 1, 0, 1])
			var c: Node2D = COP.new()
			c.name = "cop%d" % i
			_g_cops.add_child(c)
			c.call("setup", self, Rect2(float(z[0]), float(z[2]),
					float(z[1]) - float(z[0]), float(z[3]) - float(z[2])), 910 + i * 37)
			cops.append(c)

	# ---- 警车 + 灯排上的光晕
	var g_car := _group("car")
	var cr: Dictionary = _lay.get("car", {})
	_car = Sprite2D.new()
	_car.name = "car"
	_car.visible = false
	g_car.add_child(_car)
	if not cr.is_empty():
		_car_fps = float(cr["fps"])
		_car_frames = cr["frames"]
		_car_last = int(cr["last"])
		var park: Array = cr["park"]
		for f: Dictionary in _car_frames:
			_car_tex.append(_tex(DIR + String(f["file"])))
		# 刹停那一帧 = 第一帧落在停车位上的（之后几帧是回弹）
		_car_stop_t = float(_car_last) / _car_fps
		for f: Dictionary in _car_frames:
			var rect_pose: Array = f.get("pose", [])
			if rect_pose.is_empty():
				continue
			if absf(float(rect_pose[0]) - float(park[0])) < 0.002 \
					and absf(float(rect_pose[1]) - float(park[1])) < 0.002:
				_car_stop_t = float(int(f["i"])) / _car_fps
				break
	var glow := _radial_tex()
	for spec in [[C_RED, GLOW_CORE], [C_RED, GLOW_HALO], [C_BLUE, GLOW_CORE], [C_BLUE, GLOW_HALO]]:
		var s := Sprite2D.new()
		s.texture = glow
		s.material = add
		var col: Color = spec[0]
		s.modulate = Color(col.r, col.g, col.b, 0.0)
		s.scale = Vector2.ONE * float(spec[1]) / 64.0
		g_car.add_child(s)
		_glow.append(s)


func _group(nm: String) -> Node2D:
	var n := Node2D.new()
	n.name = nm
	_bg.add_child(n)
	return n


## 一块图层：按 rect（底板像素）摆到底板上。
func _sprite(host: Node2D, path: String, rect: Rect2) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = true
	s.texture = _tex(path)
	s.position = rect.get_center() - half
	host.add_child(s)
	return s


## 每根桩在带子那张图上的 x（像素）—— 飘的时候桩上不动。
func _post_xs(rect: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var posts: Dictionary = _lay.get("posts", {})
	for k: String in posts:
		var p: Array = posts[k]
		var px := project(Vector3(float(p[0]), float(p[1]), 0.98))
		out.append(px.x - rect.position.x)
	return out


func _tape_mat(sh: Shader, posts: PackedFloat32Array) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	var arr := PackedFloat32Array()
	arr.resize(12)
	for i in mini(12, posts.size()):
		arr[i] = posts[i]
	m.set_shader_parameter(&"posts", arr)
	m.set_shader_parameter(&"post_n", mini(12, posts.size()))
	return m


static func _radial_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t


# ============================================================================
#  办公室
# ============================================================================
func _build_office() -> void:
	_office = Node2D.new()
	_office.name = "office"
	_office.visible = false
	_office.modulate.a = 0.0
	add_child(_office)
	var of: Dictionary = _lay.get("office", {})
	_ob = Sprite2D.new()
	_ob.name = "dim"
	_ob.centered = true
	_office.add_child(_ob)
	_olit = Sprite2D.new()
	_olit.name = "lit"
	_olit.centered = true
	_olit.modulate.a = 0.0
	_ob.add_child(_olit)
	if of.is_empty():
		return
	_ob.texture = _tex(DIR + String(of["dim"]))
	_olit.texture = _tex(DIR + String(of["lit"]))
	var oh := Vector2(_ob.texture.get_size()) * 0.5 if _ob.texture != null else half
	var pts := PackedVector2Array()
	for p: Array in of["plate"]:
		pts.append(Vector2(float(p[0]), float(p[1])) - oh)
	_plate_c = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25
	var lum: Dictionary = of.get("plate_lum", {})
	_plate_lum = Vector2(float(lum.get("dim", 0.4)), float(lum.get("lit", 1.0)))
	_plate = PLATE.new()
	_plate.name = "plate"
	_ob.add_child(_plate)
	_plate.call("setup", pts)
	_plate.call("set_text", PlayersData.player_name(), tr("END_BOSS_PLATE"))
	_plate.call("set_light", _plate_k(0.0))
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_c: String) -> void:
	if _plate != null:
		_plate.call("set_text", PlayersData.player_name(), tr("END_BOSS_PLATE"))


## 灯开到 `a` 成时铭牌上的字该多亮：按两张图上牌面那一块的实测亮度比。
func _plate_k(a: float) -> float:
	var dim := clampf(_plate_lum.x / maxf(0.01, _plate_lum.y), 0.25, 1.0)
	return lerpf(dim, 1.0, a)


# ============================================================================
#  其他
# ============================================================================
func _build_dip() -> void:
	var lay := CanvasLayer.new()
	lay.name = "dip"
	lay.layer = 50                  # 压在画面上、字幕（96）之下
	add_child(lay)
	_dip = ColorRect.new()
	_dip.color = Color(0, 0, 0, 0)
	_dip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dip.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(_dip)


func _build_audio() -> void:
	_siren = AudioStreamPlayer.new()
	_siren.name = "siren"
	# **在这儿开循环，不改 .import**（同 Global._loop_bgm_streams）。
	# `loop_end` 不能是 0 —— 0 是空区间，流一开始就走完了（2026-09-10 抓到的）。
	# 导入后的 wav 是 QOA 压缩的，帧数要用时长 x 采样率算。
	var st := S_SIREN.duplicate() as AudioStreamWAV
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.get_length() * st.mix_rate)
	_siren.stream = st
	_siren.volume_db = -60.0
	add_child(_siren)
	_arrive = AudioStreamPlayer.new()
	_arrive.name = "arrive"
	_arrive.stream = S_ARRIVE
	_arrive.volume_db = ARRIVE_DB
	add_child(_arrive)
	_door = AudioStreamPlayer.new()
	_door.name = "door"
	_door.stream = S_DOOR
	_door.volume_db = DOOR_DB
	_door.max_polyphony = 2
	add_child(_door)


func _fit() -> void:
	var vp := Vector2(get_viewport().get_visible_rect().size)
	if vp.x <= 0.0:
		return
	# 暗场那块**自己量尺寸**：挂在 CanvasLayer 底下光靠锚点，SubViewport 里是 0x0
	# （b2 那一屏的闪光就这么没画出来过，见 agent_void._layout）
	_dip.position = Vector2.ZERO
	_dip.size = vp
	var k: float = maxf(vp.x / (half.x * 2.0), vp.y / (half.y * 2.0))
	_bg.scale = Vector2.ONE * k * OVERSCAN
	_home = vp * 0.5
	_bg.position = _home
	_fit_office(1.0 if _push_t < 0.0 else _push_z())


## 办公室那张图：铺满视口，再按推镜的倍数放大，**始终把图边挡在画外**。
func _fit_office(z: float) -> void:
	if _ob == null or _ob.texture == null:
		return
	var vp := Vector2(get_viewport().get_visible_rect().size)
	var oh := Vector2(_ob.texture.get_size()) * 0.5
	var k: float = maxf(vp.x / (oh.x * 2.0), vp.y / (oh.y * 2.0)) * z
	_ob.scale = Vector2(k, k)
	# 推的时候视线中心从画面正中往铭牌那边挪一点（挪 35%），推到最后铭牌更靠近正中
	var u := clampf((z - 1.0) / maxf(0.001, PUSH_Z - 1.0), 0.0, 1.0)
	var focus := _plate_c * 0.35 * u
	var pos := vp * 0.5 - focus * k
	# 夹住：图的四条边都不能进画
	var ex := oh * k
	pos.x = clampf(pos.x, vp.x - ex.x, ex.x)
	pos.y = clampf(pos.y, vp.y - ex.y, ex.y)
	_ob.position = pos


func _push_z() -> float:
	var u := clampf(_push_t / PUSH_T, 0.0, 1.0)
	return 1.0 + (PUSH_Z - 1.0) * (1.0 - pow(1.0 - u, 2.2))


# ============================================================================
#  每帧
# ============================================================================
func _process(delta: float) -> void:
	_t += delta
	if _ext.visible:
		_bg.position = _home + Vector2(sin(TAU * _t / DRIFT_T) * DRIFT_X,
				sin(2.0 * TAU * _t / DRIFT_T) * DRIFT_Y)
		_step_arrival(delta)
		_step_lights()
		tape_on = _tape_a
		var order: Array = cops.duplicate()
		for c: Node2D in cops:
			c.call("step", delta)
		# 远的先画：按离镜头的距离排子节点顺序
		order.sort_custom(func(a: Node2D, b: Node2D) -> bool:
			return float(a.call("depth")) > float(b.call("depth")))
		for i in order.size():
			_g_cops.move_child(order[i], i)
	if _push_t >= 0.0:
		_push_t += delta
		_fit_office(_push_z())


## 第二句之后的那一段：远处先闪 -> 车开进来 -> 刹停 -> 车门 -> 下车。
func _step_arrival(delta: float) -> void:
	if _glimmer_t >= 0.0 and _car_t < 0.0:
		_glimmer_t += delta
		_raid = GLIMMER_A * smoothstep(0.0, GLIMMER, _glimmer_t)
		if _glimmer_t >= GLIMMER:
			_start_car()
	if _car_t >= 0.0:
		_car_t += delta
		_show_car(int(_car_t * _car_fps))
		var prog := clampf(_car_t / maxf(0.01, _car_stop_t), 0.0, 1.0)
		_raid = maxf(_raid, lerpf(GLIMMER_A, 1.0, smoothstep(0.0, 1.0, prog)))
		_beam = maxf(_beam, smoothstep(0.55, 1.0, prog))
		if not _parked and _car_t >= _car_stop_t:
			_parked = true
			_park_t = 0.0
			var tw := create_tween()
			tw.tween_property(_siren, "volume_db", SIREN_PARK_DB, 2.0)
	if _park_t >= 0.0:
		_park_t += delta
		while _doors_done < DOOR_AT.size() and _park_t >= float(DOOR_AT[_doors_done]):
			_door.play()
			_doors_done += 1
		while _cops_out < COP_AT.size() and _cops_out < cops.size() \
				and _park_t >= float(COP_AT[_cops_out]):
			_spawn_cop(_cops_out)
			_cops_out += 1


## 车开进来：警笛从远处拉起来 + 引擎刹车声。`quiet` = 暗场里直接跳到位的那种，
## 只要警笛（停好的音量），不要"开进来"那一段声音 —— 车已经停在那儿了。
func _start_car(quiet := false) -> void:
	_car_t = 0.0
	if quiet:
		_siren.volume_db = SIREN_PARK_DB
		_siren.play()
		return
	_siren.volume_db = -30.0
	_siren.play()
	var tw := create_tween()
	tw.tween_property(_siren, "volume_db", SIREN_DB, 1.0)
	_arrive.play()


func _spawn_cop(i: int) -> void:
	var doors: Array = _lay.get("doors", [])
	if doors.is_empty():
		cops[i].call("place")
		return
	var d: Array = doors[i % doors.size()]
	cops[i].call("spawn", Vector2(float(d[0]), float(d[1])))


## 显示第 `fi` 帧（按帧号；还没进画就藏着，过了最后一帧就停在最后一帧）。
func _show_car(fi: int) -> void:
	if _car_frames.is_empty():
		return
	var first := int((_car_frames[0] as Dictionary)["i"])
	if fi < first:
		_car.visible = false
		return
	var k := 0
	for j in _car_frames.size():
		if int((_car_frames[j] as Dictionary)["i"]) <= fi:
			k = j
		else:
			break
	var f: Dictionary = _car_frames[k]
	_car.texture = _car_tex[k]
	_car.scale = Vector2.ONE * float(f.get("scale", 1.0))
	_car.position = _r(f["rect"]).get_center() - half
	_car.visible = true
	var br: Array = f["bar_r"]
	var bb: Array = f["bar_b"]
	var pr := Vector2(float(br[0]), float(br[1])) - half
	var pb := Vector2(float(bb[0]), float(bb[1])) - half
	_glow[0].position = pr
	_glow[1].position = pr
	_glow[2].position = pb
	_glow[3].position = pb


func _step_lights() -> void:
	var rb := LIGHT.pair(_t)
	var on := _car.visible
	if _rl.has("red"):
		(_rl["red"] as Sprite2D).modulate.a = rb.x * _raid
	if _rl.has("blue"):
		(_rl["blue"] as Sprite2D).modulate.a = rb.y * _raid
	if _rl.has("beam"):
		(_rl["beam"] as Sprite2D).modulate.a = _beam
	if _tape != null:
		_tape.modulate.a = _tape_a
		if _tape_rl.has("red"):
			(_tape_rl["red"] as Sprite2D).modulate.a = rb.x * _raid * _tape_a
		if _tape_rl.has("blue"):
			(_tape_rl["blue"] as Sprite2D).modulate.a = rb.y * _raid * _tape_a
		if _tape_rl.has("beam"):
			(_tape_rl["beam"] as Sprite2D).modulate.a = _beam * _tape_a
	# 透明到看不见的图层**别画**：断电那七层亮灯之后全是 0、车灯那层车来之前是 0，
	# 可 alpha=0 的精灵照样按整张图的面积去填 —— 这一屏十几张大图层叠着，
	# 集显上那几张白填的就是好几帧。
	for s: Sprite2D in _dark:
		s.visible = s.modulate.a > 0.004
	for s: Sprite2D in _rl.values():
		s.visible = s.modulate.a > 0.004
	if _tape != null:
		_tape.visible = _tape_a > 0.004
		for s: Sprite2D in _tape_rl.values():
			s.visible = s.modulate.a > 0.004
	var g := 1.0 if on else 0.0
	_glow[0].modulate.a = rb.x * g
	_glow[1].modulate.a = rb.x * 0.45 * g
	_glow[2].modulate.a = rb.y * g
	_glow[3].modulate.a = rb.y * 0.45 * g


# ============================================================================
#  拍子（挂在字幕的 line_started 上）
# ============================================================================
func _on_line(i: int) -> void:
	if i == _half_at:
		_beat_office()
	elif i == _half_at + 2 and _plate != null:
		_plate.call("glint")
	elif i < _half_at:
		match i:
			1:
				_glimmer_t = 0.0
			2:
				_beat_later()
			3:
				_beat_chair()


## 第三句：暗一下（时间过去了），亮回来时一切到位，然后一层一层亮灯。
func _beat_later() -> void:
	var tw := create_tween()
	tw.tween_property(_dip, "color:a", DIP_A, DIP_IN)
	tw.tween_callback(_skip_ahead)
	tw.tween_interval(DIP_HOLD)
	tw.tween_property(_dip, "color:a", 0.0, DIP_OUT)
	tw.tween_callback(_floors_up)


## 暗场里把还没演完的全部跳到位：车停好、人散开、带子拉上。
func _skip_ahead() -> void:
	if _car_t < 0.0:
		_start_car(true)
	_glimmer_t = GLIMMER
	_car_t = maxf(_car_t, float(_car_last) / _car_fps + 0.01)
	_show_car(_car_last)
	_raid = 1.0
	_beam = 1.0
	if not _parked:
		_parked = true
		_siren.volume_db = SIREN_PARK_DB
	_park_t = maxf(_park_t, 10.0)
	_doors_done = DOOR_AT.size()
	for c: Node2D in cops:
		if not c.visible or not bool(c.call("in_zone")):
			c.call("place")
	_cops_out = cops.size()
	_tape_a = 1.0


func _floors_up() -> void:
	for k in _dark.size():
		_fade_dark(k, 0.0, float(k) * FLOOR_STEP, FLOOR_FADE, true)


## 一层楼的"灭"图层淡到 `to`。`flick` = 日光灯起辉那两下。
func _fade_dark(k: int, to: float, wait: float, dur: float, flick: bool) -> void:
	var old: Variant = _dark_tw[k]
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var s := _dark[k]
	var tw := create_tween()
	if wait > 0.0:
		tw.tween_interval(wait)
	if flick:
		tw.tween_property(s, "modulate:a", 0.35, 0.05)
		tw.tween_property(s, "modulate:a", 0.95, 0.07)
		tw.tween_property(s, "modulate:a", 0.25, 0.05)
		tw.tween_property(s, "modulate:a", 0.85, 0.09)
	tw.tween_property(s, "modulate:a", to, dur)
	_dark_tw[k] = tw


## 第四句：六楼那一格灯灭（董事长被带走了）。
func _beat_chair() -> void:
	var k := _dark_names.find("6F")
	if k >= 0:
		_fade_dark(k, 1.0, CHAIR_WAIT, CHAIR_FADE, false)


## 一半：换到 CEO 办公室。**两场同时淡**（用户令）。
func _beat_office() -> void:
	if _office.visible:
		return
	_skip_ahead()
	_office.visible = true
	_push_t = 0.0
	_fit_office(1.0)
	var tw := create_tween()
	tw.tween_method(_set_cross, 0.0, 1.0, CROSS)
	tw.tween_interval(LIGHTS_WAIT)
	tw.tween_method(_set_lit, 0.0, 1.0, LIGHTS_UP)
	var ts := create_tween()
	ts.tween_property(_siren, "volume_db", -60.0, CROSS + 0.6)
	ts.tween_callback(_siren.stop)


## 交叉淡化：办公室 0 -> 1 的同时门口 1 -> 0。门口按 1 - a² 走，
## 中段两场加起来不掉亮（两边都线性的话正中间只剩七成五，读作"过了一下黑"）。
func _set_cross(a: float) -> void:
	_cross = a
	_office.modulate.a = a
	_ext.modulate.a = 1.0 - a * a
	if a >= 1.0:
		_ext.visible = false


## 灯亮起来：先闪两下（日光灯起辉），再稳稳亮上去。
func _set_lit(a: float) -> void:
	var v := 0.0
	if a < 0.22:
		v = 0.55 if fmod(a * 36.0, 2.0) < 1.0 else 0.12
	else:
		v = smoothstep(0.22, 1.0, a)
	_lit_a = v
	_olit.modulate.a = v
	if _plate != null:
		_plate.call("set_light", _plate_k(v))


## 最后一句翻完了。声音跟着黑幕一起淡。
func _on_done() -> void:
	if _leaving:
		return
	_leaving = true
	if _siren.playing:
		var tw := create_tween()
		tw.tween_property(_siren, "volume_db", -60.0, FADE_OUT)
	await SCENE_FADE.play_out(self, FADE_OUT)
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(
			String((END.of(END.BOSS) as Dictionary)["back"]))


# ============================================================================
#  给探针用的
# ============================================================================
## 现在演到哪一拍了（探针按它等 / 核）。
func state() -> Dictionary:
	return {"t": _t, "raid": _raid, "beam": _beam, "tape": _tape_a,
			"car_t": _car_t, "parked": _parked, "cops": _cops_out,
			"cross": _cross, "lit": _lit_a, "office": _office.visible,
			"street": _ext.visible}
