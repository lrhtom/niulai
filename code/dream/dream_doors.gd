extends Control

## 挂在 dream_you_are_niulai_ma.tscn 的 `hud/doors` 上 —— **出口按钮**
##
## 结构照抄 `code/floor5/f5_doors.gd`（读 rooms.json、运行时生成、
## 每帧投影到屏幕空间），三处不一样：
##
##   1. **没有锁**。B1 这一层在梦里没有权限门 —— 她是玩偶，不刷卡。
##   2. **多一类出口：风管**。**蓝色**（用户令 2026-09-05），标记也小一档 ——
##      那是个爬进去的洞，不是一扇门。
##   3. **多一类出口：值班室**。锈红，全作只在"别过去 / 你从这儿来 /
##      你要去这儿"上用它。走到它这一梦就结束了。
##
## ## 位置是每帧投影出来的
##
## 门在全景图上的像素在 `rooms.json` 里（渲染时实测）。换算成屏幕坐标要过两道：
##
##     bg 局部 = 全景像素 - 全景尺寸/2          （bg 是居中的 Sprite2D）
##     屏幕    = 画布变换 * (bg 变换 * bg 局部)
##
## **每帧算**，不缓存 —— 相机一直在转，缓存下来就慢一帧，读起来像按钮在抖。
##
## ## 横向位置是**渲染时实测**的，不是推的
##
## `art/script/b1_doors.py` 按路网在每间屋的墙上摆真的门（`door_set`）和风口，
## `build_b1_pano.py` 渲全景时顺手把每扇门投影成像素写进 `_shots.json`。
## 所以按钮落点跟画面里那扇门是**同一个东西**，不存在"对不对得上"的问题。
## （2026-09-05 之前是拿平面图方位推的，而那张图跟这 11 间手写的 3D 场景
##   本来就对不上 —— 图上机厅四面是屋、3D 里它有整面临街玻璃。）

## 标记贴图借 4F 那两张（`2d/f4/door_mark*.png`），跟 5F 同一个理由：
## 两层的门在画面里长得一样 —— 一个竖着的黑洞 + 一圈门套。
const T_MARK := preload("res://2d/f4/door_mark.png")
const T_MARK_HOVER := preload("res://2d/f4/door_mark_hover.png")

## 按钮多大（屏幕像素）。**是屏幕像素不是全景像素** —— 挂在 CanvasLayer 上，
## 不受 bg 的 scale 影响。
const SIZE := 112.0
## 风管口小一档：管子净宽 1.05 m、净高 0.92 m，比这层任何一扇门都小得多。
## 标记跟洞差太多就飘在洞外面了（5F 那条注释是同一件事）。
const SIZE_VENT := 76.0

const A_IDLE := 0.72
const A_HOVER := 1.0

## ---- 鼠标压着的那个门牌**高亮 + 大一点**（用户令 2026-09-06）----
##
##     「玩家的鼠标对着哪个 哪个文字就高亮+变大一点」
##
## 在这之前"鼠标压着哪个"只体现在**标记**上（换 hover 贴图 + 提亮）——
## 可玩家读的是**名字**，眼睛落在字上，标记那点变化在余光里。字自己动一下，
## 才是"我指着的是这一个"。
##
## 跟右边那份「可到达」清单是**同一套反馈**（`dream_hud._paint_reach`）：
## 指着门标，右边对应那行也跟着亮 + 变大。两处一起动，玩家才把
## "画面里那个洞"和"右边那行字"对上。
##
## **从字的中心放大**（`pivot_offset` 放中心）：门牌是居中对齐的，
## 从左上角放大会让字往右下甩出去，看着像掉了。
const CAP_HOT_K := 1.18         ## 压着的时候放多大
const CAP_HOT_EASE := 16.0      ## 亮/灭的跟随速度，要干脆
## 高亮不是"换个颜色"，是**往白里提**：三类出口各有各的色（琥珀 / 蓝 / 锈红），
## 换成同一个高亮色会把"这是哪一类"这条信息抹掉。
const CAP_HOT_MIX := 0.55

