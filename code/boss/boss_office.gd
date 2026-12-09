extends Control

## agent boss 战 —— **值班室**：扭曲的代码空间 + 两扇门 + 中间一条空走廊
## （用户令 2026-09-11「保安室是扭曲的代码空间 并且有 2 个门和中间一个空走廊」）
##
## 由 `boss_fight._build_ui()` 代码建、挂在 layer 1 的 CanvasLayer 上，铺满屏。**只画和转达点击**，
## 规则全在 `boss_fight.gd`（`fight`）。
##
## ## 画什么
##
##     底         **Blender 渲的** `2d/boss/office.png`（用户令 2026-09-11「场景使用 blender3d 渲染」；
##                `art/script/build_boss_room.py` 出的：字块板排成的大厅、两扇琥珀门洞、正中一条没有门的走廊）
##     字流叠层   `2d/boss/codespace.gdshader` 开 overlay，很淡地飘在底图上 —— 空间还是"活"的；
##                扭曲度 `fight.warp` 跟小时走，切人格那一下 `fight.flash` 从这层闪白
##     门关着     洞口铺满琥珀色的字块（=数据闸门），画在底图上
##     口子上的人  **哪儿都不画**（用户令 2026-09-11「左右门不会显示玩具」「中间也不显示」）—— 谁在门外、
##                谁在走廊、有没有人堵着，值班室这边都看不见。走廊底下原来那行状态（谁堵着 / 谁要进来了 /
##                敞着）和墙的倒计时条也一起删了：那行字点着名，等于把人显示出来
##     两颗门键   借正片值班台那两颗 `ctl_[lr]_door_*`（贴图上就是门），关着 = `_on`
##
## ## 门洞 / 走廊的矩形是 Blender 打印的
##
## `DOOR_L / DOOR_R / CORR_*` 抄的是 `build_boss_room.py` 渲完打印的投影矩形（`_lib.rect_px`）。
## 改了相机或门的位置要重渲、重抄。**别用眼睛在截图上量。**
## 第一版（2026-09-11 上午）门洞和走廊是 `_draw` 画的线框，用户令改成渲染之后删了。

const W := preload("res://code/boss/boss_world.gd")
const SH_CODE := preload("res://2d/boss/codespace.gdshader")
const T_OFFICE := preload("res://2d/boss/office.png")
## 字流叠层多透（0 = 不叠）
const OVERLAY_A := 0.30

const T_DOOR := {
	W.AP_L: {"off": preload("res://2d/ui/button/ctl_l_door_off.png"),
			"off_h": preload("res://2d/ui/button/ctl_l_door_off_hover.png"),
			"on": preload("res://2d/ui/button/ctl_l_door_on.png"),
			"on_h": preload("res://2d/ui/button/ctl_l_door_on_hover.png")},
	W.AP_R: {"off": preload("res://2d/ui/button/ctl_r_door_off.png"),
			"off_h": preload("res://2d/ui/button/ctl_r_door_off_hover.png"),
			"on": preload("res://2d/ui/button/ctl_r_door_on.png"),
			"on_h": preload("res://2d/ui/button/ctl_r_door_on_hover.png")},
}

## 16:9（2026-09-14 用户令「将游戏分辨率写死为 1920x1080」「全部元素也按照 1920x1080 重置」）
const VP := Vector2(2560.0, 1440.0)
## 底图还是 2560x1600 渲的：**上下各裁 80**（整张往上挪 80、底下多出来的 80 露不出来），
## 下面这些照底图量出来的像素一律加 IMG_Y
const IMG := Vector2(2560.0, 1600.0)
const IMG_Y := (VP.y - IMG.y) * 0.5
## 两个门洞和走廊口在底图上的像素矩形 —— **build_boss_room.py 打印的**（@2560x1600）
const DOOR_L := Rect2(170.0, 463.0 + IMG_Y, 471.0, 754.0)
const DOOR_R := Rect2(1919.0, 463.0 + IMG_Y, 471.0, 754.0)
## 走廊口：上沿 / 下沿（渲出来的洞口是正对相机的矩形，上下沿一样宽）
const CORR_TOP := Rect2(968.0, 450.0 + IMG_Y, 623.0, 0.0)
const CORR_BOT := Rect2(972.0, 1115.0 + IMG_Y, 615.0, 0.0)
## 门键：216x88 放大 1.5，贴在门洞底下
const BTN_K := 1.5
const BTN_L := Vector2(242.0, 1250.0 + IMG_Y)
const BTN_R := Vector2(1994.0, 1250.0 + IMG_Y)

const C_INK := Color(0.502, 0.941, 0.847)
const C_AMBER := Color(0.910, 0.659, 0.361)
const C_VOID := Color(0.0, 0.0, 0.0, 0.62)
const SZ_CAP := 28

var fight: Node
var _bg: TextureRect
var _code: ColorRect
## 门洞 / 走廊 / 口子上的人都画在这一层上。**不能画在 self 的 _draw 里**：父节点先画、子节点后画，
## 铺满屏的着色器底（`_bg`）会把父节点画的东西整个盖掉（2026-09-11 第一版就这么白画了一轮）。
var _fg: Control
var _mat: ShaderMaterial
var _btn := {}                  ## ap -> TextureButton
var _cap := {}                  ## ap -> Label（门洞上方的名字）
var _t := 0.0


