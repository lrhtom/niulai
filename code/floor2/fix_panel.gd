extends Node2D

## 挂在 fix_room.tscn 的 `bg/cam_yunque/display_screen/page_fix` 上 ——
## **系统维护页**（用户令 2026-09-02 重做成六个小任务）
##
## 两个视图，同一页里切：
##
##   列表  六行：[打开] 名字 ——进度条—— 百分比。做完的那行锁死。
##   任务  打开某一个之后，整页换成那个小任务 + 底下「返回 / 确定」两颗按钮。
##
## 六个任务在 code/floor2/fix_tasks/：
##   0 总电线   wires   连连看：左右各十个随机排的接线柱，接对十对
##   1 通风机组 fans    四台风扇转正
##   2 门禁锁   locks   三十颗锁全点一遍
##   3 监控线路 reboot  悬停重启，每 0.3 秒 +1%（**唯一保留悬停机制的**）
##   4 水循环   pipes   六段水管转到跟头上那个方向标一致
##   5 网络     ipset   四个 IP 用加减按钮调到目标值
##
## **顺序按名字对，不是按用户口述的顺序**：用户说的是「总电线 / 通风机 /
## 门禁锁 / 水循环 / 监控线路 / 网络」，而 ui.csv 里 S4 是监控线路、S5 是水循环。
## 认名字不认位置，所以 3 号槽给 reboot、4 号槽给 pipes。
##
## ## 判定只在按「确定」时发生（用户令）
##
## 每帧都在算 `progress()`（进度条要显示），但**做完不等于过关** ——
## 得玩家自己按确定。按下去才写 `fix_ps[i] = 100`，那一刻起这一关锁死、
## 再也打不开。没做完就按只会跳一句提示，不惩罚。
##
## 这条让「没做完就想交差」这种情况有意义：不按确定就永远不结算。
##
## ## 每一关的进度都**留着**（用户令 2026-09-02）
##
## 收平板、切页签、回列表都不清空。一度给连连看做过"退出就断线"，用户否掉了。
## 所以这儿没有任何"离开"钩子 —— 六关的状态就活在各自那个节点里，
## 从进屋到下班一直在。
##
## ## 灯灭 = 不能操作（一直有效）
##
## 传给打开着的那个任务 `set_live(false)`（它会把自己所有按钮 disabled），
## 同时确定按钮也禁掉。**但列表和返回照常能用** —— 关灯是为了躲蛇，
## 那时候还不让人看一眼还剩哪几关没做，就太狠了。
##
## ## 六个任务的界面是**代码建的**
##
## 理由见 fix_tasks/_base.gd 的文件头：接线柱位置、锁的数量、IP 的目标值
## 都是每局随机的，摆进场景等于把随机数固化成一份对不上的静态版面。

const PAGES := preload("res://code/floor2/tablet_pages.gd")

const T_BTN := preload("res://2d/f2/tbtn.png")
const T_BTN_H := preload("res://2d/f2/tbtn_hover.png")
const T_BTN_OFF := preload("res://2d/f2/tbtn_off.png")

const N := 6                ## 六关。**必须跟 mission.gd 的 fix_ps 一样长**
const FULL := 100

## 六条子系统的名字（i18n key），和各自的任务脚本。**下标要对上**。
const NAMES := ["F2_FIX_S1", "F2_FIX_S2", "F2_FIX_S3",
		"F2_FIX_S4", "F2_FIX_S5", "F2_FIX_S6"]
const SCRIPTS := [
	"res://code/floor2/fix_tasks/wires.gd",
	"res://code/floor2/fix_tasks/fans.gd",
	"res://code/floor2/fix_tasks/locks.gd",
	"res://code/floor2/fix_tasks/reboot.gd",
	"res://code/floor2/fix_tasks/pipes.gd",
	"res://code/floor2/fix_tasks/ipset.gd",
]

const TOAST_SECS := 2.0

