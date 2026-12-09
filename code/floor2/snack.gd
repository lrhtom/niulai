extends Sprite2D

## 挂在 fix_room.tscn 的 `bg/cam_yunque/display_screen/map/snack_dot` 上 ——
## 云雀监控地图上那条**蛇**：平时看不见，按音波探测才闪三下（用户令 2026-09-01）
##
## ## `extends` 从 Node 改成了 Sprite2D
##
## 这个节点本来就是 Sprite2D，但 `extends Node` 的话 `self` 在脚本里只是个 Node，
## 碰不到 position / modulate —— 而这两个正是本脚本要动的东西。
## 同 fix_room_light.gd 的改法，节点本身没动。
## （**不能靠 `self as Sprite2D` 绕过**：静态分析里 self 的类型就是本脚本，
##   本脚本又不是 Sprite2D 的子类，编译期当场 "Invalid cast"，整份脚本加载不了。
##   1F 的 code/snack.gd 踩过这个坑，它是用 get_node(".") 退回 Node 再转的。）
##
## ## 节点位置**从监控里那些标记读**，不信表里的 px（重要）
##
## 用户说「snack_data 的 px 代表蛇在监控的位置」「节点位置在监控里面有标记」——
## 那些标记就是场景里 `dot_local/01`..`13` 那 13 块 Label，加上 `player_point_dot`
## 那块 "you" = 14 号（表里写着「#玩家位置」）。
##
## **表里现有的 px 跟标记对不上**，而且不是差一点，是完全不同的坐标系：
##
##   · 地图局部坐标只有 x ±460 / y ±280（map_2f.png 是 920x560，居中摆），
##     可表里 10 号写着 x=1177 —— 出图两倍远。
##   · 11/12/13/14 四个的 px 一模一样，都是 (973, 391.5)，明显还没填。
##   · 标记里 05/06/10/11 的 y 精确相同（106.09，用户排成一行），
##     px 里这四个却是 392.5 / 428 / 551.5 / 391.5，四个都不一样。
##
## 所以 `_sync_marks()` 在 `_ready` 里**用标记把 px 覆盖掉**，之后所有位置都读
## `px` —— 用户说的语义（px = 蛇在监控上的位置）成立了，而值来自那些手摆的标记。
## 好处是以后在编辑器里挪标记，蛇跟着走，不用回来改代码
## （同 memory/dont-fix-user-placed-transforms：场景里手摆的位置是作品内容）。
## 覆盖只发生在**运行时的内存里**，磁盘上那张表一个字没动；启动时会把新旧值
## 全打出来，想固化的话照着抄回去就行。
##
## ## 走法：next_path 里出现几次就是几分之几的概率
##
## `next_path` 是**带权重的候选表**，重复次数就是权重 —— 1 号的 [2,2,5,5,5]
## 是「四成去 2 号、六成去 5 号」。直接 pick_random() 就是按权重抽。
##
## ## 14 号（玩家）：灯是开的就跳杀，灯是关的就被弹开（用户令 2026-09-01）
##
## 判定在**下一步的时间到了**那一刻做，不是刚爬到就做 —— 也就是说爬到你脚边
## 之后还有一个完整的移动间隔可以反应（灯全亮时约 2.4 秒，修得越多越短）。
##
##   灯开着  -> `jumpscares()`，16 帧演完进 shift_over（**不是值班那张 game_over**）
##   灯关着  -> **瞬移**到 14 号 next_path 里随便一个（[1,2,4,7,9,12]）
##
## 后一条是瞬移不是平移：它不是"爬走"，是黑暗里一下子没了 ——
## 用 1 秒滑回去的话，玩家会看着那个三角慢悠悠地退，紧张感当场归零。
##
## 于是这一班的核心权衡成立了：**灯开着才能修，灯开着才会被咬**。
##
## ⚠ **现在没有任何一条 next_path 指向 14**（1..13 全都不含），所以这套判定
## 暂时触发不了。要让它能触发，给 8 / 10 / 13 号里靠玩家最近的那几个
## 加上 14 —— 那是玩法数值，不该由代码替你决定。`_ready` 里会为此报一句警告。

