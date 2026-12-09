extends Node3D

## start.tscn 里那部**能走进去、能坐**的电梯（用户令 2026-08-29）。
##
## 八层，地下 2 + 地上 6。**两种锁法，给两句不同的话**：
##
## | 楼层 | 是什么 | 按下去 |
## |---|---|---|
## | B1 | 值班楼层（正片） | 点亮 → 运行 → 到站叮 → 按「开门」淡黑切场景 |
## | 1F | 活动室，也就是出发层 | 同上，只是「开门」变成开门放人出去 |
## | B2 | 顶级研发部 | **要老板级**（2026-09-09 用户令）。不够弹「权限不足」 |
## | 2F..6F | 各层玩法 | **按夜数解锁**（FLOOR_NIGHT）。没到弹「楼层未开放」 |
##
## 「权限不足」和「楼层未开放」是两回事，别混：前者叫你**去查案**
## （老板级只有收齐 6 份证据发出举报信这一条来路），后者叫你**去熬夜**。
##
## B1 旁边那颗宽键是**模式开关**：键面上写的是**当前状态** ——
## 「自由值班」或「自定义值班」。切到自定义值班时按 B1 去自定义夜那一屏。
##
## ## 状态机
##
##   CLOSED ─点外面的START→ OPENING → OPEN ─人进来→ CLOSING → RIDING
##      ↑                     │                                 │
##      │                     └─ 等 7 秒没人进来就关回去          │选楼层
##      │                                                       ↓
##      └──── 人走出去 ←── OPEN ←─点「开门」─ ARRIVED ←─叮─ MOVING（摇晃）
##                                    └─ B1：淡黑切场景（交给 start.gd）
##
## ## 两个 z 门槛不能合并
##
## `IN_Z` 判「进来了没有、要不要主动关门」，`CAR_Z` 判「人在不在车厢里」。
## 用一个数会出大事：门开着等 7 秒自动关上时，人很可能只迈进去半步停在
## z=-5.70 —— 那已经在车厢里，但没到 IN_Z。按 IN_Z 判就会在关门之后回到
## CLOSED，**十颗按键的命中层全变 0，一颗都点不了**，人被闷在电梯里。
## 实测 -5.70 / -5.75 两个很自然的停步位置都会中招。
##
## ## 门扇不是这个节点的子节点
##
## 两扇门和中缝暗线（ele_seam）都是 **start_room.glb 里的网格**，不是这个
## 节点的子节点，所以要从 root 上找。运行时改实例内部节点的属性完全有效；
## memory 里说「存不下来」的是**改完 pack 回 .tscn**那条路，别搞混。
##
## **原来还有一块 ele_void（2026-08-30 用户令删了，连 glb 一起重建）**：
## 塞在两扇门后面的挡光黑板，当时跟 ele_seam 一起进 _dead。

enum { CLOSED, OPENING, OPEN, CLOSING, RIDING, MOVING, ARRIVED }

signal state_changed(s: int)
## 点亮的那颗键换了（空串 = 全灭）。**同时只能亮一颗**，start.gd 拿它去点灯。
signal lit_changed(nm: String)
signal free_toggled(on: bool)
## 按了一颗**按不动**的键（空串 = 灭）：锁着的楼层，或者权限不够的模式开关。
## start.gd 拿它把那颗的外圈点成红光。
## 跟 lit_changed 分开：琥珀 = 选中并且真的要去，红 = 你按了但去不了，
## 两件事挤一个信号的话玩家分不清电梯到底走没走。
signal denied(nm: String)
## 该走了。`code` 是楼层代号（"B1" / "2F" …），
## `custom=true` 表示开着「自定义值班」—— **只对 B1 有意义**。
##
## 楼层代号是 2026-08-31 加的：以前只有 B1 会发这个信号，收信号的那边
## 不用问也知道是哪层。现在 2F 也能进了，不带楼层的话 start.gd 无从判断
## 该切去哪个场景。
##
## **切场景不在这里做**：淡黑幕和 change_scene_to_file 归 start.gd 的 _leave()。
## 电梯只知道"哪些楼层有出口"（EXIT_FLOORS），不知道出口通向哪个 .tscn。
signal depart(custom: bool, code: String)

const DOOR_TRAVEL := 1.09
const DOOR_TIME := 1.7
const HOLD := 7.0
## 车厢正中（世界坐标）。地板那块 MeshInstance3D 就在 (1.15, -0.06, -6.42)，
## 侧壁在 x = -0.06 / 2.36、后壁在 z = -7.5、门在 z ≈ -5.57，
## 所以这个点四面都离墙至少 1 米。`_in_car()` 那两条判据也都满足。
const CAR_MID := Vector3(1.15, 0.0, -6.42)
## 站进车厢时面朝门。门在车厢的 **+Z** 那边，而 Godot 里 rotation.y = 0 是朝 -Z，
## 所以要转半圈。**不转的话人是脸贴后墙的**，进来第一眼看到的是一面空板。
const CAR_FACE := PI
const IN_Z := -5.78
const CAR_Z := -5.62
const OUT_Z := -5.25