const CAP_SIZE := 22
## 房间用琥珀（跟 2F/3F/4F/5F 同一套）。
const C_CAP := Color(0.910, 0.659, 0.361)
## 风管口用**蓝色**（用户令 2026-09-05：「管道通向使用蓝色 按钮」）。
##
## 这一屏上三类出口靠颜色分：
##     琥珀  普通房门        —— 跟 2F/3F/4F/5F 一整套界面同色
##     蓝    钻管子          —— 全作只有这儿用蓝，一眼跟房门分开
##     锈红  值班室（目标）  —— 跟地图上那一格同色
## 蓝比琥珀"冷"，正好对上管子里那套红外补光的调子；而且它跟琥珀是补色，
## 在同一屏里同时出现时最不容易看混（暗场里区分度比明度差更靠得住）。
##
## **地图上的管子仍然是琥珀**（`gen_map.VENT`）——那是"这栋楼的图纸"，
## 跟"你现在能钻的那个洞"是两件事，没必要跟着改。
## **这三个数在 `code/dream/dream_hud.gd` 也抄了一份**（右边那份「可到达」清单
## 要跟门标同色 —— 用户令 2026-09-06「通风管使用蓝色显示」）。改色要改两处。
const C_VENT := Color(0.40, 0.70, 1.00)
## 值班室用锈红，跟地图上那一格同一个色（`gen_map.RED`）。
const C_TARGET := Color(208.0 / 255.0, 96.0 / 255.0, 74.0 / 255.0)

## ---- 门关着的时候，值班室那颗按钮**明写着进不去**（用户令 2026-09-06）----
##
##     「关门的时候 值班室进入按钮会显示无法进入」
##
## 在这之前，"门关着"这件事只有**点下去之后**才知道（`dream_floor.denied`
## 弹一句 `DRM_LOCKED`）。可这一梦里门是**你自己站过去才关的**
## （`dream_guard._sync_doors`）—— 站到门口那一瞬门就锁了，玩家却要再点一下
## 才被告知。那一下白点在这一层是很贵的：它是六分钟里唯一通向结局的那颗按钮。
##
## 所以关着的时候这颗按钮换三样：
##   · 颜色掉到**暗一档的锈红** —— 还是同一个色系（认得出是同一颗），但灭了
##   · 门牌下面**多印一行**「关着 · 进不去」（`DRM_NOWAY`）
##   · 鼠标变成禁止符 —— 还没点就知道点不动
## **不把按钮拿掉，也不禁用它**：目标一直得看得见（同下面 A_HOVER 那条），
## 而且点下去那句 `DRM_LOCKED` 仍然该弹 —— 有人就是要试。
## **别调得太暗**：实测 (0.44, 0.20, 0.16) x 0.42 在这一层的暗墙上直接消失了 ——
## 那读作"这个出口没了"，可它还在，只是此刻进不去。要的是"灭掉的红灯"，
## 不是"拿掉的红灯"。
const C_TARGET_LOCK := Color(0.62, 0.28, 0.24)
const A_LOCK := 0.62
## 那一行字**不跟着标记一起暗**：标记暗下去是在说"这条路灭了"，
## 而这行字是在说"为什么"—— 说明必须比它说明的东西更亮才读得到。
const C_LOCK_CAP := Color(1.00, 0.36, 0.30)

@onready var dream: Node = get_tree().get_first_node_in_group("dream_floor")

## 鼠标现在压在哪一个出口上（目标机位 id，没压着就是空串）。
## 地图靠它决定亮哪一格（用户令 2026-09-05：「鼠标碰到前进什么地方的按钮后
## 地图会有方格亮起代表通向位置」）。
##
## **由这儿往外报，不让地图自己去猜**：按钮是这个脚本每帧投影出来的，
## 位置只有它自己知道；地图那边去做命中判定等于把投影那套抄第二份。
var _hover_to := ""

var _btns: Array[TextureButton] = []
var _bg: Sprite2D
var _pano := Vector2(2880, 960)


func _ready() -> void:
	# 这一层自己不接鼠标 —— 只有生成出来的按钮接。不设的话整块 Control
	# 会把点击吞掉，转头都转不了。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	if dream == null:
		dream = _find_floor()
	if dream != null:
		_bg = dream.get_node_or_null(^"bg") as Sprite2D
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	if dream != null:
		rebuild(String(dream.get("room")))


func _find_floor() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method(&"go") and n.has_method(&"neighbours"):
			return n
		n = n.get_parent()
	return null


