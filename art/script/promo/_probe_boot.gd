extends Node

## 探针：启动页 + 加载页 + 进不去时的报错（用户令 2026-09-13）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_boot.tscn \
##         --windowed --resolution 1280x800 --position 0,0 --audio-driver Dummy \
##         -- --boot-guard --boot-guard-dry [en|zh]
##
## **必须带窗口**（要读屏、截图），**别带 --fixed-fps**（超时和 SLOW 面板按真实时间算）。
## `--boot-guard` 让导出包才有的「上次没进去 / 兼容模式」那一层在编辑器里也生效，
## `--boot-guard-dry` 让它**只记不做**（不弹原生框、不重启进程）—— 弹了框探针就挂在那儿了。
##
## 截图落在 user 目录（run_isolated 最后一行打印）：boot_logo / loader_corner / err_failed / err_slow。
##
## 查的东西：
##   A. boot_guard 的记账：六种 boot.cfg 起手，该弹框的弹、该重启的重启、参数对
##   B. 启动页正常走完：logo 跟 splash 同位、字和进度条出来了、读屏读到亮、换进 gate、记「进去了」
##   C. 读屏读到黑 → 弹框 + 兼容模式重启（dry）
##   D. 场景读不出来 → 报错面板（四颗按钮、详情里有日志路径和显卡）→ 改对路径点重试 → 进 gate
##   E. 一直没进展 → 「太久了」面板 → 继续等 → 放行 → 进 gate
##   F. 游戏里切场景走加载层：快的时候不露、慢的时候露转圈、before_change 在换之前调、读不出来弹面板
##   G. 三处接线的源码（gate / start / night_card）

const ISO := "niulai_probe"
const TIMEOUT_MS := 150000
const GUARD := preload("res://code/boot_guard.gd")
const LOADER := preload("res://code/scene_loader.gd")
const BOOT_SCENE := "res://boot.tscn"
const GATE := "res://gate.tscn"

var _ok := 0
var _bad := 0
var _t0 := 0


func _ready() -> void:
	if name != "runner":
		var dir := OS.get_user_data_dir().replace("\\", "/")
		if not dir.contains("/" + ISO + "/"):
			printerr("[boot] 拒绝跑：user 目录是 %s，不在 %s 里面。走 art/script/run_isolated.py" % [dir, ISO])
			get_tree().quit(2)
			return
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_t0 = Time.get_ticks_msec()
	_run()


func _process(_d: float) -> void:
	if name == "runner" and Time.get_ticks_msec() - _t0 > TIMEOUT_MS:
		print("[boot] TIMEOUT")
		get_tree().quit(3)


func _check(label: String, cond: bool, note := "") -> void:
	if cond:
		_ok += 1
		print("[boot] 对    ", label, ("  (" + note + ")") if not note.is_empty() else "")
	else:
		_bad += 1
		print("[boot] 错!   ", label, ("  (" + note + ")") if not note.is_empty() else "")


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png("user://%s.png" % nm)


func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(GUARD.CFG_PATH)
	return c


func _write_cfg(d: Dictionary) -> void:
	var c := ConfigFile.new()
	for k in d:
		c.set_value(GUARD.SEC, k, d[k])
	c.save(GUARD.CFG_PATH)


func _run() -> void:
	var ua := OS.get_cmdline_user_args()
	if ua.has("zh"):
		I18n.call("_set_locale_internal", "zh_CN", false)
	elif ua.has("en"):
		I18n.call("_set_locale_internal", "en", false)
	_check("带着 --boot-guard --boot-guard-dry 跑的", GUARD.armed() and GUARD.dry())
	if not (GUARD.armed() and GUARD.dry()):
		_finish()
		return
	_part_a()
	await _part_b()
	await _part_c()
	await _part_d()
	await _part_e()
	await _part_f()
	_part_g()
	_finish()


func _finish() -> void:
	print("[boot] ---- %d 对 / %d 错" % [_ok, _bad])
	print("[boot] user 目录 %s" % OS.get_user_data_dir())
	get_tree().quit(0 if _bad == 0 else 1)