## 起点。场景里 snack_dot 摆在 (-102, 0)，正是 01 号标记的位置。
const START := 1
## 14 号 = 玩家，它的标记是 `player_point_dot` 那块 "you"，不在 dot_local 底下。
const PLAYER_NODE := 14
## 平移到下一个节点用多久（用户令：1 秒）。
const STEP_SECS := 1.0

## ---- 被咬死之后去哪儿（用户令 2026-09-02）----
##
## **不是 game_over.tscn**。用户令：「值班的游戏结束/胜利和其他楼层的不一样」。
## 值班室那张事故单上印着第几夜 + 几点死的，因为守夜本来就是跟钟表赛跑；
## 兼职这一班没有那口钟，把时间摆上去只会骗人 —— 所以走 shift_ 那一套，
## 跟 shift_win / shift_fail 同一个脚本、同一套版面，**一个时间都不显示**。
const OVER_SCENE := "res://shift_over.tscn"
## 看完结算页回哪儿：跟干成了、没干完两条路一样，回 2F 走廊东（维修室门外）。
## **跟 days_off.gd 里那两个常量是同一件事**，改一处记得改另一处。
const BACK_SCENE := "res://floor_scene/floor2.tscn"
const BACK_ROOM := 9


## ---- 跳杀（art/script/build_jumpscare.py 渲的 4x4 雪碧图）----
## 帧数、帧率、缩放跟 code/wolf.gd 那套一致 —— 五只玩偶的跳杀手感该是一样的。
## **只有 JS_HOLD 不一样**，见那个常量下面的说明。
##
## 用 preload 不用 load：跳杀最忌讳「触发了顿一下才出来」，必须编译期解析、
## 开局就驻留。代价是 17 MB 贴图一直占着显存。
const JS_SHEET := preload("res://2d/fx/jumpscare/snack.png")
const JS_COLS := 4
const JS_ROWS := 4
const JS_FRAMES := 16
const JS_FPS := 24.0        ## 16 帧 / 24 = 0.667 秒
## 最后一帧再定格这么久，定完才切结算页。
##
## **1 秒，值班室那四只是 0.40**（用户令 2026-09-02「跳杀完后 1 秒再跳转」）。
## 故意跟 wolf/toy1/cats/mama_caw 分开：那四只咬完接的是值班事故单，
## 玩家早看过很多遍，拖长只是碍事；这条蛇咬完接的是兼职结算页，
## 而且一趟兼职最多只会发生这一次，定格久一点才看得清是谁摸上来的。
const JS_HOLD := 1.0
const JS_SCALE := 2.0       ## 单帧 1280x800 x2 = 2560x1600 = 视口原尺寸，不拉伸

## ---- 音波探测（用户令 2026-09-01）----
## 点一下：淡入淡出 3 次、一共 3 秒；这 3 秒里按钮不可用。
const PING_TIMES := 3
const PING_SECS := 3.0

