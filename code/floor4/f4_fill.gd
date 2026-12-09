extends Control
## 挂在 floor4.tscn 的 `hud` 底下（f4_floor 进场时代码建）——
## **氧气室 / 充电室里的补给按钮**
##
## 用户令 2026-09-10：
##
##     「补给页面按钮删掉 然后当玩家到达氧气室的时候场景会出现补充氧气的按钮
##       鼠标移动上去就可以补充 并且按钮上面会显示补充氧气 充电也一样」
##
## 所以补给从平板的第三个 tab 搬到了**屋里**：进氧气室，门右手边铁笼里那一群
## **没涂色的钢瓶**上长出一颗「补充氧气」（用户令「补充氧气的按钮应该在那一群
## 氧气罐子上面」「就是没有颜色的氧气罐子上面」—— 第一版挂在旁边的青色控制台上）；
## 进充电室，中间那台充电柜上长出一颗「充电」。
## 别的屋一颗都没有 —— 「只有站在那间屋才补得了」这条规矩现在是画面自己说的，
## 不用再写一行「只有氧气室能吸 —— 看地图上的标记」。
##
## ## 挂在哪台设备上
##
## 按钮的全景像素在 `rooms.json` 的 `rooms.<id>.fill`（`px` / `py`），是
## `build_f4._fill_mark()` 从屋子正中朝设备看过去、**视线碰到设备的那一点**
## 投影出来的。换算跟门牌一模一样（f4_doors.gd）：
##
##     bg 局部 = 全景像素 - 全景尺寸/2
##     屏幕    = 画布变换 * (bg 变换 * bg 局部)
##
## **每帧算**：相机一直在转，缓存下来就慢一帧、按钮会抖。
## 挂在 CanvasLayer 上是同一个理由：整层被 `dark` 压黑了，
## 画在主画布里的按钮会一起黑掉。
##
## ## 怎么补：鼠标压着就回，不用点
##
## 跟原来那两块板一样（数在 f4_floor：一格 1%、0.05 秒一格，空到满 5 秒）。
## **每帧现场量鼠标在不在按钮上**，不挂 mouse_entered/exited ——
## 按钮在走路过场、平板举起来的时候会藏起来，那两个信号在藏的那一下会漏发，
## 漏一次就成了"人走了还在充"（原来平板那两块板就是这么写的，理由没变）。
##
## 按钮底下带一条细进度条：这会儿平板收着，看不到「数据」页那三条表，
## 不画的话玩家只能盲充。满了之后字暗一档 —— **字本身不换**，
## 用户令说按钮上显示的就是「补充氧气」。
##
## ## 什么时候不在
##
##   走路那 0.84 秒      同门牌：过场里的按钮还是上一间的
##   平板举着 / 在滑     平板盖住大半个画面，而且举着的时候本来就看不见前面
##                       （`blocks_look()`）—— 不藏的话鼠标在平板上划过也会补
##   这一夜结束了        交付 / 窒息之后那几百毫秒不该还能补
##
## ## 鼠标压在按钮上时**不许转头**（`blocks_look()`）
##
## 这一层的相机是「鼠标靠边就往那边转」。充电柜在充电室进门视野的最右边，
## 鼠标一移上去就进了右边那条转头带 —— 画面往右转、按钮往左滑，
## 从鼠标底下溜走，补一格就断了（探针第一版就是这么只补到 1 格的）。
## 「压着才补」的按钮不能自己跑，所以压着的时候把转头锁住，挪开再放。
## 相机那边（floor2_player）开局扫一遍谁有 `blocks_look()`，而这个节点是
## f4_floor 进场后才建的 —— 所以建完让相机重扫一次（见 f4_floor._ready）。
##
## **光锁还不够，还要「压上了就松一点」（`HOLD_GROW`）**：锁住转头不是当帧刹死，
## 相机是在 pan_feel.T_DEC（0.05 秒）里滑停的。两台设备进门时都在画面 91% 那儿，
## 正好在右边那条转头带（外侧 20%）里 —— 鼠标滑过去的时候相机已经在转，
## 一锁上还要再滑一截（那个深度约 2200 px/s x 0.05 ≈ 110 px）。鼠标要是压在按钮
## 靠边那一截，这一滑就滑出去了，锁一松画面接着转，按钮越跑越远。
## 所以一旦压上，按钮四周放宽 HOLD_GROW 也还算压着 —— 比最坏那一滑宽。