# ============================================================ A. 记账
func _part_a() -> void:
	print("[boot] ---- A. boot.cfg 记账")
	var cur := GUARD.driver()
	var tree := get_tree()
	_check("现在不是兼容模式（下面几条都按普通驱动起手）", not GUARD.is_compat(cur), cur)

	# A1 第一次启动
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD.CFG_PATH))
	GUARD.actions.clear()
	var go := GUARD.on_boot(tree)
	_check("A1 第一次启动：往下走、不弹不重启", go and GUARD.actions.is_empty(), str(GUARD.actions))
	_check("A1 记下「正在用 %s 启动」" % cur, String(_cfg().get_value("boot", "pending", "")) == cur)
	GUARD.on_menu_shown()
	_check("A1 进了主菜单就清掉", String(_cfg().get_value("boot", "pending", "x")) == "")

	# A2 上次普通驱动没进去
	_write_cfg({"pending": "d3d12"})
	GUARD.actions.clear()
	go = GUARD.on_boot(tree)
	_check("A2 上次 d3d12 没进去：不往下走", not go)
	_check("A2 先弹框、再重启", GUARD.actions.size() == 2 and GUARD.actions[0].begins_with("alert ")
			and GUARD.actions[1].begins_with("restart "), str(GUARD.actions))
	if GUARD.actions.size() == 2:
		var al := GUARD.actions[0]
		_check("A2 弹框写了上次哪个驱动 + 日志在哪 + 要换兼容模式",
				al.contains("d3d12") and al.contains(GUARD.log_path())
				and al.contains(tr("BOOT_AL_LAST_FAIL")) and al.contains(tr("BOOT_AL_SWITCH")), al)
		var rs := GUARD.actions[1]
		_check("A2 重启参数带兼容模式那一套、原来的 -- 用户参数原样带上",
				rs.contains("--rendering-driver opengl3 --rendering-method gl_compatibility")
				and rs.contains("-- ") and rs.contains("--boot-guard-dry"), rs)
	var c2 := _cfg()
	_check("A2 记成「以后都兼容模式 + 刚重启过」，pending 清掉",
			bool(c2.get_value("boot", "compat", false)) and bool(c2.get_value("boot", "relaunch", false))
			and String(c2.get_value("boot", "pending", "x")) == "")

	# A3 让它兼容模式重启了，回来的还是普通驱动（GL 那个进程没起来）
	_write_cfg({"compat": true, "relaunch": true, "pending": ""})
	GUARD.actions.clear()
	go = GUARD.on_boot(tree)
	var c3 := _cfg()
	_check("A3 兼容模式没起来：弹框给日志、这次按普通往下走",
			go and GUARD.actions.size() == 1 and GUARD.actions[0].contains(tr("BOOT_AL_COMPAT_FAIL")),
			str(GUARD.actions))
	_check("A3 兼容模式关掉、relaunch 清掉、pending = 现在的驱动",
			not bool(c3.get_value("boot", "compat", true)) and not bool(c3.get_value("boot", "relaunch", true))
			and String(c3.get_value("boot", "pending", "")) == cur)

	# A4 已经定了兼容模式，这次普通驱动起来的 → 默默重启
	_write_cfg({"compat": true})
	GUARD.actions.clear()
	go = GUARD.on_boot(tree)
	_check("A4 定了兼容模式：不往下走、不弹框、直接重启",
			not go and GUARD.actions.size() == 1 and GUARD.actions[0].begins_with("restart "), str(GUARD.actions))

	# A5 上次兼容模式启动卡住了
	_write_cfg({"compat": true, "pending": "opengl3"})
	GUARD.actions.clear()
	go = GUARD.on_boot(tree)
	_check("A5 上次兼容模式没进去：弹框、关掉兼容模式、这次普通往下走",
			go and GUARD.actions.size() == 1 and GUARD.actions[0].contains(tr("BOOT_AL_COMPAT_FAIL"))
			and not bool(_cfg().get_value("boot", "compat", true)), str(GUARD.actions))

	# A6 普通驱动进了主菜单 → 兼容模式不再强制
	_write_cfg({"compat": true, "pending": cur})
	GUARD.on_menu_shown()
	_check("A6 普通驱动走进主菜单：compat 清掉", not bool(_cfg().get_value("boot", "compat", true)))

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD.CFG_PATH))
	GUARD.actions.clear()