# ================================================================ 生成
func rebuild(rid: String) -> void:
	# **每次重读全景尺寸**：这个节点的 `_ready()` 比根节点的先跑
	# （子节点先 ready），那时候 `meta` 还是空的（同 f5_doors 那条注释）。
	if dream != null:
		if _bg == null:
			_bg = dream.get_node_or_null(^"bg") as Sprite2D
		var p: Variant = (dream.get("meta") as Dictionary).get("pano")
		if p is Dictionary:
			_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
	for b in _btns:
		if is_instance_valid(b):
			b.queue_free()
	_btns.clear()
	_hover_to = ""
	if dream == null or rid.is_empty():
		return
	var r: Dictionary = dream.call("info", rid)
	for d_any in (r.get("doors", []) as Array):
		_btns.append(_make(d_any as Dictionary))


func _make(d: Dictionary) -> TextureButton:
	var to := String(d.get("to", ""))
	var is_target: bool = dream != null and bool(dream.call("is_target", to))
	var is_vent: bool = dream != null and not is_target \
			and bool(dream.call("is_vent", to))
	var sz := SIZE_VENT if is_vent else SIZE

	var b := TextureButton.new()
	b.name = "to_" + (to if not to.is_empty() else "?")
	b.texture_normal = T_MARK
	b.texture_hover = T_MARK_HOVER
	b.texture_pressed = T_MARK_HOVER
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.custom_minimum_size = Vector2(sz, sz)
	b.size = Vector2(sz, sz)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	# 门在全景上的像素，先换成 bg 的局部坐标（bg 是居中的 Sprite2D）
	b.set_meta(&"local", Vector2(float(d.get("px", 0.0)) - _pano.x * 0.5,
			float(d.get("py", 0.0)) - _pano.y * 0.5))
	b.set_meta(&"to", to)
	b.set_meta(&"target", is_target)
	# 三类各自的颜色。**染在按钮本体上**（`self_modulate`），
	# 门牌那行字的颜色单独设 —— 见 _process 里那条注释。
	var col := C_TARGET if is_target else (C_VENT if is_vent else Color.WHITE)
	b.set_meta(&"tint", col)

	var cap := Label.new()
	cap.name = "cap"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# **摆在标记下面，不摆在标记里面**：压在方框里的话中文字号一放大
	# 就盖住中间那个人字箭头（4F/5F 都实测过）。
	cap.position = Vector2(-40.0, sz + 4.0)
	cap.size = Vector2(sz + 80.0, 34.0)
	# 从中心放大（见 CAP_HOT_K 那段）
	cap.pivot_offset = cap.size * 0.5
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cap)
	# 值班室那颗多挂一块小牌子，压在门牌下面一行，默认藏着。
	# **单独一个 Label 而不是给门牌加第二行**：这一行要用**亮红**，
	# 门牌那行还得是原来的锈红 —— 一个 Label 只能有一个颜色，
	# 而这一行的全部意义就是"跟上面那行不一样，看这儿"。
	if is_target:
		var lk := Label.new()
		lk.name = "lockcap"
		lk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lk.position = Vector2(-40.0, sz + 4.0 + 34.0)
		lk.size = Vector2(sz + 80.0, 34.0)
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lk.visible = false
		b.add_child(lk)
		_skin_lock(lk)
	b.pressed.connect(_on_pressed.bind(to))
	# **鼠标扫上来滴一声**（用户令 2026-09-06）。一颗一颗接，不走什么全局自动挂 ——
	# 那条用户令说的是**这一屏**里鼠标扫过的东西，见 `Global.ui_hover` 那段。
	b.mouse_entered.connect(Global.ui_hover)
	add_child(b)
	_skin(cap, to, is_target, is_vent)
	return b


## 「关着 · 进不去」那一行。**亮红**，比门牌那行还显眼 ——
## 它是这颗按钮此刻唯一要说的事。
func _skin_lock(l: Label) -> void:
	l.text = tr("DRM_NOWAY")
	I18n.apply_font(l, CAP_SIZE)
	l.add_theme_color_override("font_color", C_LOCK_CAP)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)