var snack_data :=  {
	1: {
		"next_path": [2,2,5,5,5],
		"px": Vector2(590.0, 334.0),
	},
	2: {
		"next_path": [1,3,3,3,3,3,3,3,3,3,3],
		"px": Vector2(556.0, 407.5),
	},
	3: {
		"next_path": [4,5,5,5,5,5,5,5,5,5,5],
		"px": Vector2(650.0, 353.0),
	},
	4: {
		"next_path": [3],
		"px": Vector2(941.5, 426.5),
	},
	5: {
		"next_path": [1,3,6,6,6,6,6,6,6,6],
		"px": Vector2(608.5, 392.5),
	},
	6: {
		"next_path": [5,8,7,10,10,10,10,10],
		"px": Vector2(684.5, 428.0),
	},
	7: {
		"next_path": [6],
		"px": Vector2(394.5, 415.0),
	},
	8: {
		"next_path": [6,6,6,6,9],
		"px": Vector2(596.0, 428.5),
	},
	9: {
		"next_path": [8],
		"px": Vector2(886.0, 415.0),
	},
	10: {
		"next_path": [6,14,14,14,14,14,11,11,11,11,11],
		"px": Vector2(1177.0, 551.5),
	},
	11: {
		"next_path": [10,12,13,13,13,13,13,13,13,13,13],
		"px": Vector2(973.0, 391.5),
	},
	12: {
		"next_path": [11],
		"px": Vector2(973.0, 391.5),
	},
	13: {
		"next_path": [11,14,14,14,14,14,14,14,14,14],
		"px": Vector2(973.0, 391.5),
	},
	14: { #玩家位置
		"next_path": [1,2,4,7,9,12],
		"px": Vector2(973.0, 391.5),
	},
}

## 蛇现在在几号节点。别处（剧情、跳杀、雷达）想知道蛇在哪就读它。
##
## **正在滑行的那 1 秒里，`at` 已经是目的地**（`_hop()` 一抽到就写）。
## 两种写法总有一秒是"不准"的：写在滑行前，前半程偏早；写在滑行后，
## 后半程偏晚。选前者是因为判定（比如以后 14 号那条）该在**决定去哪**的
## 那一刻做，不该等它爬到。真要画面上的实时位置就读 `position`。
var at := START

## 正在探测。挡住重复点击 —— 按钮 disabled 已经挡了一道，
## 这是第二道（别处也可能直接调 ping()）。
var _pinging := false
## 位移那个 tween。换目标时要先掐掉上一个，不然两个 tween 抢同一个 position。
var _move_tw: Tween

## 那台平板上的音波探测按钮（场景里摆的，见 art/svg/gen_sonar_btn.py）。
## 路径：snack_dot -> map(..) -> display_screen(../..) -> sonar_button
@onready var sonar_button: BaseButton = get_node_or_null(^"../../sonar_button")

## 修复进度那份表在场景根上（mission.gd 的 `fix_ps`）。
##
## **用 `owner` 不数 `..`**：原来写的是 `../../../../..`（五层），
## 2026-09-01 平板屏加了页签之后中间多了一层 `page_sonar`，那串点就少了一格、
## 指到 `bg` 上去了。`owner` 永远是场景根，再往下套几层都不会断
## （cam_map.gd 的 `_find` 就是为同一类问题加的）。
@onready var _mission: Node = owner if owner else get_tree().current_scene
## 灯的开关在 `bg` 上（fix_room_light.gd 的 `lights_open`）—— 14 号那条要读它。
@onready var _light: Node = _mission.get_node_or_null(^"bg") if _mission else null

var _js_playing := false


func _ready() -> void:
	# 平时看不见。**用 alpha 不用 visible**：整段淡入淡出就是 tween 这一个属性，
	# 再叠一层 visible 只会多一个能跟它打架的开关。
	modulate.a = 0.0

	if sonar_button:
		sonar_button.pressed.connect(ping)
	else:
		push_warning("snack: 找不到 ../../sonar_button，音波探测按不了 —— "
				+ "确认 fix_room.tscn 的 display_screen 底下有这颗按钮")
	_warn_unreachable()
	if _mission == null or not ("fix_ps" in _mission):
		push_warning("snack: ../../../../.. 解析到 %s，上面没有 fix_ps —— "
				% ("null" if _mission == null else _mission.name)
				+ "移动间隔按修复进度为 0 算")

	# **等一帧再读标记**：那 14 块是 Label（Control），`size` 要等第一次排版
	# 之后才是真的；`_ready` 里立刻读会拿到 0，中心点全算成左上角。
	await get_tree().process_frame
	_sync_marks()
	at = START
	position = _pos(at)
	move()