## 楼层顺序（自下而上），下标就是「第几层」。显示屏和运行耗时都按它算。
const CODES := ["B2", "B1", "1F", "2F", "3F", "4F", "5F", "6F"]
const NODES := ["f_b2", "f_b1", "f_1f", "f_2f", "f_3f", "f_4f", "f_5f", "f_6f"]
## 2F..6F **按夜数开放**（用户令 2026-08-29「2-6 楼根据 1-5 夜开放」）：
## **N 楼在第 N 夜开放** —— 打到第 2 夜开 2F、第 3 夜开 3F……第 6 夜开 6F。
## 换个说法就是"通了第 N-1 夜就能上 N 楼"，两种说法是同一个数。
const FLOOR_NIGHT := {"f_2f": 2, "f_3f": 3, "f_4f": 4, "f_5f": 5, "f_6f": 6}

## 哪些楼层**真的有地方可去**。到站开门时不在这个表里的，
## 弹「楼层未开放」而不是把人放出去。
##
## **跟 FLOOR_NIGHT 是两回事**：FLOOR_NIGHT 管"按鈕能不能按"（按夜数解锁），
## 这张表管"按了之后有没有场景接住"。第 6 夜之后 3F..6F 都解锁了，
## 但那几层还没建 —— 两个条件必须分开写。
##
## 代号用 CODES 里那套（"B1" / "2F"），不是节点名（"f_b1"）。
const EXIT_FLOORS := ["B2", "B1", "2F", "3F", "4F", "5F", "6F"]
const PER_FLOOR := 0.95
const LURCH := 0.55
## 车厢晃动幅度（米）。**很小** —— 再大就晕，这是电梯不是地震。
const SHAKE := 0.006

const SW := "f_free"
const OPENER := "f_open"

## 面板上刻字的那几块名牌。**不是每层都有** —— 只有已经定了名字的层才刻，
## 空着的层保持素面，读作"这层还没开"。
## 6F「高层工作室」是 2026-09-02 加的（原来这名字在 B2，但"高层"在地下二层
## 自相矛盾；挪到顶楼之后既是楼层也是管理层，双关才立得住）。
const TAGS := {"tag_b2": "EL_N_B2", "tag_b1": "EL_N_B1",
		"tag_1f": "EL_N_1F", "tag_2f": "EL_N_2F", "tag_3f": "EL_N_3F",
		"tag_4f": "EL_N_4F", "tag_5f": "EL_N_5F", "tag_6f": "EL_N_6F"}

## 名牌那三行立体字的字体 / 字号 / 行盒高度 / 厚度。
## **只能用 cjk.ttf**：TextMesh 靠字体轮廓挤出来，点阵的 .fnt 没有轮廓。
const TAG_FONT: Font = preload("res://2d/ui/font/cjk.ttf")
const TAG_FS := 56
const TAG_H := 0.036
const TAG_DEPTH := 0.0018
const I18N := preload("res://code/i18n.gd")
## 拿来当类型用，好让 `PDATA.Rank.STAFF` 在**编译期**就解析得出来。
## 直接写 `PlayersData.Rank.STAFF` 走的是运行时查找，拼错了要跑到那一行才炸。
## 跟本文件 I18N 那行同一个路子。
const PDATA := preload("res://code/players_data.gd")

## 拨模式开关（自由值班 <-> 自定义值班）最低要这一级。
## 用户令 2026-08-29：**正式员工以上**才能选自定义夜，实习生按了弹「权限不足」。
const SW_RANK := PDATA.Rank.STAFF
## 到站提示 / 开门声（用户令 2026-08-30）。
##
## **`elevator_here` 取代了原来的 `elevator_ding.wav`**，没有叠着放 ——
## 两个都是"到站"这一刻的提示音，同时响会糊成一团。
## 旧的 ding 文件还在 audio/sfx/ 里，想要两层叠加说一声就加回来。
const S_HERE := preload("res://audio/sfx/elevator_here.mp3")
## 开门和关门**共用这一条**（用户令 2026-08-30）。
## 常量名不叫 S_DOOR_OPEN 就是为了这个 —— 文件名里带 open，
## 但它两个方向都在放，名字跟着文件走会让人以为关门另有一条。
## 电梯门开关本来就是同一套机构、同一个声音，倒放都听不出来。
const S_DOOR := preload("res://audio/sfx/elevator_door_open.mp3")
## 面板按键声（用户令 2026-08-30：**全部按钮**点了都响）。
## 文件名用的是连字符，跟别的下划线命名不一样 —— 保持素材原名，别改。
const S_BTN := preload("res://audio/sfx/elevator-button-press.mp3")
const BTN_DB := -5.0

