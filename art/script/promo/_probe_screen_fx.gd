extends Node2D

## 「平面终端屏那一族」动态背景的回归探针（用户令 2026-09-12 那一轮）。
##
##     python art/script/gdlock.py -- <Godot> --path <工程> --headless \
##         art/script/promo/_probe_screen_fx.tscn
##
## 带窗口再多跑一步（截七张图落在 user://screenfx/，并两两相减证明
## 扫描线 / 网格真的画出来了 —— gate 那边学到的：「节点在、visible 是 true」
## 证明不了它画出来了）：
##
##     python art/script/gdlock.py -- <Godot> --path <工程> \
##         --resolution 1280x800 --position 0,0 \
##         art/script/promo/_probe_screen_fx.tscn -- shots
##
## ## 验的七屏
##
##     you_win_demo / game_over            档 report + 打字机 + 方块光标
##     shift_win / shift_fail / shift_over 档 win / fail / dead
##     custom_night                        档 panel + 到 20 那张卡的反馈
##     help_pre                            档 help + 分隔线上的流光
##
## ## 每屏至少验三件
##
##   1. 效果节点在不在，**而且排在正文底下**（`get_index()` 比所有 Label /
##      按钮小）—— 这是这一轮最容易做错的一件事：全屏 Control 一不小心
##      就盖在字上面了。
##   2. 参数真的在动：跑几帧，读 `elapsed` 看它变大、`level` 看总闸推上去了。
##   3. 字还在、还点得到：Label 数目对得上，铺满全屏那一层是 MOUSE_FILTER_IGNORE
##      （memory/probe-viewport-eats-clicks —— 全屏 Control 吃掉点击这件事
##      在这个工程里出过事）。
##
## ## 这个探针**不碰存档**
##
## custom_night 会读 PlayersData 的解锁旗标（只读），别的六屏跟存档无关；
## 全程不写盘，所以不用走 run_isolated.py。
## `shift_result` 进来会把 `Global.shift_report` 读完清掉，那是个内存里的
## 一次性口信，本来每次进这一页都会清。

const TERM_FX := preload("res://code/fx/terminal_fx.gd")
const SEG_TYPE := preload("res://code/fx/seg_type.gd")
const CARD_FX := preload("res://code/fx/card_max_fx.gd")
const TIMEOUT := 180.0

## 一屏一行：[场景, 档名, 底噪该排在第几位（-1 = 只要比正文靠前就行）,
##            这一屏至少该有几个看得见的 Label]
##
## 最后一列**通关屏和死亡屏是 0**：那两屏的字全烤在 2560x1600 的底图里，
## 场景里一个 Label 都没有（动态的只有数码管那几个 Sprite2D）。
## 别把它当成"这两屏没字" —— 是"这两屏的字不归 Label 管"。
const SCREENS := [
	["res://you_win_demo.tscn", "report", 2, 0],
	["res://game_over.tscn", "report", 1, 0],
	["res://shift_win.tscn", "win", 2, 3],
	["res://shift_fail.tscn", "fail", 1, 4],
	["res://shift_over.tscn", "dead", 1, 4],
	["res://custom_night.tscn", "panel", 1, 10],
	["res://help_pre.tscn", "help", -1, 3],
]

## 截图相减时把 shader 的 `t` 钉在这一秒（理由在 `_shots_run()` 里）。
const FREEZE_T := 5.5

## help_pre 要一份口信才显示得出内容（`Global.help_pre`，读完即清）。
## 五楼梦境那一页的 topic，随便挑的 —— 只要 csv 里有 `HP_DREAM_*` 就行。
const HELP_MSG := {"topic": "DREAM", "next": "res://start.tscn"}

var _ok := 0
var _bad := 0
var _shots := false


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		r.set("_shots", "shots" in OS.get_cmdline_user_args()
				and DisplayServer.get_name() != "headless")
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[screenfx] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-52s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-52s %s" % [what, extra])


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _save(img: Image, nm: String) -> void:
	DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path("user://screenfx"))
	var p := "user://screenfx/%s.png" % nm
	img.save_png(p)
	print("  [shot] %s" % ProjectSettings.globalize_path(p))