# ============================================================ B. 正常走完
## `next` 要在**加进树之前**设：_ready 里当场就开始读了
func _spawn_boot(next := GATE) -> Control:
	var b := (load(BOOT_SCENE) as PackedScene).instantiate() as Control
	b.set("_next", next)
	add_child(b)
	return b


func _gate_is_current() -> bool:
	var cs := get_tree().current_scene
	return cs != null and cs.scene_file_path == GATE


func _free_current() -> void:
	# 下一段要从一个「不是 gate」的当前场景起手
	var holder := Node.new()
	holder.name = "holder"
	get_tree().root.add_child(holder)
	var old := get_tree().current_scene
	get_tree().current_scene = holder
	if old != null and old != holder:
		old.queue_free()
	await get_tree().process_frame


func _part_b() -> void:
	print("[boot] ---- B. 启动页正常走完")
	_check("main_scene 是启动页", String(ProjectSettings.get_setting("application/run/main_scene")) == BOOT_SCENE)
	_check("Windows 渲染驱动不再是 d3d12", String(ProjectSettings.get_setting(
			"rendering/rendering_device/driver.windows")) != "d3d12",
			String(ProjectSettings.get_setting("rendering/rendering_device/driver.windows")))
	var t := Time.get_ticks_msec()
	var b := _spawn_boot()
	var view: Control = b.get("view")
	await _frames(2)
	var logo := view.find_child("logo", true, false) as TextureRect
	_check("logo 在", logo != null)
	if logo != null:
		var vs := view.get_viewport_rect().size
		var r := Rect2(logo.position, logo.size)
		_check("logo 摆在正中", absf(r.get_center().x - vs.x * 0.5) < 2.0 and absf(r.get_center().y - vs.y * 0.5) < 2.0,
				str(r))
		var tex := logo.texture.get_size()
		_check("logo 没被拉变形", absf(r.size.x / r.size.y - tex.x / tex.y) < 0.01)
		_check("logo 当帧就是满的（接 splash，不淡入）", logo.modulate.a > 0.99 and view.modulate.a > 0.99)
	await _wait(0.45)
	var lb := view.find_child("label", true, false) as Label
	_check("「加载中」字出来了、是翻译过的", lb != null and lb.modulate.a > 0.9 and lb.text == tr("LOAD_LOADING")
			and lb.text != "LOAD_LOADING", lb.text if lb != null else "")
	await _shot("boot_logo")
	var lum: float = b.call("logo_lum")
	_check("读屏：logo 那块是亮的", lum > 0.5, "%.2f" % lum)
	while not bool(b.get("switched")) and Time.get_ticks_msec() - t < 15000:
		await get_tree().process_frame
	_check("读屏做完了、没判成黑", bool(b.get("render_checked")) and not bool(b.get("render_black")))
	var ms := Time.get_ticks_msec() - t
	_check("换进主菜单了", bool(b.get("switched")), "%d ms" % ms)
	var consts: Dictionary = (b.get_script() as GDScript).get_script_constant_map()
	_check("至少露了 MIN_SHOW + FADE_OUT 秒（快机器上不闪一下就没）",
			ms >= int(1000.0 * (float(consts["MIN_SHOW"]) + float(consts["FADE_OUT"]))) - 50, "%d ms" % ms)
	await _frames(2)
	_check("当前场景是 gate", _gate_is_current())
	var p0 := String(_cfg().get_value("boot", "pending", "?"))
	_check("启动时记了 pending", p0 == GUARD.driver() or p0 == "", p0)
	await _frames(6)
	_check("主菜单画出来几帧后 pending 清掉了", String(_cfg().get_value("boot", "pending", "?")) == "")
	_check("记账那个节点自己收掉了", get_tree().root.get_node_or_null("boot_menu_shown") == null)
	if is_instance_valid(b):
		b.queue_free()
	await _free_current()


# ============================================================ C. 读屏读到黑
func _part_c() -> void:
	print("[boot] ---- C. 读屏读到黑（假装）")
	# 直接调 on_render_black 那条路：logo_lum 靠 --boot-fake-black 才会返回 0，
	# 这趟探针没带它，所以这里走静态函数本身
	GUARD.actions.clear()
	GUARD.on_render_black(get_tree())
	_check("读到黑：弹框 + 兼容模式重启", GUARD.actions.size() == 2 and GUARD.actions[0].contains(tr("BOOT_AL_BLACK"))
			and GUARD.actions[1].contains("opengl3"), str(GUARD.actions))
	_check("记成以后都兼容模式", bool(_cfg().get_value("boot", "compat", false)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD.CFG_PATH))
	GUARD.actions.clear()