# ============================================================ 走位
## 一直走。**原来是尾递归（末尾再调一次 move()），改成 while** ——
## 递归那版每跑一轮就多留一个挂起的协程帧，跑一整夜是几千个；
## 而且末尾那句 `move()` 不带参数，会把起点参数又重置一遍。
##
## `from` 保留是为了 `move(1)` 这种写法还能用（原来 _ready 里就是这么调的）。
func move(from: int = -1) -> void:
	if from > 0:
		at = from
		position = _pos(at)
	while true:
		await _wait_step()
		if not is_inside_tree():
			return                      # 场景被卸了，别继续 await 死节点的树
		# **到 14 号（玩家）的判定在这儿，不在 _hop 里**：用户令是
		# 「到 14 **并且下一步时间到了**」—— 也就是先给玩家一整个移动间隔
		# 去关灯，时间到了才结算。放进 _hop 就变成"刚爬到就结算"，没有反应窗口。
		if at == PLAYER_NODE:
			if _lights_on():
				await jumpscares()
				return                  # 演完已经切场景了，这个协程到此为止
			_flee()
			continue                    # 被弹开了，重新开始等下一步
		await _hop()


## 两次移动之间等多久。**公式原样保留，只是把 GDScript 没有的 sum() 换掉**。
##
##   ct 上限 = (1200*2 - sum(fix_ps)*2) / 10，每格 0.01 秒
##   -> 修复进度全 0 时 = 240 格 = 2.4 秒
##
## 两次移动之间等多久。**修得越多，蛇爬得越快。**
##
## ## 这条来回改过两次，写清楚免得又绕回去
##
##   2026-09-01  照修复进度算：`(1200*2 - sum(fix_ps)*2)/10` 格 x 0.01 秒
##   2026-09-02  六条改成六个小任务之后，一度改成恒定 3-5 秒
##   2026-09-02  用户令：**进度条保留，所以这条回退到"越来越快"**
##
## 现在 `fix_ps[i]` 只有 0 和 100 两个值（按下确定才锁死写 100），
## 所以总和是 0 / 100 / 200 ... / 600 六级台阶，等待时间跟着跳：
##
##     0 关   2.40 秒        3 关   1.80 秒
##     1 关   2.20 秒        4 关   1.60 秒
##     2 关   2.00 秒        5 关   1.40 秒
##                          6 关   1.20 秒（但那时候已经能下班了）
##
## 加上 STEP_SECS 那 1 秒，一格到下一格是 2.2 - 3.4 秒。
## **一关一跳、不是连续变快**：中途做到一半不算数，按下确定那一刻才提速 ——
## 玩家能明确感觉到"我刚交了一关，它变快了"，而不是莫名其妙越来越急。
##
## ## 一格是 0.01 **秒**，不是"一次 create_timer(0.01)"
##
## 最早那版是 `await create_timer(0.01).timeout` 然后 `ct += 1`。
## **定时器再短也至少要等一帧** —— 60 fps 下一格实际 16.7 ms 而不是 10 ms，
## 240 格就成了 4.0 秒；掉到 30 fps 是 8.0 秒，也就是机器越卡蛇越慢。
## 所以按 `delta` 累加真实时间，公式一个字没动，只是让"一格"真的是 0.01 秒。
##
## 上限**每帧重算**：交了一关立刻生效，不用等这一次等待走完。
func _wait_step() -> void:
	var ct := 0.0
	var wt := (float(1200 * 2 - _fix_sum() * 2) / 10.0)*randf_range(1,2)+300.0
	while ct < wt:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		ct += get_process_delta_time() / 0.01


## 六关里已经锁定的那几关加起来多少（0..600）。判定和求和都在 mission.gd ——
## 那六个数是它的，GDScript 又没有 sum()。
func _fix_sum() -> int:
	if _mission != null and _mission.has_method("fix_sum"):
		return int(_mission.call("fix_sum"))
	return 0