## ---------------------------------------------------------------- 声音
## 用户令 2026-09-12：「吸氧添加气球吹动音效」「充电添加 wire_link.mp3」。
##
## 补给一直是**默声**的（这一层最后两个没有声音的动作），而它是个要压住
## 五秒的动作 —— 没有声音的话，"到底在不在补"只能盯着那条细进度条看，
## 而这一层还同时要求你**别把眼睛从屋里挪开**（豹拉在走）。
##
## 两条的结构**不一样**，因为两件事的手感不一样：
##
##     吸氧   一条**循环**：压着就一直响，松开就停 —— 气是连着灌的
##     充电   一下一下地**点**：每 PW_TICK 响一记 wire_link —— 电是一格一格进的
##
## 气球那条是合成的（`art/script/gen_breath_sfx.py` 的路子，见
## `art/script/gen_balloon_sfx.py`）；wire_link 是**现成的**，
## 跟 2F/3F 维修六关里"接上一根线"、boss 战那五颗指挥键是同一条素材
## （它在 `audio/SOURCES.md` 的 `user` 那包里，**许可仍然待核**，跟着那条走）。
const S_O2 := preload("res://audio/sfx/balloon_fill.ogg")
## 吸氧那条多响。文件已经压到 -13 dBFS，-9 之后实际在 -22 上下 ——
## 它要衬在喘气底下，不该盖过后者（这一层正缺氧的时候喘气才是主角）。
const O2_DB := -9.0
## **越满越紧**：气球撑大了音高会往上走，所以 `pitch_scale` 跟着氧气抬。
## 两头都是 **[假设]**（用户只说了"气球吹动"，没说要不要变调）——
## 不要这个效果就把两个数写成一样的。
const O2_PITCH_LO := 0.92
const O2_PITCH_HI := 1.12

const S_PW := preload("res://audio/ui/wire_link.mp3")
## 跟维修六关、boss 战指挥键一样是 **0 dB**（那两处都没调过，同一条素材别各响各的）
const PW_DB := 0.0
## 充电多久响一记（秒）。**[假设]**：一格是 0.05 秒，按格响就是一秒二十下 ——
## 那条素材本身有 96 毫秒，会叠成一片嗡嗡。0.25 秒 = 每 5% 一记，
## 充满一块电正好二十记，听着像充电柜在一档一档进。
const PW_TICK := 0.25

const SIZE := Vector2(320.0, 96.0)
const SZ := 30                                  ## 字号（英文档；中文由 I18n 换算）
const PAD := 18.0
const BAR_H := 8.0
const C_O2 := Color(0.588, 0.804, 0.824)       ## 氧气：青（跟平板「数据」页同色）
const C_PW := Color(0.910, 0.659, 0.361)       ## 电力：琥珀
const C_BACK := Color(0.055, 0.066, 0.078, 0.86)
const C_TRACK := Color(0.086, 0.106, 0.118, 1.0)
## 满了之后整颗按钮压到多暗
const A_FULL := 0.55
## 压上之后四周再放宽多少还算压着（屏幕像素；理由见文件头「鼠标压在按钮上时」）
const HOLD_GROW := 140.0

@onready var floor4: Node = get_tree().get_first_node_in_group("f4_floor")