## 六颗「打开」按钮的按下声（用户令 2026-09-04）。
##
## **跟三个页签共用同一个素材**（tablet_pages.S_TAB）—— 同一块屏上按东西
## 该是同一个声，room_gate 跟电梯面板共用按键音是同一条道理。
## 这儿直接 preload 而不是 `PAGES.S_TAB`：常量走类名引用要求那边永远是
## 公开的，两处各自 preload 同一个路径，Godot 只会加载一份资源。
##
## 锁死的那几关按钮在 `_refresh()` 里是 `disabled = true`，压根发不出
## pressed，所以**不用再判一次锁没锁** —— 响了就说明这一关是能开的。
##
## 任务视图底下那颗「返回」也用这一个（用户令 2026-09-04 追加）；
## 「确定」暂时不接（用户令：其他先不动）。
const S_BTN := preload("res://audio/ui/btn_back.ogg")

## 「确定」的两种回答（用户令 2026-09-04）。
##
## **按下去响哪一声取决于结果，不是取决于按了。** 所以这两句不像别处那样
## 摆在函数最前面，而是各自跟在 `_confirm()` 的两条分支后面：
##
##   做完了   -> S_OK        锁死这一关、回列表。确定音 = 成功音，同一声，
##                           「成功」本来就是这颗按钮的成功分支，不分两下。
##   没做完   -> S_NOT_DONE  只跳一句 F2_NOT_DONE，什么都不改。
##
## 没做完用 `tab_switch`（43 ms 的一记轻响）而不是 `btn_error`：这一关没做完
## **不是操作错误**，就是"还没到时候"，用报错音会把玩家吓得以为按坏了什么。
const S_OK := preload("res://audio/ui/btn_confirm.ogg")
const S_NOT_DONE := preload("res://audio/ui/tab_switch.ogg")

var _rows: Array[Dictionary] = []
var _tasks: Array = []
var _open := -1             ## 开着第几关；-1 = 在列表
var _root: Node2D           ## 任务视图的壳
var _name: Label            ## 任务名（标题行右边）
var _back: TextureButton
var _ok: TextureButton
var _ok_cap: Label
var _toast: Label
var _toast_t := 0.0
## 按下声的播放器。代码里建、场景里没有 —— 跟 tablet_pages / room_gate 同一路子。
var _sfx: AudioStreamPlayer

## 六个数的家（场景根 FixRoom 上的 mission.gd）。
@onready var _mission: Node = owner if owner else get_tree().current_scene
## 灯的开关在 `bg` 上（fix_room_light.gd 的 `lights_open`）。
##
## **按名字找、不数 `..`**：这块屏往下套了好几层，写死的相对路径每加一层
## 都得跟着改（cam_map.gd 的 `_find` 就是为这个加的）。
@onready var _light: Node = _mission.get_node_or_null(^"bg") if _mission else null


func _ready() -> void:
	# **stream 不在这儿钉死**：一个播放器要放两种声音（返回/打开是 S_BTN，
	# 确定是 S_OK），每次 play 之前现设 —— 跟 room_gate.gd 同一路子。
	# 这几颗按钮不可能同时按，一个播放器够了。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	add_child(_sfx)
	for i in N:
		var row := get_node_or_null(NodePath("row%d" % i))
		if row == null:
			push_error("fix_panel: 场景里缺 row%d" % i)
			continue
		var d := {
			"btn": row.get_node_or_null(^"btn") as BaseButton,
			"bar": row.get_node_or_null(^"bar") as Range,
			"nm": row.get_node_or_null(^"nm") as Label,
			"pct": row.get_node_or_null(^"pct") as Label,
			"node": row,
		}
		_rows.append(d)
		var b: BaseButton = d["btn"]
		if b:
			b.pressed.connect(_open_task.bind(i))
	if _mission == null or not ("fix_ps" in _mission):
		push_error("fix_panel: 场景根上没有 fix_ps —— 六关的完成记录没地方存")
	if _light == null or not ("lights_open" in _light):
		push_warning("fix_panel: 找不到带 lights_open 的 bg —— 会当成灯一直开着")
	_build_task_view()
	_apply_text()
	I18n.locale_changed.connect(_on_locale)
	_show_list()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)