## 抽下一个节点，用 STEP_SECS 平移过去。
func _hop() -> void:
	var cur: Dictionary = snack_data.get(at, {})
	var path: Array = cur.get("next_path", [])
	if path.is_empty():
		push_error("snack: %d 号的 next_path 是空的，蛇卡在这儿了" % at)
		return
	var nxt: int = path.pick_random()
	if not snack_data.has(nxt):
		push_error("snack: %d 号的 next_path 指到不存在的 %d 号" % [at, nxt])
		return
	# **14 号（玩家）的判定不在这儿**，在 move() 的主循环里 ——
	# 用户令是「到 14 并且下一步时间到了」，所以是"爬到之后再等一个间隔"，
	# 不是"抽到 14 就当场结算"。这儿只管把它挪过去。
	at = nxt
	if _move_tw and _move_tw.is_valid():
		_move_tw.kill()
	_move_tw = create_tween()
	# SINE / IN_OUT：起步和收尾都软一点，读作"它在爬"，
	# 匀速直线更像"图标被拖过去"。时长仍然是整 1 秒。
	_move_tw.tween_property(self, "position", _pos(at), STEP_SECS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _move_tw.finished


## 某号节点在地图上的位置（= snack_dot 自己的父坐标系）。
func _pos(n: int) -> Vector2:
	var d: Dictionary = snack_data.get(n, {})
	if not d.has("px"):
		return Vector2.ZERO
	var p: Vector2 = d["px"]
	return p


# ============================================================ 摸到玩家
## 灯是开的：跳杀。播法照抄 code/wolf.gd —— 五只玩偶的跳杀该是一样的手感
## （定格时长除外，见 JS_HOLD）。
##
## ## 跳杀节点是**代码建的**，而且建在 CanvasLayer 上
##
## 值班室那边有个现成的 `player/jumpscare`；维修室这个场景没有。
## 建在 CanvasLayer 上而不是相机底下：这屋的相机会左右平移、待机还有 8 字飘移
## （floor2_player.gd 的 `_idle`），挂相机底下的话跳杀画面会跟着漂。
## CanvasLayer 不吃相机变换，坐标就是屏幕坐标。
func jumpscares() -> void:
	if _js_playing:
		return
	_js_playing = true
	print("[snack] 摸到玩家、灯还开着 -> 跳杀")

	var lay := CanvasLayer.new()
	lay.name = "snack_jumpscare"
	lay.layer = 90
	var js := Sprite2D.new()
	js.texture = JS_SHEET
	js.hframes = JS_COLS
	js.vframes = JS_ROWS
	js.centered = true
	js.scale = Vector2(JS_SCALE, JS_SCALE)
	js.frame = 0
	# CanvasLayer 的坐标就是屏幕坐标，(0,0) 在左上角 —— 得自己挪到正中。
	# **不能用 get_viewport_rect()**：headless 下它永远返回 64x64
	# （见 memory/godot-verify-loop），跳杀会缩在左上角一小块。
	js.position = Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 1600))
			) * 0.5
	# 吃掉鼠标：不挡的话跳杀正演着，玩家把鼠标挪到那两条竖条上，
	# 平板照样会滑进来（同 wolf.gd 的 _js_input_block）。
	var block := Control.new()
	block.mouse_filter = Control.MOUSE_FILTER_STOP
	block.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(js)
	lay.add_child(block)
	get_tree().root.add_child(lay)
	Global.play_jumpscare_sfx("snake")

	# 一帧一个 create_timer，**不按游戏帧走** —— 必须是固定时长，
	# 音效要跟它对齐、后面还接结算页。1/24 = 41.7 ms 比任何正常刷新率
	# 的一帧都长，所以不会被压帧。
	for i in JS_FRAMES:
		js.frame = i
		await get_tree().create_timer(1.0 / JS_FPS).timeout
	await get_tree().create_timer(JS_HOLD).timeout

	# 结算页要的三样。**这儿不发钱也不扣钱** —— 死了本来就没有工钱，
	# 页面上那行会显示 SHIFT_NOPAY（见 code/shift_result.gd）。
	Global.shift_report = {
		"pay": 0,
		"back_scene": BACK_SCENE,
		"back_room": BACK_ROOM,
	}
	# **不碰 Global.running**（2026-09-02）。它是"守夜进行中"那口钟的开关，
	# 兼职这一班压根没开过它。原来这儿写 `running = false` 是为了把值班室那张
	# 事故单上"几点死的"定住 —— 现在这一档换成了 shift_over，一个时间都不显示，
	# 那句话就没有理由存在了，留着反而可能把玩家真正的守夜给掐掉。
	#
	# **切场景之前必须自己把这一层收掉**（2026-09-02 修）。
	#
	# 它挂在 `get_tree().root` 上（为了不吃相机变换，见上面那段），而
	# `change_scene_to_file` **只释放 current_scene** —— 挂在 root 底下的东西
	# 一个都不动。不收的结果是：这张脸一直盖在结算页上面下不去，
	# 而且那块吃鼠标的 `block` 也还在，结算页「点击任意处返回」点了没反应，
	# 整局卡死在一张蛇脸上。
	#
	# 用 queue_free 不用 free：两者都排在帧末，中间不会插进一次绘制，
	# 所以不会闪出底下的维修室。立刻 free 的话就会闪 —— 切场景是延迟的，
	# 这一层却当场没了，中间那一帧看到的是还没换掉的旧场景。
	lay.queue_free()
	# **必须是最后一句**：change_scene_to_file 延迟到帧末执行，之后这个节点
	# 连同整棵场景一起被释放，后面再写代码就是跑在已释放的实例上。
	get_tree().change_scene_to_file(OVER_SCENE)