## 运行声（用户令 2026-08-30：「只有运行才播放，不动不放」）。
##
## 挂在 `_set_state` 上，不是挂在 `_depart_to` / `_arrive` 两头 ——
## 那样只覆盖"正常跑完一趟"这一条路径，以后要是加了急停、自由模式直达、
## 或者中途被别的逻辑扳去别的状态，声音就会**留在那儿一直响**。
## 挂状态机的话判据只有一条：**当前状态不是 MOVING 就一定不响**。
##
## 素材 23 秒，最长一趟（B2→6F）是 LURCH + PER_FLOOR*7 = 7.2 秒，
## 跑不到头，所以 .import 里的 loop=false 不用改。
const S_RUN := preload("res://audio/sfx/elevator.mp3")
## 用户令 2026-08-30「电梯声音提高 30%」。
## 分贝是**对数**的，直接把 -6 写成 -7.8（数值加 30%）是反的、还更小声。
## 幅度乘 1.3 对应 20*log10(1.3) = +2.28 dB，所以 -6.0 + 2.28 = -3.72。
const RUN_DB := -3.72
## 到站不硬切。23 秒的马达录音在中间被 stop() 掐断很难听，
## 淡出 0.22 秒盖过去；到站的"叮"正好也在这一刻，听不出接缝。
const RUN_FADE := 0.22

var state := CLOSED
var free_mode := false
var floor_at := 2                  ## 当前停靠层下标（出发层 1F = 2）
var lit := ""                      ## 点亮的那颗键，同时只有一颗
var deny := ""

## 三块名牌共用的那份材质（第一次刷的时候从 .tscn 那份 duplicate 出来）。
var _tag_mat: Material = null                     ## 正在报红的那颗（锁着的楼层，或权限不够的开关）

var _door_l: Node3D
var _door_r: Node3D
var _dead: Array[Node3D] = []
var _l0 := Vector3.ZERO
var _r0 := Vector3.ZERO
var _tw: Tween
var _player: Node3D
var _block: CollisionShape3D
var _sfx: AudioStreamPlayer
var _sfx_btn: AudioStreamPlayer     ## 面板按键声，跟 _sfx 分开
var _run: AudioStreamPlayer         ## 运行声，只在 MOVING 期间响
var _run_tw: Tween
var _await_exit := false
var _hold := 0.0
var _msg_key := "EL_PICK"
var _msg_timer := 0.0
var _ride := 0.0
var _ride_len := 0.0
var _from := 2
var _to := 2

@onready var lbl_disp: Label3D = $panel/disp
@onready var lbl_night: Label3D = $panel/night
@onready var lbl_status: Label3D = $panel/status


func _ready() -> void:
	var root := owner if owner else get_parent()
	_door_l = root.get_node_or_null(^"room/ele_door_l")
	_door_r = root.get_node_or_null(^"room/ele_door_r")
	if _door_l == null or _door_r == null:
		# **不静默失败**，否则表现是「点了开始什么都没发生」，很难查。
		push_error("电梯：找不到 room/ele_door_l|r，门动不了")
	else:
		_l0 = _door_l.position
		_r0 = _door_r.position
	# 只剩 ele_seam 一块（ele_void 已删）。**还是用循环不展开写死**：
	# _dead 是个数组，_set_state 那边本来就是遍历它，以后再添一块不用改结构。
	for p in [^"room/ele_seam"]:
		var d := root.get_node_or_null(p) as Node3D
		if d:
			_dead.append(d)

	# 后墙的门洞：room/wall_back 是**一整块实心板**（room_shell 建的），
	# 电梯门只是贴在它表面上、从来没挖过洞。elevator/wall 底下那三块
	# （左垛/右垛/门楣）已按原墙包围盒摆好，这里只把材质取过来保证同色。
	# 藏原墙那条写在 .tscn 里，所以编辑器里看到的也是有洞的。
	var wb := root.get_node_or_null(^"room/wall_back") as MeshInstance3D
	if wb:
		var m: Material = wb.get_active_material(0)
		if m:
			for patch in ($wall as Node3D).get_children():
				(patch as MeshInstance3D).material_override = m
		wb.visible = false

	_player = root.get_node_or_null(^"player")
	_block = root.get_node_or_null(^"collide/door_block")
	# **只有到站提示音**（用户令：其余音效先不加）。
	# 提示音播放器。stream 按事件现换（到站 / 开门），
	# 所以这里不预设 —— 预设了下面 _cue() 第一次换还得多判一次。
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx_cue"
	add_child(_sfx)
	# 按键声**单独一个播放器**，不跟 _sfx 共用：门正在开/关的时候按键
	# 是很常见的操作，共用的话按一下就把开门声掐掉了。
	_sfx_btn = AudioStreamPlayer.new()
	_sfx_btn.name = "sfx_btn"
	_sfx_btn.stream = S_BTN
	_sfx_btn.volume_db = BTN_DB
	add_child(_sfx_btn)
	_run = AudioStreamPlayer.new()
	_run.name = "sfx_run"
	_run.stream = S_RUN
	_run.volume_db = RUN_DB
	add_child(_run)

	_set_block(true)
	I18n.locale_changed.connect(_on_locale)
	_refresh_text()