## 两张图在整幅上的平均差（0..1）。
##
## **y 一行都不跳**：扫描线的周期是 5~7 个设备像素，隔行取样会跟它拍上，
## 量到的深浅全看起点落在哪一相位。x 跳着取没这个问题（纹路是横的）。
func _diff(a: Image, b: Image) -> float:
	var s := 0.0
	var n := 0
	for y in a.get_height():
		for x in range(0, a.get_width(), 3):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			s += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			n += 1
	return s / float(maxi(1, n) * 3)


## 到某个场景，等它站稳。custom_night 开场有 1 秒黑幕，多等一会儿。
##
## **help_pre 要先把口信塞好**：它 `_ready` 里读完就清，没有的话
## 标题和正文全是空的（而且会 push_error 一条"不知道按了开始去哪儿"）。
func _goto(path: String) -> Node:
	if path.ends_with("help_pre.tscn"):
		Global.help_pre = HELP_MSG.duplicate()
	get_tree().change_scene_to_file(path)
	await _wait(0.9)
	return get_tree().current_scene


## 在整棵树里找那一层底噪（help_pre 的挂在 `ui` 那个 CanvasLayer 底下）。
func _find_fx(root: Node) -> ColorRect:
	for n in root.find_children("term_fx", "ColorRect", true, false):
		var c := n as ColorRect
		if c != null and c.get("full_rect") == true:
			return c
	return null


# ============================================================================
func _run() -> void:
	print("[screenfx] 平面终端屏那一族 · 七屏动态背景")
	# ---- 先验那张参数表本身：七个档一个都不能少，而且数值得压得住
	for row in SCREENS:
		var k: String = row[1]
		_check("PRESETS 有 %s 这一档" % k, TERM_FX.PRESETS.has(k))
	_check("PRESETS 有 streak（分隔线流光）", TERM_FX.PRESETS.has("streak"))
	var loud := ""
	for k: String in TERM_FX.PRESETS.keys():
		var cfg: Dictionary = TERM_FX.PRESETS[k]
		# 「别晃眼」「别抢正文」是这一轮的硬要求 —— 扫描线和网格都锁在 8% 以内。
		# streak 那一档例外：它只是一条 10 px 高的线，band 拉到 0.85 才看得见。
		if k == "streak":
			continue
		if float(cfg.get("scan_depth", 0.0)) > 0.08 \
				or float(cfg.get("grid_amt", 0.0)) > 0.08 \
				or float(cfg.get("band_amt", 0.0)) > 0.08 \
				or float(cfg.get("noise_amt", 0.0)) > 0.05:
			loud += k + " "
	_check("七个档的数值都压得住（不晃眼）", loud.is_empty(), loud)

	for row in SCREENS:
		await _one(String(row[0]), String(row[1]), int(row[2]), int(row[3]))

	await _seg_type()
	await _card_max()
	# **点击那一趟排在 help_pre 前面**：它往视口里 push 了两个合成输入事件，
	# 而 Godot 退出时如果 current_scene 还是被点过的那一屏，收尾会抱怨
	# "2 ObjectDB instances were leaked"。后面再换一次场景就散了。
	# （纯探针侧的收尾噪音，跟游戏里那几层效果无关 —— 2026-09-12 查过。）
	await _click_through()
	await _help_streak()
	if _shots:
		await _shots_run()
	_end()


