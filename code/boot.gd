extends Control

## 启动页 = project.godot 的 main_scene（用户令 2026-09-13：「将一开始的黑幕改为动态 loading
## 并且如果无法进入那么弹出报错信息 … 并且添加加载页面」）
##
## 原来 main_scene 直接是 `gate.tscn`：引擎 splash 那张 logo 撤掉之后，要等主菜单整个
## 在主线程上读完才出第一帧，中间是一段不动的黑。慢机器上这一段很长，
## 显卡驱动有毛病的机器上它就一直黑下去 —— 玩家分不清是在加载、卡死了、还是根本进不去。
##
## 现在这一屏极轻（一张 logo + 现画的进度条），**splash 一撤它当帧就能画出来**：
##
##   1. `boot_guard.on_boot()` —— 上次没进去？该用兼容模式？（只在导出包里生效）
##   2. logo 摆在跟 splash 一模一样的位置，底下出进度条 + 「加载中」（`loading_view.gd`）
##   3. 后台线程读 `gate.tscn`（`scene_loader.wait_scene`，错了弹面板、太久弹面板）
##   4. 同时**读一次屏**：logo 那块要是一点亮都没有 = 驱动没画出东西 → 原生弹框 + 兼容模式重启
##   5. 至少露 `MIN_SHOW` 秒，淡出，换主菜单；主菜单画出来几帧后记「这次进去了」
##
## 主菜单自己的开场是「标题在全黑上淡入」，所以这边淡到黑再换，两头接得上。

const VIEW := preload("res://code/loading_view.gd")
const LOADER := preload("res://code/scene_loader.gd")
const GUARD := preload("res://code/boot_guard.gd")

const NEXT_SCENE := "res://gate.tscn"
## 读得再快也至少让进度条走这么久（秒）—— 不然快机器上是 logo 闪一下就没了，
## 读起来像出了什么错 [假设]
const MIN_SHOW := 0.9
const FADE_OUT := 0.35
## 读屏：等 logo 画上去几帧再读；logo 那块最亮的像素低于这个亮度（0..1）就算黑
const CHECK_AFTER_FRAMES := 4
const BLACK_LUM := 0.08

## 探针读
var view: Control
var render_checked := false
var render_black := false
var switched := false

var _next := NEXT_SCENE


func _ready() -> void:
	_fit_window()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.name = "black"
	back.color = Color(0, 0, 0, 1)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	view = VIEW.new()
	view.name = "loading_view"
	view.look = VIEW.Look.LOGO
	add_child(view)
	# 探针：`-- --boot-next=res://不存在.tscn` 测报错面板
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boot-next="):
			_next = a.trim_prefix("--boot-next=")
	if not GUARD.on_boot(get_tree()):
		return
	_run()


## 窗口固定 1920x1080、不全屏、不能拖大小（用户令 2026-09-14：「将游戏分辨率写死为 1920x1080
## 并且全部都按照这个来」「并且取消全屏」，project.godot 的 display 那几行）。
##
## **屏幕放不下 1920x1080 的时候缩小一档**（1366x768 的笔记本、开了 150% 缩放的 1080p 屏）：
## 不管的话窗口一半在屏幕外面，标题栏都够不着、拖不回来。按 16:9 等比缩到能放下的大小、摆回正中。
## 画面比例是锁死的（aspect = keep），窗口小了只是整体变小，版面一个像素不动。
func _fit_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var scr := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(scr)
	var win := DisplayServer.window_get_size()
	# 标题栏和边框也要占地方，留一点
	var room := Vector2(usable.size) - Vector2(16.0, 48.0)
	if room.x <= 0.0 or room.y <= 0.0 or (win.x <= room.x and win.y <= room.y):
		return
	var k := minf(room.x / float(win.x), room.y / float(win.y))
	var sz := Vector2i(Vector2(win) * k)
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(usable.position + (usable.size - sz) / 2)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	view.call("appear", 0.3)
	_check_render()
	var ps := await LOADER.wait_scene(self, view, self, _next, 0.0, false)
	if ps == null or not is_inside_tree():
		return
	var left := MIN_SHOW - (Time.get_ticks_msec() - t0) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left).timeout
	# 读屏还没做完就别走：黑屏那条路要在这一屏上弹框
	while not render_checked and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree() or (render_black and GUARD.armed()):
		return
	view.set("progress", 1.0)
	view.call("vanish", FADE_OUT)
	await get_tree().create_timer(FADE_OUT).timeout
	if not is_inside_tree():
		return
	GUARD.watch_menu(get_tree())
	switched = true
	get_tree().change_scene_to_packed(ps)


## 读一次屏，看 logo 真的画出来没有。
##
## 读的是**主视口的渲染结果**，不是窗口上真正显示出来的东西 —— 驱动「画了但没送上屏」
## 那种黑这里抓不到（那种靠下次启动的「上次没进去」兜）。能抓到的是更常见的那种：
## 着色器 / 管线在这块显卡上建不起来，所有东西都画成了黑的。
##
## 读两次、两次都黑才算：第一次读的时候可能正好赶上窗口刚从最小化恢复。
func _check_render() -> void:
	# headless（dummy 渲染器）读不出东西；窗口画不了（最小化）的时候读到的是旧的
	if DisplayServer.get_name() == "headless":
		render_checked = true
		return
	var black := 0
	for attempt in 2:
		for i in CHECK_AFTER_FRAMES:
			await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		while not DisplayServer.window_can_draw() and is_inside_tree():
			await get_tree().process_frame
		var lum := logo_lum()
		if lum < 0.0:
			break                      # 读不出来（某些驱动 get_image 给空）—— 不知道就当没事
		if lum < BLACK_LUM:
			black += 1
		else:
			break
	render_black = black >= 2
	render_checked = true
	if render_black:
		GUARD.on_render_black(get_tree())


## logo 那块最亮的像素多亮（0..1）；读不出来返回 -1。探针也调
func logo_lum() -> float:
	# 探针：`--boot-fake-black` 假装读回来是黑的（测原生弹框 + 兼容模式那条路）
	if OS.get_cmdline_user_args().has("--boot-fake-black"):
		return 0.0
	var tex := get_viewport().get_texture()
	if tex == null:
		return -1.0
	var img := tex.get_image()
	if img == null or img.is_empty():
		return -1.0
	var r := VIEW.logo_rect(self)
	# 视口坐标 → 读回来那张图的像素（图是窗口分辨率）
	var vs := get_viewport_rect().size
	var k := Vector2(img.get_size()) / vs
	var px := Rect2i(Vector2i(r.position * k), Vector2i(r.size * k)).intersection(
			Rect2i(Vector2i.ZERO, img.get_size()))
	if px.size.x < 4 or px.size.y < 4:
		return -1.0
	var best := 0.0
	# 隔着取样就够了：logo 线条有十来像素粗，整块逐像素读一遍是白费
	var step := maxi(2, mini(px.size.x, px.size.y) / 96)
	for y in range(px.position.y, px.end.y, step):
		for x in range(px.position.x, px.end.x, step):
			var c := img.get_pixel(x, y)
			best = maxf(best, maxf(c.r, maxf(c.g, c.b)))
	return best