func _exit_tree() -> void:
	if I18n.locale_changed.is_connected(_on_locale):
		I18n.locale_changed.disconnect(_on_locale)
	_shake(0.0)


func _on_locale(_c: String) -> void:
	_refresh_text()


# ================================================================ 文字
## 显示屏 / 第 n 夜 / 状态行 / 三块楼层名牌。
## **十颗按键上的字不在这儿** —— 那些是热点，由 start.gd 跟外面六块牌子
## 一起刷（字体、字号、命中框是同一套算法）。
func _refresh_text() -> void:
	# 楼层号两种语言一样，**钉死 term5x7**，别跟 locale 换 ——
	# 换了就是同一串字符在中英之间一大一小。
	lbl_disp.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl_disp.font = load(I18N.F_TERM)
	lbl_disp.font_size = I18N.FONT_SIZE_BODY
	lbl_disp.pixel_size = 0.10 / float(I18N.FONT_SIZE_BODY)
	lbl_disp.outline_size = 8
	lbl_disp.outline_modulate = Color(0.02, 0.025, 0.035, 1.0)
	lbl_disp.text = CODES[floor_at]
	lbl_disp.modulate = (Color(1.5, 1.05, 0.45) if state == MOVING
			else Color(0.62, 1.35, 0.85))

	for l in [lbl_night, lbl_status]:
		_style(l, 0.064)
	# **格式化之后才上屏**：csv 里那条是 NIGHT 加百分号 d，而 term5x7 里
	# 根本没有百分号这个字形，原样显示出来就是个豆腐块。
	#
	# 第 6 夜起不再显示数字，改成「正式值班」（用户令 2026-08-30）——
	# 那一档的 key 里**没有 %d**，所以不能无脑往上套格式化，
	# 套了会报 "not all arguments converted"。
	var _n := night_now()
	# EL_NIGHT / EL_DUTY 两个 key 都带 %d（见 players_data.gd 的 DUTY_FROM），
	# 所以不用再分峐 —— night_key() 挑 key，这里统一填数。
	lbl_night.text = tr(PlayersData.night_key(_n)) % _n
	lbl_night.modulate = Color(0.5882, 0.8039, 0.8235)
	lbl_status.text = "" if _msg_key.is_empty() else tr(_msg_key)
	if _msg_key == "EL_DENIED":
		lbl_status.modulate = Color(1.35, 0.72, 0.60)
	elif _msg_key == "EL_FREE_ON" or _msg_key == "EL_ARRIVED":
		lbl_status.modulate = Color(1.35, 1.13, 0.79)
	else:
		lbl_status.modulate = Color(0.5882, 0.8039, 0.8235)

	for nm in TAGS:
		_put_tag(String(nm), tr(TAGS[nm]))


## 楼层名牌（B2 / B1 / 1F 旁边那三行小字）。**跟按键上的字一样是真几何**
## （用户令 2026-08-30），不是 Label3D —— 它们是刻在金属盘上的铭牌，
## 从侧面看得有厚度。做法和 start.gd 的 `_put_mesh()` 一模一样，
## 那边的长注释（为什么只能用 cjk.ttf、为什么复用 TextMesh 实例）适用于这里。
##
## **Z 要比金属盘正面靠前 0.2 毫米**：盘中心 -7.40、厚 0.03 -> 正面 -7.385。
## 正好齐平就是共面 z-fighting。
func _put_tag(nm: String, txt: String) -> void:
	var mi := $panel.get_node_or_null(NodePath(nm)) as MeshInstance3D
	if mi == null:
		return
	var tm := mi.mesh as TextMesh
	if tm == null:
		tm = TextMesh.new()
		mi.mesh = tm
	tm.font = TAG_FONT
	tm.font_size = TAG_FS
	tm.pixel_size = TAG_H / float(TAG_FS)
	tm.depth = TAG_DEPTH
	tm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tm.text = txt
	mi.position.z = -7.3830
	# 名牌**比按键上的字暗一档**：它是说明不是可按的东西，一样亮的话
	# 眼睛分不出哪个能点。整组共用一份材质就行 —— 名牌不需要 hover 高亮。
	if _tag_mat == null:
		var base := mi.material_override
		_tag_mat = (base.duplicate() if base else StandardMaterial3D.new())
		var tm2 := _tag_mat as StandardMaterial3D
		if tm2:
			tm2.albedo_color = Color(0.46, 0.58, 0.61)
			tm2.emission = Color(0.30, 0.40, 0.43)
			tm2.emission_energy_multiplier = 0.22
	mi.material_override = _tag_mat