# ============================================================ D. 读不出来
func _part_d() -> void:
	print("[boot] ---- D. 场景读不出来")
	var b := _spawn_boot("res://__no_such_scene__.tscn")
	await _wait(0.1)
	var panel: Control = null
	var t := Time.get_ticks_msec()
	while panel == null and Time.get_ticks_msec() - t < 8000:
		await get_tree().process_frame
		panel = b.find_child("load_error", true, false) as Control
	_check("弹出报错面板", panel != null)
	if panel == null:
		b.queue_free()
		return
	await _frames(3)
	var btns: Dictionary = panel.get("buttons")
	_check("四颗按钮：重试 / 兼容模式 / 日志 / 退出", btns.has("retry") and btns.has("compat") and btns.has("logs")
			and btns.has("quit"), str(btns.keys()))
	var labels := panel.find_children("*", "Label", true, false)
	var texts := PackedStringArray()
	for l in labels:
		texts.append((l as Label).text)
	var all := "\n".join(texts)
	_check("标题和说明是翻译过的", all.contains(tr("LOAD_ERR_TITLE")) and all.contains(tr("LOAD_ERR_BODY"))
			and not all.contains("LOAD_ERR_"))
	_check("详情里有：场景路径、渲染驱动、显卡、日志路径", all.contains("__no_such_scene__")
			and all.contains(GUARD.driver()) and all.contains(RenderingServer.get_video_adapter_name())
			and all.contains(GUARD.log_path()))
	var box := panel.find_child("box", true, false) as Control
	if box != null:
		var vr := panel.get_viewport_rect()
		_check("面板整个在屏幕里", vr.encloses(Rect2(box.global_position, box.size)), str(Rect2(box.global_position, box.size)))
		for k in btns:
			var bt := btns[k] as Control
			_check("按钮「%s」在面板里" % k, Rect2(box.global_position, box.size).encloses(Rect2(bt.global_position, bt.size)))
	await _shot("err_failed")
	_check("启动页不存档就退（save_on_quit = false）", not bool(panel.get("save_on_quit")))
	# 兼容模式那颗（dry：只记）
	GUARD.actions.clear()
	panel.call("press", "compat")
	_check("点「兼容模式」= 带 opengl3 重启", GUARD.actions.size() == 1 and GUARD.actions[0].contains("opengl3"),
			str(GUARD.actions))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD.CFG_PATH))
	# 重试：路径还是错的，应该再弹一次（「改对了能走下去」由 E 段放行那条验）
	panel.call("press", "retry")
	await _frames(4)
	var panel2 := b.find_child("load_error", true, false) as Control
	_check("点重试：还是读不出来就再弹一次（不会卡死、不会闪退）", panel2 != null and panel2 != panel)
	b.queue_free()
	await get_tree().process_frame


# ============================================================ E. 太久没进展
func _part_e() -> void:
	print("[boot] ---- E. 太久没进展")
	LOADER.debug_hold = true
	LOADER.stall_secs = 1.2
	var b := _spawn_boot()
	var panel: Control = null
	var t := Time.get_ticks_msec()
	while panel == null and Time.get_ticks_msec() - t < 8000:
		await get_tree().process_frame
		panel = b.find_child("load_error", true, false) as Control
	_check("卡住 %.1f 秒弹「太久了」面板" % LOADER.stall_secs, panel != null,
			"%d ms" % (Time.get_ticks_msec() - t))
	if panel != null:
		var btns: Dictionary = panel.get("buttons")
		_check("这块是「继续等待」不是「重试」", btns.has("wait") and not btns.has("retry"), str(btns.keys()))
		await _frames(3)
		await _shot("err_slow")
		panel.call("press", "wait")
		await _frames(3)
		_check("点继续等待：面板收掉、后台接着读",
				b.find_child("load_error", true, false) == null and not bool(b.get("switched")))
	LOADER.debug_hold = false
	LOADER.stall_secs = LOADER.STALL_SECS
	t = Time.get_ticks_msec()
	while is_instance_valid(b) and not bool(b.get("switched")) and Time.get_ticks_msec() - t < 10000:
		await get_tree().process_frame
	_check("放行之后进了主菜单", is_instance_valid(b) and bool(b.get("switched")))
	await _frames(2)
	_check("当前场景是 gate", _gate_is_current())
	if is_instance_valid(b):
		b.queue_free()
	await _free_current()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD.CFG_PATH))