## 灯是关的：**瞬移**到 14 号 next_path 里随便一个，不是慢慢爬回去。
##
## 瞬移是有意的：它不是"爬走"，是黑暗里一下子没了。用 1 秒滑回去的话，
## 玩家会看着那个三角慢悠悠地退，紧张感当场归零。
func _flee() -> void:
	var d: Dictionary = snack_data.get(PLAYER_NODE, {})
	var path: Array = d.get("next_path", [])
	if path.is_empty():
		push_error("snack: 14 号的 next_path 是空的，灯关了它也退不走")
		return
	if _move_tw and _move_tw.is_valid():
		_move_tw.kill()          # 正在滑的话先掐掉，不然它会把位置又拖回来
	at = int(path.pick_random())
	position = _pos(at)
	print("[snack] 摸到玩家但灯是关的 -> 被弹回 %d 号" % at)


func _lights_on() -> bool:
	# 找不到灯就**当成开着**：宁可玩家被咬，也不要出现"这一班怎么都死不了"
	# 这种更难发现的坏掉方式。
	if _light == null or not ("lights_open" in _light):
		return true
	return bool(_light.lights_open)


## 开局查一次：有没有任何一条 next_path 能走到 14 号。
##
## 没有的话上面那一整套（跳杀 / 被弹开）永远不会触发，而这**不会报错、
## 不会崩、玩起来只是"蛇好像不咬人"** —— 正是最难发现的一类问题。
func _warn_unreachable() -> void:
	for n: int in snack_data:
		if n == PLAYER_NODE:
			continue
		var d: Dictionary = snack_data[n]
		var path: Array = d.get("next_path", [])
		if path.has(PLAYER_NODE):
			return
	push_warning("snack: 没有任何一条 next_path 指向 %d 号（玩家），"
			% PLAYER_NODE
			+ "所以蛇永远走不到你跟前 —— 跳杀那套判定不会触发。"
			+ "给靠玩家最近的 8 / 10 / 13 号的 next_path 里加上 %d 就通了。"
			% PLAYER_NODE)


## 探测那一下的声音（用户令 2026-09-04，素材是用户给的）。
## **三个场景的回声探测共用这一个** —— 值班室的风管探测（yunque_detect.gd）、
## 这儿、3F 的空格回声（floor3/f3_echo.gd）。同一套装备在哪一层按都是同一个声。
const S_ECHO := preload("res://audio/sfx/echo_ping.mp3")