func _style(l: Label3D, h: float) -> void:
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.font = I18n.ui_font()
	var fs := I18n.ui_font_size(I18N.FONT_SIZE_BODY)
	l.font_size = fs
	l.outline_size = int(round(float(fs) * 0.14))
	l.pixel_size = h / float(fs)
	l.outline_modulate = Color(0.02, 0.025, 0.035, 1.0)


func _say(key: String, secs: float) -> void:
	_msg_key = key
	_msg_timer = secs
	_refresh_text()


# ================================================================ 对外
## **直接把人放进车厢**，停在 `code` 那一层，门关着、面板可按（RIDING）。
##
## 从别的楼层走回电梯时用：2F 点了「去电梯」-> walk.gd 记下 Global.board_from
## -> 切到 start.tscn -> start.gd 调这里。人不该先被扔回活动室再自己走进来 ——
## 他刚才明明是走进电梯的。
##
## ## 为什么落在 ARRIVED，不是 RIDING
##
## 两个状态都是"门关着、面板能按"，差别只在**按「开门」会发生什么**：
##
##   RIDING  -> `_open()`      把门拉开，人走出去 —— 走进的是 **1F 活动室**，
##                             因为 start.tscn 的车厢门就开在那儿
##   ARRIVED -> `_arrive_open()` 先看当前是哪一层：是出口楼层就发 `depart`，
##                             由 start.gd 切到那一层的场景
##
## 人是从 2F 走进来的，再点开门当然该回 2F（用户令）。所以必须是 ARRIVED。
## 落在 RIDING 的话，2F 上车 -> 点开门 -> 人出现在一楼活动室里，
## 而面板上明明写着 2F。
##
## **这条对以后每一层都成立**：`_arrive_open()` 查的是 `EXIT_FLOORS`，
## start.gd 查的是 `FLOOR_SCENE`。新加一层只要往这两张表里各写一行，
## 上车 / 开门这条路一个字都不用改。
##
## 门是**关着的**：走进电梯、门在身后合上，这是一次移动的结尾，不是新开一趟。
func board_at(code: String) -> bool:
	var idx := CODES.find(code)
	if idx < 0:
		# 楼层代号对不上。**不静默** —— 静默的表现是"人回到活动室里"，
		# 看着像根本没写这个功能。
		push_error("电梯：没有 %s 这一层（CODES = %s）" % [code, str(CODES)])
		return false
	floor_at = idx
	# `_from` / `_to` 一起对齐：不对齐的话下一次 _depart_to 会拿旧的 _from
	# 去算行程长度，楼层数一多就是"跑了两秒才到隔壁层"。
	_from = idx
	_to = idx
	if _player and _player.has_method(&"place"):
		_player.place(CAR_MID, CAR_FACE)
	_set_lit("")
	_set_block(true)
	# **quiet**：不放到站那声"叮"。人是自己走进来的，不是坐上来的。
	_set_state(ARRIVED, true)
	_say("EL_ARRIVED", 0.0)
	print("[elevator] 直接上车，停在 %s（ARRIVED，再点开门就回这一层）" % code)
	return true


## 外面那块 START 牌子 —— 叫电梯。
func request_open() -> bool:
	if state != CLOSED:
		return false
	_await_exit = false
	_open()
	return true