## 门牌上写的是**目标机位的名字**，走 Label + tr()（memory/ui-text-label-i18n）——
## 绝不烤进贴图。key 在 rooms.json 里（`DRM_N01`..`DRM_N15`）。
func _skin(l: Label, to: String, is_target: bool, is_vent: bool) -> void:
	var key := "DRM_OFFICE"
	if not is_target and dream != null:
		key = String((dream.call("info", to) as Dictionary).get("name_key", ""))
	var txt := tr(key) if not key.is_empty() else to
	if txt == key:                      # 还没翻译 -> 退回 id，别显示 key
		txt = to
	l.text = txt
	I18n.apply_font(l, CAP_SIZE)
	var col := C_TARGET if is_target else (C_VENT if is_vent else C_CAP)
	l.add_theme_color_override("font_color", col)
	# 底色记到按钮上 —— `_hot_cap` 每帧要拿它当插值的起点。
	var b := l.get_parent()
	if b != null:
		b.set_meta(&"cap_col", col)


## 鼠标压着的那个出口通向哪儿。空串 = 没压着（走路过场里也算没压着）。
func hovered_to() -> String:
	return _hover_to


## 离屏幕横坐标 `cx` 最近的那个出口，超过 `max_px` 就算没有。
##
## 给准星用（`dream_hud._lock_to`）。**判定放在这儿**，理由同 `_hover_to`：
## 按钮的屏幕位置是这个脚本算的，外面拿到的只该是结论。
func nearest_to(cx: float, max_px: float) -> String:
	var best := max_px
	var hit := ""
	for b in _btns:
		if not is_instance_valid(b) or not b.visible:
			continue
		if b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue        # 走路过场里按钮是收起来的，不该被锁定
		var d := absf(b.position.x + b.size.x * 0.5 - cx)
		if d < best:
			best = d
			hit = String(b.get_meta(&"to", ""))
	return hit


## 值班室那颗的「关着 · 进不去」：开 / 关。
##
## **只在状态变了的时候动**（`lock` 这个 meta 记着上一次是什么）——
## 这颗按钮每帧都在动，每帧再去碰一次 Label 是白花的。
func _set_lock_cap(b: TextureButton, shut: bool) -> void:
	if bool(b.get_meta(&"lock", false)) == shut:
		return
	b.set_meta(&"lock", shut)
	var lk := b.get_node_or_null(^"lockcap") as Label
	if lk != null:
		lk.visible = shut


## 离 `c` 最近、且落在半径 `radius` 里的那个出口。**返回位置，不只返回 id** ——
## 准星要飞过去（用户令 2026-09-06：「中间的锁定框会移动到最近的框内按钮」）。
##
##     {"to": 机位 id, "at": 那颗按钮在屏幕上的中心}   找不到就是空字典
##
## 跟 `nearest_to()` 的区别是**这个算的是真的二维距离**。那个只比横坐标，
## 够用是因为它只回答"是不是正对着"；这个要给出一个落点，纵向就不能装作不存在。
## （实测门标的纵向偏移在 -140 ~ +337 之间 —— 不大，但也不是零。）
##
## 判定仍然放在这个文件里，理由同 `nearest_to`：按钮的屏幕位置是这儿每帧
## 投影出来的，外面拿到的只该是结论。
func nearest_at(c: Vector2, radius: float) -> Dictionary:
	var best := radius
	var out := {}
	for b in _btns:
		if not is_instance_valid(b) or not b.visible:
			continue
		if b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue        # 走路过场里按钮是收起来的，不该被锁定
		var mid: Vector2 = b.position + b.size * 0.5
		var d := mid.distance_to(c)
		if d < best:
			best = d
			out = {"to": String(b.get_meta(&"to", "")), "at": mid}
	return out


## 这间屋所有出口，**按屏幕横坐标从左到右排好**。
##
## 给准星进屋那一趟扫描用（`dream_hud`，用户令 2026-09-06）。
## 排序不是可有可无的：一趟"从左扫到右"读作**机器在系统地过一遍**；
## 按 rooms.json 里的顺序跳，读作准星在乱蹦。
func all_exits() -> Array:
	var out: Array = []
	for b in _btns:
		if not is_instance_valid(b) or not b.visible:
			continue
		out.append({"to": String(b.get_meta(&"to", "")),
				"at": b.position + b.size * 0.5})
	out.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
		return (a["at"] as Vector2).x < (c["at"] as Vector2).x)
	return out