## 探测声的播放器。见 `_beep()`。
var _sfx: AudioStreamPlayer


## 响一声。懒建 + 每次 `is_instance_valid`（同 left_screen_display.gd 的
## `_warn_beep`）。**挂在自己底下不受 `modulate` 影响** —— ping 期间这个节点的
## alpha 在 0 和 1 之间来回 tween，那只管画面，AudioStreamPlayer 不是 CanvasItem。
func _beep() -> void:
	if not is_instance_valid(_sfx):
		_sfx = AudioStreamPlayer.new()
		_sfx.name = "sfx"
		_sfx.stream = S_ECHO
		add_child(_sfx)
	_sfx.play()


# ============================================================ 音波探测
## 淡入淡出 PING_TIMES 次、一共 PING_SECS 秒，这期间按钮不可用。
##
## **蛇在这 3 秒里还会继续爬** —— 位移是另一个 tween 在动 `position`，
## 这里只动 `modulate:a`，两者互不打架。所以看到的是"实时位置"而不是
## 按下那一刻的快照，正是声呐该有的样子。
func ping() -> void:
	if _pinging:
		return
	_pinging = true
	_beep()
	if sonar_button:
		sonar_button.disabled = true

	var half := PING_SECS / float(PING_TIMES) * 0.5   # 一次亮灭各占一半
	var tw := create_tween()
	for _i in PING_TIMES:
		tw.tween_property(self, "modulate:a", 1.0, half)
		tw.tween_property(self, "modulate:a", 0.0, half)
	await tw.finished

	modulate.a = 0.0            # tween 被中途 kill 时兜底，别停在半亮
	_pinging = false
	if sonar_button:
		sonar_button.disabled = false
	print("[snack] 探测完毕，蛇在 %d 号" % at)


# ============================================================ 节点位置
## 用监控里那 14 块标记，把 snack_data 的 px 覆盖成真实位置。理由见文件头。
##
## 标记是 Label，`position` 是左上角，所以要加半个 size 取中心 ——
## 不加的话每个点都往左上偏 20x11.5，13 个点整体歪一格。
func _sync_marks() -> void:
	var miss: Array[String] = []
	var moved := 0
	var lines: Array[String] = []
	for n: int in snack_data:
		var p: Variant = _mark(n)
		if p == null:
			miss.append("%02d" % n)
			continue
		var old: Vector2 = snack_data[n]["px"]
		snack_data[n]["px"] = p
		if old.distance_to(p) > 0.5:
			moved += 1
		lines.append("  %02d  表里 %s  ->  标记 %s"
				% [n, str(old), str(p.round())])
	if not miss.is_empty():
		push_error("snack: 监控里缺这几个标记：%s —— "
				% " ".join(miss)
				+ "01..13 要在 map/dot_local 底下，14 是 map/player_point_dot")
	print("[snack] 节点位置取自监控标记：%d 个，其中 %d 个跟表里的 px 不一致"
			% [snack_data.size() - miss.size(), moved])
	for l in lines:
		print(l)


## 第 n 号标记在**本节点父坐标系**（也就是地图局部）里的中心。找不到返回 null。
##
## 走 global transform 再 to_local，不直接读 `position` —— 01..13 挂在
## `dot_local` 底下（多一层父节点），14 号那块 "you" 直接挂在 map 上，
## 两者的 `position` 不在同一个坐标系里。
func _mark(n: int) -> Variant:
	var m := get_parent() as Node2D
	if m == null:
		return null
	var lb: Control
	if n == PLAYER_NODE:
		lb = m.get_node_or_null(^"player_point_dot") as Control
	else:
		lb = m.get_node_or_null(NodePath("dot_local/%02d" % n)) as Control
	if lb == null:
		return null
	return m.to_local(lb.get_global_transform() * (lb.size * 0.5))