## 按了面板上的某一颗键。nm 是 elevator/panel 底下那些 Area3D 的名字。
##
## start.gd 把所有 `f_*` 热点都转到这儿（8 个楼层键 + f_free 模式开关 +
## f_open 开门键），所以按键声放在**函数最开头**就等于"全部按钮"都覆盖到，
## 一处不漏。
##
## **放在所有早退之前**：按了没权限的开关、锁着的楼层、或者正在跑的时候
## 按楼层键，这些都会 return，但**键还是被按下去了**，得有反馈。
## 真电梯也是这样 —— 按下去咔哒一声，亮不亮是另一回事。
## 按不了的那几种另有红光 + 提示语说明原因（见下面 _set_deny）。
func pick(nm: String) -> void:
	if _sfx_btn:
		_sfx_btn.play()
	if nm == SW:
		# 模式开关在到站之后也要能拨 —— 人到了 B1、按开门之前
		# 才想起来要自定义夜，不该逼他先坐回去。
		if state != RIDING and state != ARRIVED:
			return
		# **权限不够就只报红，不改状态**。跟锁着的楼层走同一套反馈，
		# 玩家不用去猜"是我没按到还是它不让我按"。
		if not PlayersData.has_rank(SW_RANK):
			_say("EL_DENIED", 2.6)
			_set_deny(SW)
			return
		free_mode = not free_mode
		_say("EL_FREE_ON" if free_mode else "EL_FREE_OFF", 3.0)
		free_toggled.emit(free_mode)
		return

	if nm == OPENER:
		# 到站之后按它才是「出去」；还没出发时按它 = 反悔，直接开门放人出去。
		if state == ARRIVED:
			_arrive_open()
		elif state == RIDING:
			_await_exit = true
			_open()
		return

	# **到站之后只要不出去就还能接着选**（用户令 2026-08-29）：
	# 电梯是一直坐着的，到了 B1 不想下也可以再按 1F 回去。
	# 只有 MOVING（正在跑）和门没关上的那几个状态不接受选层。
	if state != RIDING and state != ARRIVED:
		return
	if not is_reachable(nm):
		# **红光而不是琥珀**（用户令 2026-08-29「按钮不能按下的时候发红色的光」）：
		# 按下去毫无反应读起来像键坏了，用选中那档琥珀又像"要去了"。
		# 红光跟着提示语一起亮 2.6 秒，然后自己灭。
		# B2 是**按级别**锁的（要老板级），别的层是按夜数锁的 ——
		# 两种拦法给两句不同的话，玩家才知道该去熬夜还是该去查案。
		_say("EL_DENIED" if nm == "f_b2" else "EL_CLOSED", 2.6)
		_set_deny(nm)
		return
	_set_deny("")
	_set_lit(nm)
	_depart_to(NODES.find(nm))


func is_riding() -> bool:
	return state == RIDING


## 这一趟要去第几层（下标，对 CODES）。**只读，2026-09-12 加的，不改任何行为。**
##
## 门外门楣上那块楼层指示（code/start_anim.gd）要它：箭头得在**出发那一刻**
## 就知道往上还是往下。只看 `floor_at` 的话得等第一次跨层才看得出来，
## 而且跑到最后一段 `floor_at` 已经等于目标层了，差值归零 —— 箭头会在
## 快到站时自己灭掉，隔壁层那种只跨一次的短程几乎全程都不亮。
##
## 不在跑的时候 `_to == floor_at`，所以随时问都是安全的。
func target_floor() -> int:
	return _to


## 「第几夜」的**唯一出处**。显示屏和楼层解锁都读它 ——
## 两边各读各的话，会出现"面板写着第 1 夜、4 楼却开着"这种自相矛盾。
##
## 读的是**存档**不是 Global.night：楼层解锁是长期进度，
## 必须活过关掉游戏；Global 那份每次开进程都从 1 开始。
func night_now() -> int:
	return maxi(1, int(PlayersData.get_v("night")))


## 这一层现在去得了吗。**判"能不能去"的唯一入口**，别在别处另写一份。
func is_reachable(nm: String) -> bool:
	if nm == "f_1f" or nm == "f_b1":
		return true             # 出发层 + 正片，一直开着
	# **B2 顶级研发部要老板级**（用户令 2026-09-09）。
	#
	# 老板级只有一条来路：收齐 6 份证据、把举报信发出去
	# （`PlayersData.win_boss()`）——也就是**打通老板结局**。所以 B2 是
	# 老板结局之后才开的一层，那盘录音带是给已经掀翻过 CEO 的人听的。
	#
	# 按级别而不是按夜数：夜数是"熬了几个通宵"，级别是"你查到哪一步了"。
	# 这一层的门后面是首席研究员的自白，该由后者来开。
	if nm == "f_b2":
		return PlayersData.has_rank(PDATA.Rank.BOSS)
	if FLOOR_NIGHT.has(nm):
		return night_now() >= int(FLOOR_NIGHT[nm])
	return false


# ================================================================ 内部
func _set_deny(nm: String) -> void:
	if deny == nm:
		return
	deny = nm
	denied.emit(nm)


func _set_lit(nm: String) -> void:
	if lit == nm:
		return
	lit = nm
	lit_changed.emit(nm)