## 一屏的通用体检。
func _one(path: String, want: String, want_idx: int, want_labels: int) -> void:
	print("  -- %s" % path.get_file())
	var cur := await _goto(path)
	if cur == null or cur.scene_file_path != path:
		_check("%s 进得去" % path.get_file(), false,
				cur.scene_file_path if cur else "null")
		return
	var fx := _find_fx(cur)
	_check("%s 有底噪那一层" % path.get_file(), fx != null)
	if fx == null:
		return
	_check("挑的是 %s 这一档" % want, String(fx.get("preset")) == want,
			String(fx.get("preset")))
	_check("不吃鼠标（IGNORE）",
			fx.mouse_filter == Control.MOUSE_FILTER_IGNORE, str(fx.mouse_filter))
	_check("挂着 terminal_bg 那个 shader",
			fx.material is ShaderMaterial
			and (fx.material as ShaderMaterial).shader == TERM_FX.SHADER)
	var vs := get_viewport().get_visible_rect().size
	# 按**屏幕上**盖到哪儿算：自定义夜 / 结算 / 通关三屏的根缩了 0.9、挪了 128（画面改 16:9 那次），
	# 这一层自己的 size 是反算回父节点坐标的，不等于视口
	var gx := fx.get_global_transform_with_canvas()
	var on_screen := Rect2(gx * Vector2.ZERO, gx.basis_xform(fx.size))
	_check("铺满视口", on_screen.position.is_equal_approx(Vector2.ZERO) and on_screen.size.is_equal_approx(vs),
			str(on_screen))

	# ---- **排在正文底下**：比这一屏所有 Label / 按钮的 index 都小
	var host := fx.get_parent()
	var top := -1
	for n in host.get_children():
		if n is Label or n is BaseButton:
			top = maxi(top, n.get_index())
	_check("排在所有字和按钮底下（%d < %d）" % [fx.get_index(), top],
			top < 0 or fx.get_index() < top)
	if want_idx >= 0:
		_check("摆在第 %d 个孩子" % want_idx, fx.get_index() == want_idx,
				str(fx.get_index()))

	# ---- **参数真的在动**：跑一秒，elapsed 得变大、总闸得推上去
	var t0 := float(fx.get("elapsed"))
	var l0 := float(fx.get("level"))
	await _wait(1.0)
	var t1 := float(fx.get("elapsed"))
	var l1 := float(fx.get("level"))
	_check("时间在走（elapsed 变大了）", t1 > t0 + 0.5, "%.2f -> %.2f" % [t0, t1])
	_check("总闸推到满了（level）", l1 >= 0.99 and l1 >= l0, "%.2f -> %.2f" % [l0, l1])
	var mat := fx.material as ShaderMaterial
	if mat != null:
		_check("shader 的 t 跟着走", is_equal_approx(
				float(mat.get_shader_parameter("t")), t1),
				"%.2f" % float(mat.get_shader_parameter("t")))

	# ---- 字还在（底噪没把这一屏的内容顶掉）
	var vis := 0
	for l: Label in cur.find_children("*", "Label", true, false):
		if l.visible and not l.text.is_empty():
			vis += 1
	_check("看得见的字 >= %d 个" % want_labels, vis >= want_labels, "%d 个" % vis)
	# 通关屏 / 死亡屏那一档：字烤在底图里，动态的是数码管 —— 验那六格还在
	if want_labels == 0:
		var segs := 0
		for s: Sprite2D in cur.find_children("*", "Sprite2D", false, false):
			if s.name != "bg":
				segs += 1
		_check("数码管那一行六格都在", segs == 6, "%d 格" % segs)


# ============================================================================
#  打字机 + 方块光标（通关屏 / 死亡屏）
# ============================================================================
func _seg_type() -> void:
	print("  -- 打字机 + 方块光标")
	for path in ["res://you_win_demo.tscn", "res://game_over.tscn"]:
		var cur := await _goto(path)
		if cur == null:
			continue
		var st := cur.get_node_or_null(^"seg_type")
		_check("%s 有 seg_type" % path.get_file(), st != null)
		if st == null:
			continue
		var cells: Array = st.get("cells")
		_check("六格全登记了（HH:MM AM）", cells.size() == 6, str(cells.size()))
		# 0.9 秒（_goto 等的）之后该点亮 (0.9 - 0.45) / 0.17 + 1 ≈ 3~4 格
		var mid := int(st.get("lit"))
		_check("打到一半（1..5 格）", mid >= 1 and mid < 6, str(mid))
		_check("打到一半时还没出光标", not bool(st.get("done")))
		# 打完：六格全亮、alpha 回到 1
		await _wait(1.4)
		_check("打完了", bool(st.get("done")) and int(st.get("lit")) == 6,
				"%d 格" % int(st.get("lit")))
		var dark := 0
		for c: CanvasItem in cells:
			if c.modulate.a < 0.99:
				dark += 1
		_check("六格都亮着（alpha = 1）", dark == 0, "%d 格还暗着" % dark)
		# 光标：一个周期里必须有亮有灭
		var on := 0
		var off := 0
		var t := 0.0
		while t < SEG_TYPE.CUR_ON + SEG_TYPE.CUR_OFF + 0.2:
			await get_tree().process_frame
			t += get_process_delta_time()
			if bool(st.get("cursor_on")):
				on += 1
			else:
				off += 1
		_check("光标在闪（一个周期里有亮有灭）", on > 0 and off > 0,
				"亮 %d 帧 / 灭 %d 帧" % [on, off])


