extends Object

## 切场景走「加载页」（用户令 2026-09-13「并且添加加载页面」）
##
##     const LOADER := preload("res://code/scene_loader.gd")
##     await LOADER.change_scene(self, "res://start.tscn")
##
## 原来是 `change_scene_to_file()`：它在**主线程上**把整个场景读完才换，读的那几秒画面
## 一动不动。值班室 `main.tscn` 这台开发机上要读 2.1 秒，大厅 `start.tscn` 读 + 首帧 1 秒 ——
## 机器慢、硬盘慢的玩家是十几秒对着一张不动的黑屏，分不清是在加载还是卡死了。
##
## 这里改成**后台线程读**，读的时候：
##   · 盖一层黑（调用方本来就已经淡到黑了，这一层只是保证中间不露底）；
##   · 超过 `SHOW_DELAY` 还没读完，右下角露出转圈 + 「加载中」+ 进度条（`loading_view.gd`）。
##     读得快就什么都不露 —— 快的机器上跟原来一模一样；
##   · 读失败 → 报错面板（`load_error.gd`），可以重试；
##   · `STALL_SECS` 秒进度一格没动 → 「加载时间太长了」面板，后台照样接着读。
##
## 调用方本来在 `change_scene_to_file()` **之前**做的事（开夜、把钟还回去），改成传
## `before_change` —— 读完了、马上要换的那一刻才做。读的这几秒里旧场景还活着，
## 早做了钟就会在加载页上走（night_card 冻钟那一套就白冻了）。
##
## ## 同一个场景只 request 一次
##
## `load_threaded_request` 每调一次，引擎就多记一个「有人要这个结果」，
## `load_threaded_get` 要调同样多次才会把它从表里撤掉 —— 少 get 一次，这个场景的资源
## （值班室就是九百兆显存）就一直被表攥着，离开值班室也放不掉。
## 所以 `request()` 自己记账，提前 request 过（night_card 一进来就在后台读值班室）的，
## `change_scene()` 里不再 request 第二次。

const VIEW := preload("res://code/loading_view.gd")
const ERR := preload("res://code/load_error.gd")

## 压在所有东西上面：scene_fade 80、跳杀 90
const LAYER := 110
## 读多久还没读完才露出「加载中」（秒）。短了的话快机器上每次切场景都闪一下转圈 [假设]
const SHOW_DELAY := 0.35
## 多久进度一格不动算「卡住了」（秒）[假设]
const STALL_SECS := 60.0

## 已经 request、还没 get 的路径
static var _pending := {}
## 探针用：`true` = 读完了也假装还在读（测「太久没进展」那块面板）
static var debug_hold := false
## 探针用：改短卡住的判定
static var stall_secs := STALL_SECS


## 提前在后台开始读。重复调没关系
static func request(path: String) -> Error:
	if _pending.has(path):
		return OK
	var e := ResourceLoader.load_threaded_request(path, "PackedScene", true)
	if e == OK:
		_pending[path] = true
	return e


static func is_pending(path: String) -> bool:
	return _pending.has(path)


## 盖黑 → 等读完（慢了露加载页、错了弹面板）→ `before_change` → 换场景。
##
## `host` = 当前场景里随便哪个节点（加载层挂在它底下，换场景时跟着一起放掉）。
## host 在等的过程中被放掉了就什么都不做。
static func change_scene(host: Node, path: String, before_change := Callable()) -> void:
	if host == null or not host.is_inside_tree():
		return
	var lay := CanvasLayer.new()
	lay.name = "scene_loader"
	lay.layer = LAYER
	var back := ColorRect.new()
	back.name = "black"
	back.color = Color(0, 0, 0, 1)
	# 读的这几秒里旧场景还活着，底下的按钮不能再被点到
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay.add_child(back)
	var view := VIEW.new()
	view.name = "loading_view"
	view.look = VIEW.Look.CORNER
	lay.add_child(view)
	host.add_child(lay)
	var ps := await wait_scene(host, view, lay, path, SHOW_DELAY, true)
	if ps == null or not is_instance_valid(host) or not host.is_inside_tree():
		return
	if before_change.is_valid():
		before_change.call()
	host.get_tree().change_scene_to_packed(ps)