## 某个出口**此刻**在屏幕上的中心。找不到返回 `null`。
##
## 扫描那一趟每一步都要现问一次：那 0.1 秒里玩家可能正在转头，
## 按钮是每帧重新投影的，拿开扫时记下的老坐标会让准星停在空处。
func exit_pos(to: String) -> Variant:
	for b in _btns:
		if is_instance_valid(b) and b.visible \
				and String(b.get_meta(&"to", "")) == to:
			return b.position + b.size * 0.5
	return null


## 门牌跟着鼠标亮起来 / 暗回去。**平滑跟随**，不是 if/else 硬切 ——
## 这批按钮每帧都在动，硬切的那一下会跟位移撞在一起，读成"字闪了"。
##
## 状态存在按钮自己的 meta 上，不另开一张表：按钮是每换一屋重建一次的，
## 表要跟着维护，而 meta 跟着节点一起生一起死。
func _hot_cap(cap: Label, b: TextureButton, dt: float) -> void:
	var want := 1.0 if b.is_hovered() else 0.0
	var k := lerpf(float(b.get_meta(&"hot", 0.0)), want,
			clampf(dt * CAP_HOT_EASE, 0.0, 1.0))
	b.set_meta(&"hot", k)
	cap.scale = Vector2.ONE * lerpf(1.0, CAP_HOT_K, k)
	var base: Color = b.get_meta(&"cap_col", C_CAP)
	cap.add_theme_color_override("font_color",
			base.lerp(Color(1, 1, 1, base.a), CAP_HOT_MIX * k))


func _on_pressed(to: String) -> void:
	if dream != null:
		dream.call("go", to)


# ================================================================ 每帧
func _process(delta: float) -> void:
	if _bg == null or _btns.is_empty():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var xf := vp.get_canvas_transform()
	var walking: bool = dream != null and bool(dream.call("is_walking"))
	var hov := ""
	for b in _btns:
		if not is_instance_valid(b):
			continue
		var world: Vector2 = _bg.get_global_transform() * (b.get_meta(&"local") as Vector2)
		b.position = (xf * world) - b.size * 0.5
		var a := A_IDLE
		if b.is_hovered():
			hov = String(b.get_meta(&"to", ""))
		if b.is_hovered() or bool(b.get_meta(&"target", false)):
			# **值班室那一颗永远全亮**：它是这一梦的目标，不是秘密。
			# 知道它在哪儿，"要不要现在过去"才是个真的选择
			# （同 5F 出口那一颗的理由）。
			a = A_HOVER
		# **走 self_modulate 不走 modulate**（memory/ui-text-label-i18n 踩过）：
		# modulate 会传给子节点，门牌那行字会跟着一起淡掉。
		# 名字必须一直是实的 —— 它是"那个洞通去哪儿"的唯一说明。
		var t: Color = b.get_meta(&"tint", Color.WHITE)
		# 值班室那颗：门关着就换成"进不去"的样子（见 C_TARGET_LOCK 那段）。
		# **每帧问一次**，不缓存 —— 门是你走到门口那一瞬关的，慢一帧就骗人了。
		if bool(b.get_meta(&"target", false)):
			var shut: bool = dream != null and bool(dream.get("target_locked"))
			if shut:
				t = C_TARGET_LOCK
				a = A_LOCK
			b.mouse_default_cursor_shape = (Control.CURSOR_FORBIDDEN if shut
					else Control.CURSOR_POINTING_HAND)
			_set_lock_cap(b, shut)
		b.self_modulate = Color(t.r, t.g, t.b, 0.0 if walking else a)
		var cap := b.get_node_or_null(^"cap") as Label
		if cap != null:
			cap.modulate.a = 0.0 if walking else 1.0
			_hot_cap(cap, b, delta)
		# 那块「进不去」跟门牌一起收 —— 走路过场里整颗按钮都是隐的。
		var lk := b.get_node_or_null(^"lockcap") as Control
		if lk != null:
			lk.modulate.a = 0.0 if walking else 1.0
		# 走路那 0.84 秒把按钮收起来：过场里点第二扇门会让人**穿墙**
		# （目标机位还没换、按钮还是上一间的）。`go()` 里也有 `_busy` 挡着，
		# 这儿收起来是为了让"现在点不了"这件事看得见。
		b.mouse_filter = (Control.MOUSE_FILTER_IGNORE if walking
				else Control.MOUSE_FILTER_STOP)
	_hover_to = "" if walking else hov