var _btn: Button
var _track: ColorRect
var _fill: ColorRect
var _kind := ""                                 ## "o2" / "power" / ""（这间屋没有）
var _local := Vector2.ZERO
var _pano := Vector2(2880, 960)
var _sb: StyleBoxFlat
var _sb_hot: StyleBoxFlat
## 这一帧是不是正压在按钮上、而且真的在回（探针读）
var filling := false
var _lit := false                               ## 上一帧用的是不是亮的那张底
var _hot := false                               ## 鼠标这会儿压在按钮上（锁转头用）
var _sfx: AudioStreamPlayer
var _pw_t := 0.0                                ## 离下一记充电声还有多久


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	if floor4 != null:
		floor4.connect(&"room_changed", rebuild)
		rebuild(String(floor4.get("room")))
	I18n.locale_changed.connect(_on_locale)


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _build() -> void:
	_btn = Button.new()
	_btn.name = "fill_btn"
	_btn.size = SIZE
	_btn.custom_minimum_size = SIZE
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_btn.visible = false
	add_child(_btn)
	_track = ColorRect.new()
	_track.name = "track"
	_track.color = C_TRACK
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.position = Vector2(PAD, SIZE.y - PAD * 0.7 - BAR_H)
	_track.size = Vector2(SIZE.x - PAD * 2.0, BAR_H)
	_btn.add_child(_track)
	_fill = ColorRect.new()
	_fill.name = "bar"
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.position = _track.position
	_fill.size = Vector2(0.0, BAR_H)
	_btn.add_child(_fill)
	# 补给的声音。**挂在这个节点上不挂按钮上** —— 按钮会藏（走路 / 举平板），
	# 藏起来的节点照样在树里、声音不会断，但挂在会被 queue_free 的东西上就会。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "fill_sfx"
	add_child(_sfx)


## 进了哪间屋就长哪颗（没有补给点的屋就一颗都不长）。
func rebuild(rid: String) -> void:
	_kind = ""
	if floor4 == null:
		_btn.visible = false
		return
	var p: Variant = (floor4.get("meta") as Dictionary).get("pano")
	if p is Dictionary:
		_pano = Vector2(float(p.get("w", 2880)), float(p.get("h", 960)))
	var f: Variant = (floor4.call("info", rid) as Dictionary).get("fill")
	if f is Dictionary:
		_kind = String((f as Dictionary).get("kind", ""))
		_local = Vector2(float(f.get("px", 0.0)) - _pano.x * 0.5,
				float(f.get("py", 0.0)) - _pano.y * 0.5)
	_btn.visible = _kind != ""
	# 换屋了先掐声：从氧气室走到充电室，气球那条循环不掐就会一直响下去
	# （`_sound()` 的充电那一支不管别人的循环）。
	if is_instance_valid(_sfx):
		_sfx.stop()
	_pw_t = 0.0
	_style()


func _col() -> Color:
	return C_O2 if _kind == "o2" else C_PW


func _style() -> void:
	if _kind == "":
		return
	var c := _col()
	_sb = StyleBoxFlat.new()
	_sb.bg_color = C_BACK
	_sb.border_color = Color(c.r, c.g, c.b, 0.85)
	_sb.set_border_width_all(2)
	_sb.set_corner_radius_all(6)
	# 字往上让出底下那条进度条（Button 的字是在去掉 content margin 之后的框里居中的）
	_sb.content_margin_top = 4.0
	_sb.content_margin_bottom = BAR_H + PAD * 0.7 + 6.0
	_sb_hot = _sb.duplicate() as StyleBoxFlat
	_sb_hot.bg_color = Color(c.r * 0.22, c.g * 0.22, c.b * 0.22, 0.92)
	_sb_hot.border_color = c
	_sb_hot.set_border_width_all(3)
	for st in ["normal", "pressed", "disabled", "focus"]:
		_btn.add_theme_stylebox_override(st, _sb)
	_btn.add_theme_stylebox_override("hover", _sb_hot)
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		_btn.add_theme_color_override(st, c)
	_fill.color = c
	_on_locale("")


func _on_locale(_code: String) -> void:
	if _kind == "":
		return
	_btn.text = tr("F4_BTN_O2" if _kind == "o2" else "F4_BTN_PW")
	# 按框宽自适应（英文比中文宽，memory/main-menu-and-accounts 那条全项目规则）
	I18n.apply_font(_btn, SZ, SIZE.x - PAD * 2.0)
	_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER


## 相机每帧问一次：压在按钮上就别转头（理由见文件头）。
func blocks_look() -> bool:
	return _hot


func _tablet_up() -> bool:
	var tb: Node = floor4.get_node_or_null(^"hud_top/tablet") if floor4 else null
	return tb != null and bool(tb.call("blocks_look"))


func _process(delta: float) -> void:
	_step(delta)
	# **放在 `_step()` 外面**：`_step()` 里有三处 early return（没有补给点 /
	# 走路 / 举着平板），逐个补一句停声迟早漏一处。`filling` 在那几条路上
	# 已经落回 false 了，所以这儿只看它一个就够。
	_sound(delta)