func _on_locale(_code: String) -> void:
	_apply_text()


# ============================================================ 搭台子
func _build_task_view() -> void:
	_root = Node2D.new()
	_root.name = "task"
	add_child(_root)

	# 任务名摆在标题那一行的右半边 —— **不动 `title`**：
	# 那块归 tablet_pages 管（它切语言时会重写），两边抢同一块 Label
	# 的话，切一次语言标题就变回"系统维护"了。
	_name = Label.new()
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_root.add_child(_name)
	_name.position = Vector2(180.0, -344.0)
	_name.size = Vector2(440.0, 46.0)

	_back = _mk_btn(Vector2(-500.0, 262.0))
	_back.pressed.connect(_show_list)
	# **声音单独接一条，不塞进 `_show_list()`。** 那个函数还有两个调用方：
	# `_ready()` 里的初始化（进屋就响一声，莫名其妙）和 `_confirm()` 完成之后
	# 的自动回列表（那是「确定」的动作，这次不接）。挂在按钮的 pressed 上，
	# 才是「玩家按了返回」这一件事。
	_back.pressed.connect(_play.bind(S_BTN))
	_mk_cap(_back, "F2_BACK", PAGES.C_BODY)
	_ok = _mk_btn(Vector2(470.0, 262.0))
	_ok.pressed.connect(_confirm)
	_ok_cap = _mk_cap(_ok, "F2_OK", PAGES.C_TITLE)

	_toast = Label.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_root.add_child(_toast)
	_toast.position = Vector2(-120.0, 262.0)
	_toast.size = Vector2(560.0, 50.0)
	PAGES.skin(_toast, PAGES.SZ_BODY, PAGES.C_DIM)

	for i in N:
		var t := Node2D.new()
		t.name = "t%d" % i
		t.set_script(load(SCRIPTS[i]))
		_root.add_child(t)
		t.call("build")
		t.visible = false
		_tasks.append(t)


func _mk_btn(at: Vector2) -> TextureButton:
	var b := TextureButton.new()
	b.texture_normal = T_BTN
	b.texture_hover = T_BTN_H
	b.texture_disabled = T_BTN_OFF
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	_root.add_child(b)
	b.position = at
	b.size = Vector2(150.0, 50.0)
	return b


func _mk_cap(on: Control, key: String, col: Color) -> Label:
	var l := Label.new()
	l.set_meta(&"key", key)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	on.add_child(l)
	l.position = Vector2.ZERO
	l.size = on.size
	PAGES.skin(l, PAGES.SZ_BODY, col)
	return l


# ============================================================ 两个视图
## 响一声。play() 会掐掉上一声 —— 连点时听着是一串短促的「嗒嗒」，
## btn_back 才 64 ms，真重叠的机会也不多。
func _play(st: AudioStream) -> void:
	_sfx.stream = st
	_sfx.play()


func _show_list() -> void:
	_open = -1
	_root.visible = false
	for r in _rows:
		(r["node"] as CanvasItem).visible = true
	_apply_text()


func _open_task(i: int) -> void:
	# 声音在**判断之前**响：这是一次货真价实的点击，能不能开是下一件事。
	# （实际上开不了的那几行按钮已经 disabled，走不到这儿。）
	_play(S_BTN)
	if i < 0 or i >= _tasks.size() or _locked(i):
		return
	_open = i
	for r in _rows:
		(r["node"] as CanvasItem).visible = false
	_root.visible = true
	for k in _tasks.size():
		(_tasks[k] as CanvasItem).visible = k == i
	_apply_text()