# ============================================================ F. 游戏里的加载层
func _part_f() -> void:
	print("[boot] ---- F. 游戏里切场景的加载层")
	const TARGET := "res://floor_scene/f4/floor4.tscn"
	# F1 慢：hold 住，看转圈露出来
	LOADER.debug_hold = true
	var host := get_tree().current_scene
	var flags := {"called": 0, "scene_at_call": ""}
	var before := func() -> void:
		flags["called"] = int(flags["called"]) + 1
		var cs := get_tree().current_scene
		flags["scene_at_call"] = cs.name if cs != null else ""
	LOADER.change_scene(host, TARGET, before)
	await get_tree().process_frame
	var lay := host.get_node_or_null("scene_loader") as CanvasLayer
	_check("盖上了加载层（黑底 + 挡鼠标）", lay != null and lay.layer >= 100)
	var view := lay.find_child("loading_view", true, false) as Control if lay != null else null
	await _wait(0.15)
	_check("SHOW_DELAY 之前不露转圈（快机器上跟原来一样）", view != null and not bool(view.call("is_showing")))
	await _wait(0.6)
	_check("读得慢：转圈 + 「加载中」露出来了", view != null and bool(view.call("is_showing")))
	await _shot("loader_corner")
	_check("还没读完的时候 before_change 没被调", int(flags["called"]) == 0)
	LOADER.debug_hold = false
	var t := Time.get_ticks_msec()
	while get_tree().current_scene == host and Time.get_ticks_msec() - t < 10000:
		await get_tree().process_frame
	await get_tree().process_frame
	var cs := get_tree().current_scene
	_check("读完换进去了", cs != null and cs.scene_file_path == TARGET, cs.scene_file_path if cs != null else "null")
	_check("before_change 调了一次、是在换之前调的", int(flags["called"]) == 1 and String(flags["scene_at_call"]) == "holder",
			str(flags))
	_check("读完了账也清了（没攥着请求不放）", not LOADER.is_pending(TARGET))
	await _free_current()

	# F2 读不出来
	host = get_tree().current_scene
	LOADER.change_scene(host, "res://__nope__.tscn")
	var panel: Control = null
	t = Time.get_ticks_msec()
	while panel == null and Time.get_ticks_msec() - t < 8000:
		await get_tree().process_frame
		panel = host.find_child("load_error", true, false) as Control
	_check("游戏里读不出来也弹面板", panel != null)
	if panel != null:
		_check("游戏里的面板：退出前先存档（save_on_quit）", bool(panel.get("save_on_quit")))
	host.queue_free()
	await _free_current()


# ============================================================ G. 接线
func _src(p: String) -> String:
	var f := FileAccess.open(p, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _part_g() -> void:
	print("[boot] ---- G. 接线")
	var gate := _src("res://code/gate.gd")
	var start := _src("res://code/start.gd")
	var card := _src("res://code/night_card.gd")
	_check("gate._fade_to 走加载层", gate.contains("await LOADER.change_scene(self, path)"))
	_check("start._leave 走加载层，after_black 挪到读完那一刻", start.contains("await LOADER.change_scene(self, path, after_black)")
			and not start.contains("after_black.call()"))
	_check("night_card 一进来就在后台读值班室（不是 test_mode 才读）", card.contains("LOADER.request(NEXT_SCENE)"))
	_check("night_card 还钟放在 before_change 里", card.contains("await LOADER.change_scene(self, NEXT_SCENE, _leave_now)"))
	var i := card.find("func _run()")
	var j := card.find("\nfunc ", i + 5)
	var body := card.substr(i, j - i)
	_check("night_card._run 里不再直接 change_scene_to_file", not body.contains("change_scene_to_file"))