func _step(delta: float) -> void:
	filling = false
	if _kind == "" or floor4 == null:
		_hot = false
		return
	var bg := floor4.get_node_or_null(^"bg") as Sprite2D
	var walking := bool(floor4.call("is_walking"))
	var over := bool(floor4.get("_over"))
	var on := not walking and not over and not _tablet_up() and bg != null
	_btn.visible = on
	if not on:
		_hot = false
		return
	var vp := get_viewport()
	var scr: Vector2 = vp.get_canvas_transform() * (bg.get_global_transform() * _local)
	_btn.position = scr - SIZE * 0.5
	var cur := float(floor4.get("o2" if _kind == "o2" else "power"))
	var cap := float(floor4.call("o2_cap" if _kind == "o2" else "power_cap"))
	var full := cur >= cap - 0.001
	# 鼠标压在按钮上就回（f4_floor 自己查这间屋能不能补、到没到顶）
	# 没压着：得真的碰到按钮；已经压着：放宽 HOLD_GROW 也算（相机滑停那一截）
	var was := _hot
	var r := _btn.get_global_rect()
	var hot := (r.grow(HOLD_GROW) if was else r).has_point(_btn.get_global_mouse_position())
	_hot = hot
	if hot:
		filling = bool(floor4.call("breathe" if _kind == "o2" else "charge", delta))
		cur = float(floor4.get("o2" if _kind == "o2" else "power"))
		full = cur >= cap - 0.001
	# 正在回的时候按钮亮一档（hover 那张底）；满了整颗暗下去。
	# **变了才换**：每帧 add_theme_stylebox_override 会让按钮每帧重排一次主题
	if filling != _lit:
		_lit = filling
		_btn.add_theme_stylebox_override("normal", _sb_hot if filling else _sb)
	_btn.modulate.a = A_FULL if full else 1.0
	_fill.size.x = _track.size.x * clampf(cur / maxf(cap, 0.001), 0.0, 1.0)


## ---------------------------------------------------------------- 声音
## 补给的声音。**只看 `filling`**：它的定义是"这一帧真的回了格"——
## 补满了、不在补给点、松开鼠标、走路、举平板，那几种它都是 false，
## 所以这儿不用再把那些条件抄一遍（抄一遍就是两套判断，迟早走偏）。
func _sound(delta: float) -> void:
	if not is_instance_valid(_sfx):
		return
	if _kind == "o2":
		if filling:
			if not _sfx.playing:
				# 设 stream 会重置播放位置，所以**只在真换素材时写**（同 fix_tasks/_base.beep）
				if _sfx.stream != S_O2:
					_sfx.stream = S_O2
				_sfx.volume_db = O2_DB
				_sfx.play()
			# 越满越紧：气球撑大了音高往上走
			var cap: float = float(floor4.call("o2_cap"))
			var k := clampf(float(floor4.get("o2")) / maxf(cap, 0.001), 0.0, 1.0)
			_sfx.pitch_scale = lerpf(O2_PITCH_LO, O2_PITCH_HI, k)
		elif _sfx.playing:
			_sfx.stop()
		return

	# 充电：一记一记地点，不是一条循环。**松开就把计时清零** ——
	# 这样下一次压上去是**当场**响一记，而不是接着上次的余数等半拍。
	if not filling:
		_pw_t = 0.0
		return
	_pw_t -= delta
	if _pw_t > 0.0:
		return
	_pw_t = PW_TICK
	if _sfx.stream != S_PW:
		_sfx.stream = S_PW
	_sfx.volume_db = PW_DB
	_sfx.pitch_scale = 1.0
	_sfx.play()


## 这会儿补给声在不在响 —— 给探针看（check_f4.gd）
func sfx_playing() -> bool:
	return is_instance_valid(_sfx) and _sfx.playing


## 这会儿播放器上挂的是哪条流的文件名 —— 给探针看
func sfx_file() -> String:
	if not is_instance_valid(_sfx) or _sfx.stream == null:
		return ""
	return _sfx.stream.resource_path.get_file()