func _ready() -> void:
	# **不用 FULL_RECT 锚点**：锚点满铺 + 自己再设 size 会被引擎在 _ready 之后盖掉（还报警告）。
	# 这一屏视口就是 VP，直接给数。
	position = Vector2.ZERO
	size = VP
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_bg = TextureRect.new()
	_bg.name = "office_render"
	_bg.texture = T_OFFICE
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.position = Vector2(0.0, IMG_Y)
	_bg.size = IMG
	add_child(_bg)
	_code = ColorRect.new()
	_code.name = "codespace_overlay"
	_code.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_code.position = Vector2.ZERO
	_code.size = VP
	_mat = ShaderMaterial.new()
	_mat.shader = SH_CODE
	_mat.set_shader_parameter("seed", 0.0)
	_mat.set_shader_parameter("density", 40.0)
	_mat.set_shader_parameter("aspect", VP.x / VP.y)
	_mat.set_shader_parameter("gain", 0.9)
	_mat.set_shader_parameter("overlay", 1.0)
	_mat.set_shader_parameter("alpha_mul", OVERLAY_A)
	_code.material = _mat
	add_child(_code)
	_fg = Control.new()
	_fg.name = "fg"
	_fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fg.position = Vector2.ZERO
	_fg.size = VP
	_fg.draw.connect(_draw_fg)
	add_child(_fg)

	for ap in [W.AP_L, W.AP_R]:
		var b := TextureButton.new()
		b.name = "door_%d" % ap
		b.position = BTN_L if ap == W.AP_L else BTN_R
		b.scale = Vector2(BTN_K, BTN_K)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# 不拿键盘焦点：数码屏蔽要狂按空格，按多了的那一下会把拿着焦点的门键按下去（空格 = ui_accept）
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_door.bind(ap))
		add_child(b)
		_btn[ap] = b
	for ap in W.APPROACHES:
		var l := Label.new()
		l.name = "cap_%d" % ap
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_color", C_INK)
		add_child(l)
		_cap[ap] = l

	I18n.locale_changed.connect(_on_locale)
	_on_locale("")


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_c: String) -> void:
	for ap in _cap:
		var l: Label = _cap[ap]
		l.text = tr(W.ap_key(ap))
		I18n.apply_font(l, SZ_CAP)
		var r := _ap_rect(ap)
		l.size = Vector2(r.size.x + 200.0, 0.0)
		l.position = Vector2(r.position.x + r.size.x * 0.5 - l.size.x * 0.5, r.position.y - 64.0)


func _ap_rect(ap: int) -> Rect2:
	match ap:
		W.AP_L: return DOOR_L
		W.AP_R: return DOOR_R
	return Rect2(CORR_TOP.position.x, CORR_TOP.position.y, CORR_TOP.size.x, CORR_BOT.position.y - CORR_TOP.position.y)


func _on_door(ap: int) -> void:
	if fight != null:
		fight.call("toggle_door", ap)


func _process(dt: float) -> void:
	_t += dt
	if fight == null:
		return
	_mat.set_shader_parameter("warp", float(fight.get("warp")))
	_mat.set_shader_parameter("flash", float(fight.get("flash")))
	_mat.set_shader_parameter("accent", W.persona_hue(int(fight.get("shard"))))
	var blackout := bool(fight.get("blackout"))
	_mat.set_shader_parameter("gain", 0.35 if blackout else 0.9)
	# 断电：底图压暗
	_bg.modulate = Color(0.45, 0.5, 0.55, 1.0) if blackout else Color(1, 1, 1, 1)
	for ap in _btn:
		var b: TextureButton = _btn[ap]
		var closed := bool(fight.call("is_door_closed", ap))
		var tex: Dictionary = T_DOOR[ap]
		b.texture_normal = tex["on"] if closed else tex["off"]
		b.texture_hover = tex["on_h"] if closed else tex["off_h"]
		b.texture_pressed = b.texture_hover
		b.disabled = blackout
	_fg.queue_redraw()


func _draw_fg() -> void:
	if fight == null:
		return
	var on := _fg
	# 门洞和走廊本身在底图里（Blender 渲的）。这儿只画**会变的**：关着的闸门、走廊尽头的呼吸。
	# 三个口子上的玩偶一律不画（用户令「左右门不会显示玩具」「中间也不显示」）
	for ap in [W.AP_L, W.AP_R]:
		var r := _ap_rect(ap)
		if bool(fight.call("is_door_closed", ap)):
			_draw_shutter(on, r)
	# 走廊口整块按人格色轻轻呼吸：尽头那块光板是 agent 的，它换人格这里就换色
	var hue := W.persona_hue(int(fight.get("shard")))
	var pulse := 0.5 + 0.5 * sin(_t * 1.7)
	var cr := _ap_rect(W.AP_M)
	on.draw_rect(cr, Color(hue.r, hue.g, hue.b, 0.04 + 0.05 * pulse), true)


## 关着的门：洞口铺满琥珀色字块（数据闸门）。块的明暗按时间哈希，一直在换。
func _draw_shutter(on: Control, r: Rect2) -> void:
	var cw := 36.0
	var ch := 46.0
	var cols := int(r.size.x / cw)
	var rows := int(r.size.y / ch)
	var tick := floorf(_t * 6.0)
	for i in cols:
		for j in rows:
			var h := fposmod(sin(float(i * 13 + j * 7) * 12.9898 + tick * 0.37) * 43758.5453, 1.0)
			var a := 0.35 + 0.55 * h
			var c := C_AMBER
			c.a = a
			var cell := Rect2(r.position + Vector2(i * cw + 4.0, j * ch + 4.0), Vector2(cw - 8.0, ch - 8.0))
			on.draw_rect(cell, c, true)
	on.draw_rect(r, C_AMBER, false, 5.0)