## 等一个场景读完，返回它（host 没了返回 null）。启动页（boot.gd）也用这个。
##
## `view` 读进度、到点露出来；`panel_parent` 出错时报错面板挂在哪。
static func wait_scene(host: Node, view: Control, panel_parent: Node, path: String,
		show_delay: float, save_on_quit: bool) -> PackedScene:
	var e := request(path)
	var t0 := Time.get_ticks_msec()
	var last_p := -1.0
	var last_move := t0
	var panel: Control = null
	var err_text := "" if e == OK else error_string(e)
	while true:
		if not is_instance_valid(host) or not host.is_inside_tree():
			return null
		var prog := []
		var st := ResourceLoader.load_threaded_get_status(path, prog) if err_text.is_empty() \
				else ResourceLoader.THREAD_LOAD_FAILED
		var p: float = float(prog[0]) if prog.size() > 0 else 0.0
		var now := Time.get_ticks_msec()
		if p > last_p + 0.0001:
			last_p = p
			last_move = now
		if debug_hold and st == ResourceLoader.THREAD_LOAD_LOADED:
			st = ResourceLoader.THREAD_LOAD_IN_PROGRESS
			p = last_p
		if is_instance_valid(view):
			view.set("progress", p)
			if now - t0 >= int(show_delay * 1000.0):
				view.call("appear")
		match st:
			ResourceLoader.THREAD_LOAD_LOADED:
				_pending.erase(path)
				var ps := ResourceLoader.load_threaded_get(path) as PackedScene
				if ps != null:
					if is_instance_valid(panel):
						panel.queue_free()
					return ps
				err_text = "PackedScene == null"
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				# 「继续等待」：收掉面板，卡住的计时从现在重新算。
				# **轮询 `result`，不接 chosen 信号写局部变量** —— GDScript 的 lambda
				# 按值捕获，在 lambda 里给 last_move / panel 赋值外面看不见
				if is_instance_valid(panel) and String(panel.get("result")) == "wait":
					panel.queue_free()
					panel = null
					last_move = now
				elif panel == null and now - last_move > int(stall_secs * 1000.0):
					panel = _panel(panel_parent, ERR.Kind.SLOW, path, "", save_on_quit)
		if st == ResourceLoader.THREAD_LOAD_FAILED or st == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE \
				or not err_text.is_empty():
			if _pending.has(path):
				_pending.erase(path)
				# 失败的请求也要 get 一次才会从表里撤掉，不然「重试」再 request 会直接拿到这次的失败
				ResourceLoader.load_threaded_get(path)
			if err_text.is_empty():
				err_text = "THREAD_LOAD_FAILED" if st == ResourceLoader.THREAD_LOAD_FAILED \
						else "THREAD_LOAD_INVALID_RESOURCE"
			push_error("[loader] %s 没加载出来：%s" % [path, err_text])
			if is_instance_valid(panel):
				panel.queue_free()
			panel = _panel(panel_parent, ERR.Kind.FAILED, path, err_text, save_on_quit)
			# 只有「重试」会发出来（兼容模式 / 日志 / 退出面板自己处理）
			await Signal(panel, &"chosen")
			if is_instance_valid(panel):
				panel.queue_free()
			panel = null
			err_text = ""
			e = request(path)
			if e != OK:
				err_text = error_string(e)
			last_move = Time.get_ticks_msec()
			continue
		await host.get_tree().process_frame
	return null


static func _panel(parent: Node, kind: int, path: String, err_text: String, save_on_quit: bool) -> Control:
	var p := ERR.new()
	p.kind = kind
	p.scene_path = path
	p.error_text = err_text
	p.save_on_quit = save_on_quit
	parent.add_child(p)
	return p