## `quiet` = 别放这次状态自带的提示音。
##
## 目前只有 `board_at()` 用它：人是**自己走进车厢**的，不是坐电梯到站的，
## 放"叮——到了"那一声就完全错了 —— 那句话的意思是"你要的楼层到了"。
## 但状态又必须是 ARRIVED（理由见 board_at），所以只好把声音单独摘出来。
func _set_state(s: int, quiet := false) -> void:
	if state == s:
		return
	state = s
	# 运行声：进 MOVING 就响，离开就收。上面那个 `state == s` 的早退
	# 保证同一状态不会重复 play()。
	if s == MOVING:
		_run_play()
	else:
		_run_fade()
	# 到站提示 / 开关门声。**跟运行声一样挂状态机不挂具体函数** ——
	# _open() 有三个调用点（外面按 START、到站按开门、兜底那条），
	# _close() 也有三个（超时自动关、人走开、点关门），
	# 挂状态机只用写一次，而且以后多一条路径也不会漏。
	if quiet:
		pass
	elif s == ARRIVED:
		_cue(S_HERE)
	elif s == OPENING or s == CLOSING:
		_cue(S_DOOR)
	# 离开 RIDING 就把红光收掉 —— 门都关了/车都走了还亮着一颗红的很奇怪。
	if s != RIDING:
		_set_deny("")
	state_changed.emit(s)
	_refresh_text()


## 放一条一次性提示音。同一个播放器换 stream ——
## 到站和开门隔着至少一次点击，不会撞车。
func _cue(st: AudioStream) -> void:
	if _sfx == null:
		return
	_sfx.stream = st
	_sfx.play()


## 运行声：从头放。**先把上一次的淡出 tween 杀掉并把音量扳回来** ——
## 不然"到站立刻又出发"会接着上一次没淡完的音量继续放，越跑越小声。
func _run_play() -> void:
	if _run == null:
		return
	if _run_tw != null and _run_tw.is_valid():
		_run_tw.kill()
	_run.volume_db = RUN_DB
	_run.play()


func _run_fade() -> void:
	if _run == null or not _run.playing:
		return
	if _run_tw != null and _run_tw.is_valid():
		_run_tw.kill()
	_run_tw = create_tween()
	_run_tw.tween_property(_run, "volume_db", -40.0, RUN_FADE)
	# **淡完必须真的 stop()**：只把音量压到 -40 的话流还在跑，
	# 23 秒的素材会一直占着播放器，下一趟 _run_play() 也接不上头。
	_run_tw.tween_callback(_run.stop)


## 门扇挡人的碰撞盒。**开门时必须关掉**，否则门画着开了人还是走不进去。
func _set_block(on: bool) -> void:
	if _block:
		_block.disabled = not on


func _shake(v: float) -> void:
	if _player and _player.has_method(&"set_shake"):
		_player.set_shake(v)


func _open() -> void:
	if _door_l == null:
		return
	_set_state(OPENING)
	_set_block(false)
	# 挡光板/中缝**一开始就藏**：门一分开就该看得见车厢里，
	# 留到最后藏的话整个开门过程中门缝里是一块黑板。
	for d in _dead:
		d.visible = false
	_door_l.visible = true
	_door_r.visible = true
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(_door_l, "position:x", _l0.x - DOOR_TRAVEL, DOOR_TIME)
	_tw.tween_property(_door_r, "position:x", _r0.x + DOOR_TRAVEL, DOOR_TIME)
	await _tw.finished
	# 全开之后把门扇藏掉：它们退到门洞两侧的墙面上，正好压在左边那块公告板
	# （room/board-1）上，看着像门板飞出来贴在墙上了。藏的这一下发生在门已经
	# 退出去 96% 的时候，基本看不出来。
	_door_l.visible = false
	_door_r.visible = false
	_hold = HOLD
	_set_state(OPEN)


func _close() -> void:
	if _door_l == null:
		return
	_set_state(CLOSING)
	_door_l.visible = true
	_door_r.visible = true
	if _tw:
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(_door_l, "position:x", _l0.x, DOOR_TIME)
	_tw.tween_property(_door_r, "position:x", _r0.x, DOOR_TIME)
	await _tw.finished
	for d in _dead:
		d.visible = true
	_set_block(true)
	if _in_car():
		_set_state(RIDING)
		_say("EL_PICK", 0.0)
	else:
		_set_state(CLOSED)


## 人**完全**进来了没有 —— 用来决定要不要主动关门。
func _stepped_in() -> bool:
	return _in_car(IN_Z)


## 人在不在车厢里（宽松判定）—— 关门之后据此决定 RIDING 还是 CLOSED。
func _in_car(z_gate: float = CAR_Z) -> bool:
	if _player == null:
		return false
	var p := _player.global_position
	return p.z < z_gate and p.x > 0.10 and p.x < 2.20