# ============================================================================
#  自定义夜：某只到 20 那张卡的反馈
# ============================================================================
func _card_max() -> void:
	print("  -- 自定义夜 · 某只到 20 那张卡")
	var cur := await _goto("res://custom_night.tscn")
	if cur == null:
		return
	var fx := cur.get_node_or_null(^"card_max_fx")
	_check("有 card_max_fx 这一层", fx != null)
	if fx == null:
		return
	var cards: Array = fx.get("cards")
	_check("六张卡全登记了", cards.size() == 6, str(cards.size()))
	_check("框排在头像和字底下", fx.get_index() <= 2, str(fx.get_index()))
	# 框得真的罩住那张卡：第 0 张（牛来）的头像中心该落在框里
	var face := cur.get_node_or_null(^"niulai_face") as Sprite2D
	if face != null and cards.size() > 0:
		var r: Rect2 = (cards[0] as Dictionary)["rect"]
		_check("框罩得住头像", r.has_point(face.position), str(r))
		_check("框比头像大（量出来的，不是写死的）", r.size.x > 180.0
				and r.size.y > 180.0, str(r.size))

	# ---- **六张框必须一样大**。
	#
	# 这一条是 2026-09-12 用户报「牛来爸的框突出了」之后加的：那一张是 564x414，
	# 别的五张 476x414 —— 因为 `custom_night.tscn` 里名字那行烤着占位英文
	# `NIULAI PAPA`（11 个字符 @56 = 528 > 版面给的 440），Label 被最小尺寸顶宽，
	# 量框的时候就量到了顶宽之后的 `size`。
	#
	# 六张卡是同一个版面、同一个网格，**不一样大就一定有一张量错了**。
	# 这条断言不认名字、不写死尺寸，以后加第七只玩偶照样管用。
	var sizes: Array[String] = []
	var same := true
	for c: Dictionary in cards:
		var rr: Rect2 = c["rect"]
		sizes.append("%.0fx%.0f" % [rr.size.x, rr.size.y])
		if rr.size != (cards[0] as Dictionary)["rect"].size:
			same = false
	_check("六张框一样大（哪张被字顶宽了这儿就红）", same, ", ".join(sizes))

	# ---- 一只都没到顶时：不画、也不跑 _process
	cur.call("_on_step", 0, -99)       # 夹到 0
	_check("没人到顶时 live = 0", int(fx.get("live")) == 0, str(fx.get("live")))
	_check("没人到顶时整层停着（不跑 _process）", not fx.is_processing())

	# ---- 推到 20：当场亮、当场抖
	cur.call("_on_step", 0, 99)        # 夹到 20
	_check("到 20 了 live = 1", int(fx.get("live")) == 1, str(fx.get("live")))
	_check("到 20 了整层跑起来了", fx.is_processing())
	var c0: Dictionary = cards[0]
	_check("刚到顶的那一下开始抖", float(c0["shake"]) > 0.0,
			"%.2f" % float(c0["shake"]))
	var base: Vector2 = c0["base"]
	var moved := false
	var t := 0.0
	while t < CARD_FX.SHAKE_SEC + 0.25:
		await get_tree().process_frame
		t += get_process_delta_time()
		if face != null and not face.position.is_equal_approx(base):
			moved = true
	_check("抖的时候头像真的挪了", moved)
	_check("抖完精确归位（一个像素都不许留）",
			face == null or face.position.is_equal_approx(base),
			str(face.position) if face else "")
	_check("抖完了 shake 清零", float(c0["shake"]) == 0.0)

	# ---- 边框还在脉动
	var lo := 9.0
	var hi := -9.0
	t = 0.0
	while t < CARD_FX.PULSE_SEC + 0.2:
		await get_tree().process_frame
		t += get_process_delta_time()
		var p := float(fx.get("pulse"))
		lo = minf(lo, p)
		hi = maxf(hi, p)
	_check("边框在脉动（一个来回有明有暗）", hi - lo > 0.2,
			"%.2f..%.2f" % [lo, hi])
	_check("脉动不落到全透明（是呼吸不是闪）", lo >= CARD_FX.PULSE_LO - 0.01,
			"%.2f" % lo)

	# ---- 掉下来就收
	cur.call("_on_step", 0, -1)
	_check("掉到 19 就不亮了", int(fx.get("live")) == 0, str(fx.get("live")))

	# ---- 一键全 20：能调的那几只全亮
	cur.call("_on_all_max")
	var want := 0
	for i in 6:
		if not bool(cur.call("_locked", i)):
			want += 1
	_check("ALL 20 之后能调的那几只全亮了（%d 张）" % want,
			int(fx.get("live")) == want, str(fx.get("live")))
	_check("这时候正好是升职考核那一局", bool(cur.call("_is_exam_set")))

	# ---- 翻到第 2 页，红框跟着收
	cur.call("_flip", 1)
	_check("翻到第 2 页红框收起来了", not fx.visible)
	cur.call("_flip", -1)
	_check("翻回第 1 页又出来了", fx.visible)