## 按下确定：做完了就锁死回列表，没做完只提示一句。
func _confirm() -> void:
	if _open < 0:
		return
	var t: Node = _tasks[_open]
	if not bool(t.call("is_done")):
		# **没做完这一声在 `_say` 之前**：提示是给眼睛的，声音是给耳朵的，
		# 两个都是"这一下的回答"，先响后写只是为了读起来跟分支顺序一致。
		_play(S_NOT_DONE)
		_say("F2_NOT_DONE", PAGES.C_DIM)
		return
	_play(S_OK)
	_set_locked(_open)
	_say("F2_DONE", PAGES.C_TITLE)
	print("[fix] %s 完成并锁定" % tr(NAMES[_open]))
	_show_list()


func _say(key: String, col: Color) -> void:
	_toast.text = tr(key)
	PAGES.skin(_toast, PAGES.SZ_BODY, col)
	_toast_t = TOAST_SECS


# ============================================================ 每帧
func _process(delta: float) -> void:
	# 平板收起来 / 切到别的页 = 这一页不可见。**隐藏节点的 _process 照样跑**，
	# 不判的话平板放下之后鼠标停在某个位置，重启那一关会自己涨。
	if not is_visible_in_tree():
		if _open >= 0:
			(_tasks[_open] as Node).call("set_live", false)
		return
	var on := _lights_on()
	if _open >= 0:
		(_tasks[_open] as Node).call("set_live", on)
		_ok.disabled = not on
		if _ok_cap:
			_ok_cap.add_theme_color_override("font_color",
					PAGES.C_TITLE if on else PAGES.C_DIM)
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.text = ""
	_refresh()


## 列表那六行的实时状态。
func _refresh() -> void:
	for i in _rows.size():
		var lock := _locked(i)
		var v := 0
		if lock:
			v = FULL
		elif i < _tasks.size():
			v = int((_tasks[i] as Node).call("progress"))
		var bar: Range = _rows[i].get("bar")
		if bar:
			bar.max_value = float(FULL)
			bar.value = float(v)
		var pct: Label = _rows[i].get("pct")
		if pct:
			pct.text = tr("F2_LOCKED") if lock else "%d%%" % v
			pct.add_theme_color_override("font_color",
					PAGES.C_TITLE if lock else PAGES.C_DIM)
		var b: BaseButton = _rows[i].get("btn")
		if b:
			# 锁死的那关打不开了。**灯灭不禁用** —— 关灯是为了躲蛇，
			# 那时候还该能翻一翻还剩哪几关。真正不能动的是关里面的按钮。
			b.disabled = lock


func _apply_text() -> void:
	for i in _rows.size():
		var nm: Label = _rows[i].get("nm")
		if nm:
			nm.text = tr(NAMES[i])
			PAGES.skin(nm, PAGES.SZ_BODY, PAGES.C_BODY)
		var pct: Label = _rows[i].get("pct")
		if pct:
			PAGES.skin(pct, PAGES.SZ_BODY, PAGES.C_DIM)
	var hint := get_node_or_null(^"hint") as Label
	if hint:
		# 在列表里说"怎么开始"，进了某一关就说那一关怎么玩。
		var key := "F2_FIX_HINT"
		if _open >= 0:
			key = String((_tasks[_open] as Node).call("hint_key"))
		hint.text = tr(key)
		PAGES.skin(hint, PAGES.SZ_BODY, PAGES.C_DIM)
	if _name:
		_name.text = tr(NAMES[_open]) if _open >= 0 else ""
		PAGES.skin(_name, PAGES.SZ_TITLE, PAGES.C_TITLE)
	for b: Control in [_back, _ok]:
		if b == null:
			continue
		var l := b.get_child(0) as Label
		if l:
			l.text = tr(String(l.get_meta(&"key", "")))


# ============================================================ 数据
func _lights_on() -> bool:
	if _light == null or not ("lights_open" in _light):
		return true
	return bool(_light.lights_open)


func _locked(i: int) -> bool:
	if _mission == null or not ("fix_ps" in _mission):
		return false
	var ps: Array = _mission.fix_ps
	return i < ps.size() and int(ps[i]) >= FULL


func _set_locked(i: int) -> void:
	if _mission == null or not ("fix_ps" in _mission):
		return
	var ps: Array = _mission.fix_ps
	if i < ps.size():
		ps[i] = FULL