## 出发。楼层显示一层层跳，车厢跟着晃。
func _depart_to(idx: int) -> void:
	if idx == floor_at:
		# 按了自己现在这一层。真电梯也是什么都不做 ——
		# 不拦的话会走一段 0.55 秒的"起步再到站"，白抖一下还叮一声。
		_say("EL_ARRIVED", 0.0)
		return
	_from = floor_at
	_to = idx
	_ride_len = LURCH + PER_FLOOR * absf(float(idx - floor_at))
	_ride = _ride_len
	_say("EL_MOVING", 0.0)
	_set_state(MOVING)


## 到站：停晃、叮一声、只剩「开门」可按。
func _arrive() -> void:
	floor_at = _to
	# **到站就灭灯**，跟真电梯一致；而且到站之后还能接着选别的层，
	# 留着上一趟的琥珀灯会让人以为"还没到"。当前在几层看显示屏。
	_set_lit("")
	_shake(0.0)
	# 提示音不在这儿放了 —— 交给 _set_state(ARRIVED) 那条统一处理，
	# 免得"到站"这件事有两个出声的地方。
	_say("EL_ARRIVED", 0.0)
	_set_state(ARRIVED)


## 到站之后按了「开门」。
func _arrive_open() -> void:
	var code: String = CODES[floor_at]
	if code == "B1":
		# 值班楼层 = 正片。**淡黑和切场景交给 start.gd** —— 黑幕在它那边。
		#
		# 门声要**手动补一下**（用户令 2026-08-30）：这条分支不走 `_open()`，
		# 状态也不进 OPENING，所以挂在 _set_state 上的那声开门音落不下来 ——
		# 按下去只有"咔哒"一声然后画面就黑了，读起来像按键没生效。
		# start.gd 那边是先淡黑再切场景（_leave 里 await black_in），
		# 淡黑这一段正好够听见门开始拉开，然后切进值班室。
		_set_lit("")
		_cue(S_DOOR)
		depart.emit(free_mode, code)
		return
	if code != "1F" and code in EXIT_FLOORS:
		# **2F 走这里**（2026-08-31）。跟 B1 同一条路：自己不切场景，
		# 只把"到站了、可以走了"发出去，start.gd 接着淡黑再切。
		#
		# 门声同样要**手动补一下** —— 这条分支不走 `_open()`、状态也不进
		# OPENING，挂在 _set_state 上的那声开门音落不下来，按下去只有"咕嗒"
		# 一声然后画面就黑了，读起来像按键没生效。
		#
		# free_mode 照传，但**只对 B1 有意义** —— 自由值班是夜班的玩法，
		# 上二楼逃不开它。怎么分派是 start.gd 的事。
		_set_lit("")
		_cue(S_DOOR)
		depart.emit(free_mode, code)
		return
	if code != "1F":
		# 3F..6F：按得动、到得了，但**还没建**。不拦这一下的话，
		# 开门会把人放回 1F 的活动室 —— 而面板上明明写着 4 楼，
		# 读起来就是穿模。
		_say("EL_CLOSED", 2.6)
		return
	_set_lit("")
	_await_exit = true
	_open()


func _process(dt: float) -> void:
	if _msg_timer > 0.0:
		_msg_timer -= dt
		if _msg_timer <= 0.0:
			# 回落到这个状态**该常驻的那一句**。以前只认 RIDING，
			# 于是在 ARRIVED 按一颗锁着的键，提示过期后状态行会变成空白。
			var back := ""
			if state == RIDING:
				back = "EL_PICK"
			elif state == ARRIVED:
				back = "EL_ARRIVED"
			_say(back, 0.0)
			_set_deny("")

	if state == MOVING:
		_ride -= dt
		_shake(SHAKE)
		# 显示屏按剩余比例插值出「现在到第几层了」
		var k: float = clampf(1.0 - _ride / maxf(_ride_len, 0.001), 0.0, 1.0)
		var cur: int = int(round(lerpf(float(_from), float(_to), k)))
		if cur != floor_at:
			floor_at = cur
			_refresh_text()
		if _ride <= 0.0:
			_arrive()
		return

	# **兜底**：门关着、人却在车厢里 —— 只可能是「卡在门口」那种漏网情况。
	# 直接扶正成 RIDING，别让人被闷在一部按不动的电梯里。
	if state == CLOSED and _in_car():
		_set_state(RIDING)
		_say("EL_PICK", 0.0)
	if state != OPEN or _player == null:
		return
	_hold -= dt
	if _await_exit:
		# 这一趟要**等人真的走出去**再关。不等的话门一开就检测到「人还在里面」
		# 又关上，人被关死在车里。
		if _player.global_position.z > OUT_Z:
			_await_exit = false
			_close()
	elif _stepped_in():
		_close()
	elif _hold <= 0.0:
		_close()