# ============================================================================
#  底下的按钮还点得到（这一轮最该防的那件事）
# ============================================================================
## 全屏 Control 一不留神就把底下的按钮吃光了 —— 这个工程为这件事领过两封赏金
## （memory/probe-viewport-eats-clicks）。「mouse_filter 是 IGNORE」只是代码
## 层面的证据；这儿**真的往按钮上打一下**，看值有没有变。
##
## 挑自定义夜：它是七屏里按钮最多的一块（12 颗加减 + 3 颗底部 + 2 颗翻页），
## 而且有现成的可观测量（`_val[0]`）。
func _click_through() -> void:
	print("  -- 底噪底下的按钮还点得到")
	var cur := await _goto("res://custom_night.tscn")
	if cur == null:
		return
	# 开场那 1 秒黑幕自带 input_block，等它散了再打
	await _wait(1.0)
	var plus := cur.get_node_or_null(^"niulai_plus") as TextureButton
	if plus == null:
		_check("找得到 niulai_plus", false)
		return
	var vals: Array = cur.get("_val")
	var before := int(vals[0])
	var at := plus.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		# **in_local_coords = true**：位置给的是视口自己的坐标（底图那套
		# 2560x1600 的像素），不是窗口像素 —— 工程是 canvas_items 拉伸，
		# 两者只在窗口不是 2560 宽的时候才一样。
		get_viewport().push_input(e, true)
		await get_tree().process_frame
	vals = cur.get("_val")
	_check("点得到底噪底下那颗 + 键", int(vals[0]) == before + 1,
			"%d -> %d" % [before, int(vals[0])])


# ============================================================================
#  help_pre：分隔线上的流光
# ============================================================================
func _help_streak() -> void:
	print("  -- help_pre · 分隔线流光")
	var cur := await _goto("res://help_pre.tscn")
	if cur == null:
		return
	# **两层必须各有各的名字**：重名的话 Godot 会把第二个悄悄改成 `term_fx2`，
	# 按名字找就只找得到一个（2026-09-12 这个探针第一次跑就是这么红的）。
	var all := cur.find_children("term_*", "ColorRect", true, false)
	_check("这一页有两层（底噪 + 流光）", all.size() == 2, str(all.size()))
	var streak := cur.find_children("term_streak", "ColorRect", true, false)
	_check("有 term_streak 那一层", streak.size() == 1, str(streak.size()))
	if streak.size() != 1:
		return
	var sk := streak[0] as ColorRect
	_check("挑的是 streak 这一档", String(sk.get("preset")) == "streak",
			String(sk.get("preset")))
	_check("流光不铺满全屏（由版面摆）", sk.get("full_rect") == false)
	_check("流光也不吃鼠标", sk.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var rule := cur.get_node_or_null(^"ui/rule") as ColorRect
	_check("摆在横线上", rule != null and absf(
			sk.position.y + sk.size.y * 0.5 - (rule.position.y + 1.0))
			< 1.0, str(sk.position) if rule else "")
	_check("跟横线一样宽", rule != null
			and is_equal_approx(sk.size.x, rule.size.x), str(sk.size))
	_check("比横线粗（2 px 的线上看不出在扫）",
			rule != null and sk.size.y > rule.size.y)
	var t0 := float(sk.get("elapsed"))
	await _wait(0.6)
	_check("流光在扫（elapsed 变大了）", float(sk.get("elapsed")) > t0 + 0.3,
			"%.2f" % float(sk.get("elapsed")))
	# 底噪那一层排在标题和正文前面
	var fx := _find_fx(cur)
	if fx != null and cur.get_node_or_null(^"ui/title") != null:
		_check("底噪排在标题底下",
				fx.get_index() < cur.get_node(^"ui/title").get_index(),
				"%d < %d" % [fx.get_index(),
						cur.get_node(^"ui/title").get_index()])


# ============================================================================
#  带窗口：七屏各截一张，并用**开关 gain** 两张相减证明真的画出来了
# ============================================================================
func _shots_run() -> void:
	print("  -- 截图（带窗口）")
	var i := 0
	for row in SCREENS:
		var path := String(row[0])
		var cur := await _goto(path)
		if cur == null:
			continue
		await _wait(1.2)                 # 等黑幕淡完 + 总闸推满
		var fx := _find_fx(cur)
		if fx == null:
			continue
		var mat := fx.material as ShaderMaterial
		# **先把时间钉死再拍**。这几屏底子近乎全黑，而扫描线和暗角是**压暗** ——
		# 压黑等于没压，两张一减出来的差几乎全来自"亮"的那几样（循环亮带、
		# 呼吸的正半周、网格）。不钉住相位的话同一屏两次跑能差三四倍，
		# 阈值怎么定都会偶发红（2026-09-12 就这么红过一次）。
		# 5.5 秒：report 那一档 band_sec = 11，正好把亮带停在屏幕中间。
		fx.set_process(false)
		mat.set_shader_parameter("t", FREEZE_T)
		mat.set_shader_parameter("gain", 1.0)
		var on := await _grab()
		_save(on, "%d_%s" % [i, path.get_file().get_basename()])
		# 把这一层关掉再拍一张：两张一减 = 这一层到底画了多少
		mat.set_shader_parameter("gain", 0.0)
		var off := await _grab()
		var d := _diff(on, off)
		# **上下都卡**：下限证明它真的画出来了，上限证明"很淡"这件事
		# （0.05 的平均差在肉眼上已经是很明显的一层了）
		_check("截图：%s 这一层真的画出来了" % path.get_file(), d > 0.0008,
				"%.5f" % d)
		_check("截图：%s 这一层确实很淡" % path.get_file(), d < 0.05, "%.5f" % d)
		i += 1
	await _shot_cursor()
	await _shot_card_max()


## 光标那一格是闪的，随手一拍多半拍在灭的那半拍上。这一趟**手动摆亮再拍**，
## 再跟灭的那张一减 —— 证明它真的画在 AM 右边那一格，而不是画到屏幕外面去了。
func _shot_cursor() -> void:
	var cur := await _goto("res://game_over.tscn")
	if cur == null:
		return
	var st := cur.get_node_or_null(^"seg_type")
	if st == null:
		return
	st.call("finish")
	st.set_process(false)              # 冻住，别让它自己翻面
	st.set("cursor_on", false)
	st.call("queue_redraw")
	var off := await _grab()
	st.set("cursor_on", true)
	st.call("queue_redraw")
	var on := await _grab()
	_save(on, "7_cursor_on")
	var d := _diff(on, off)
	_check("截图：方块光标真的画出来了", d > 0.0002, "%.5f" % d)


## 某只到 20 那张卡的红框：手动推到顶再拍。
func _shot_card_max() -> void:
	var cur := await _goto("res://custom_night.tscn")
	if cur == null:
		return
	var fx := cur.get_node_or_null(^"card_max_fx")
	if fx == null:
		return
	var off := await _grab()
	cur.call("_on_step", 0, 99)        # 牛来那张推到 20
	await _wait(0.6)                   # 抖完，只剩边框在脉动
	var on := await _grab()
	_save(on, "8_card_max")
	var d := _diff(on, off)
	_check("截图：到 20 那张卡的红框真的画出来了", d > 0.0004, "%.5f" % d)


func _end() -> void:
	print("[screenfx] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
