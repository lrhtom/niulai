extends Object

## 「进不去游戏」的兜底（用户令 2026-09-13：「如果无法进入那么弹出报错信息」+「不再强制 D3D12」）
##
## ## 为什么要有这一层
##
## 有的玩家打开游戏是**纯黑屏**，而这台开发机三种驱动都复现不出来（2026-09-13 查的，
## 见 memory/boot-loading-and-black-screen）。黑屏的时候游戏自己画的任何提示玩家都看不见，
## 所以这里的报错全走 `OS.alert()` —— **Windows 原生的消息框**，不经过显卡。
##
## 能抓到的三种「进不去」：
##
##   1. **上一次启动没走到主菜单**。每次启动在 `user://boot.cfg` 记一笔「正在用 X 驱动启动」，
##      主菜单画出来之后清掉。下次启动还看得见这一笔 = 上次卡死 / 崩了 / 黑着被玩家关掉了
##      → 弹框说明 + **自动换成兼容模式（OpenGL）重启**，以后每次都用兼容模式。
##   2. **画面读回来是黑的**。启动页把 logo 画上去之后读一次屏（`boot.gd`），
##      logo 那块一点亮都没有 = 驱动在「画」但什么都没画出来 → 同上。
##   3. **文件加载失败 / 太久没进展**。这种画面是好的，走游戏里的报错面板（`load_error.gd`）。
##
## 兼容模式也不行（上一笔记的是 opengl3）→ 弹框给日志路径，这次按普通模式启动，兼容模式关掉，
## 免得玩家卡在一个两边都进不去的死循环里。
##
## ## 只在导出包里生效
##
## `OS.has_feature("template")` 才动手。编辑器里 F5、跑探针都不碰 boot.cfg、不弹框、不重启 ——
## 探针被 Kill 掉一次，下次就会被「上次没进去」拦住弹一个模态框，探针原地挂死。
## 探针要测这一层时带 `-- --boot-guard`（照样生效）+ `--boot-guard-dry`（弹框 / 重启只记进 `actions`）。
##
## ## 为什么不写 override.cfg
##
## Godot 官方存驱动选择的办法是 exe 旁边放 override.cfg，但它按**目录**认：
## 桌面上放一个，桌面上别的 Godot 游戏也一起被改成 OpenGL。exe 放在 Program Files 里还写不进去。
## 所以记在 user:// 里，靠「带参数重启自己」生效，代价是兼容模式的玩家每次启动多开一次进程（一秒多）。

const CFG_PATH := "user://boot.cfg"
const SEC := "boot"
const COMPAT_ARGS: PackedStringArray = ["--rendering-driver", "opengl3",
		"--rendering-method", "gl_compatibility"]

## 探针读：dry 模式下本该弹的框 / 本该做的重启，按顺序记在这儿
static var actions: PackedStringArray = []


static func armed() -> bool:
	return OS.has_feature("template") or OS.get_cmdline_user_args().has("--boot-guard")


static func dry() -> bool:
	return OS.get_cmdline_user_args().has("--boot-guard-dry")


static func driver() -> String:
	return RenderingServer.get_current_rendering_driver_name()


## opengl3 / opengl3_angle / opengl3_es 都算兼容模式
static func is_compat(d: String) -> bool:
	return d.begins_with("opengl3")


static func log_path() -> String:
	return ProjectSettings.globalize_path(String(ProjectSettings.get_setting(
			"debug/file_logging/log_path", "user://logs/godot.log")))


## 报错里那几行「现在是什么情况」。报错面板和原生弹框共用
static func renderer_line() -> String:
	return "%s %s / %s" % [driver(), RenderingServer.get_video_adapter_api_version(),
			RenderingServer.get_current_rendering_method()]


static func gpu_line() -> String:
	return "%s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor()]


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)            # 没有这个文件 = 第一次启动，全按默认
	return cfg


static func _save(cfg: ConfigFile) -> void:
	var e := cfg.save(CFG_PATH)
	if e != OK:
		push_warning("[boot] boot.cfg 写不进去（%s）—— 这次不记「正在启动」" % error_string(e))


## 玩家在命令行里自己指定了驱动（比如那两个 SafeMode 的 bat）—— 那就听他的，不替他重启
static func _forced() -> bool:
	return OS.get_cmdline_args().has("--rendering-driver")


## 启动页一进来调。返回 **false = 已经安排重启**，调用方别再往下加载。
##
## boot.cfg 里三个键：
##   · `pending`  这次正在用哪个驱动启动；走到主菜单清空。下次还看得见 = 上次没进去
##   · `compat`   以后都用兼容模式
##   · `relaunch` 刚刚为了换兼容模式重启过自己。**不能拿 pending 记这件事** ——
##     重启出来的那个进程读到「opengl3 没进去」，会以为是自己上次失败了
static func on_boot(tree: SceneTree) -> bool:
	if not armed():
		return true
	var cfg := _load()
	var cur := driver()
	var last := String(cfg.get_value(SEC, "pending", ""))
	var compat := bool(cfg.get_value(SEC, "compat", false))
	if bool(cfg.get_value(SEC, "relaunch", false)):
		cfg.set_value(SEC, "relaunch", false)
		if not is_compat(cur) and not _forced():
			# 让它用兼容模式重启了，回来的却还是普通驱动 = 兼容模式那个进程根本没起来
			last = "opengl3"
	if not last.is_empty():
		if not is_compat(last) and not is_compat(cur) and not _forced():
			# 普通驱动上次没进去 → 兼容模式
			cfg.set_value(SEC, "last_fail", last)
			_save(cfg)
			alert(tr_lines(["BOOT_AL_LAST_FAIL", "BOOT_AL_SWITCH", ""]) + detail_lines(last))
			restart_compat(tree)
			return false
		if is_compat(last):
			# 兼容模式也没进去 → 关掉兼容模式、给日志，这次按普通启动
			compat = false
			cfg.set_value(SEC, "compat", false)
			cfg.set_value(SEC, "last_fail", last)
			_save(cfg)
			alert(tr_lines(["BOOT_AL_COMPAT_FAIL", "BOOT_AL_SEND_LOG", ""]) + detail_lines(last))
	if compat and not is_compat(cur) and not _forced():
		_save(cfg)
		restart_compat(tree)
		return false
	cfg.set_value(SEC, "pending", cur)
	_save(cfg)
	return true


## 主菜单真的画出来了（`MenuShown` 数够帧之后调）
static func on_menu_shown() -> void:
	if not armed():
		return
	var cfg := _load()
	cfg.set_value(SEC, "pending", "")
	# 用普通驱动走进来了 = 这台机器普通模式能用（比如玩家更新了驱动、或自己带参数试了一次），
	# 兼容模式就不必再强制了
	if not is_compat(driver()):
		cfg.set_value(SEC, "compat", false)
	_save(cfg)


## 启动页读屏发现 logo 那块是黑的
static func on_render_black(tree: SceneTree) -> void:
	push_error("[boot] 画面读回来是黑的：%s / %s" % [renderer_line(), gpu_line()])
	if not armed():
		return
	if is_compat(driver()):
		# 已经是兼容模式了，没有更保守的驱动可换 —— 只能给日志
		alert(tr_lines(["BOOT_AL_BLACK", "BOOT_AL_SEND_LOG", ""]) + detail_lines(driver()))
		return
	var cfg := _load()
	cfg.set_value(SEC, "last_fail", driver() + " black")
	_save(cfg)
	alert(tr_lines(["BOOT_AL_BLACK", "BOOT_AL_SWITCH", ""]) + detail_lines(driver()))
	restart_compat(tree)


## 用兼容模式重启自己。报错面板上那颗「兼容模式重启」也走这儿
static func restart_compat(tree: SceneTree) -> void:
	var args := PackedStringArray()
	var src := OS.get_cmdline_args()
	var i := 0
	while i < src.size():
		# 原来带的驱动 / 渲染方式参数摘掉（连同后面那个值），换成兼容模式那一套
		if src[i] == "--rendering-driver" or src[i] == "--rendering-method":
			i += 2
			continue
		args.append(src[i])
		i += 1
	args.append_array(COMPAT_ARGS)
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		args.append("--")
		args.append_array(user)
	if armed():
		# 「以后都用兼容模式」+「刚重启过」。pending 清掉：这一趟是**我们主动**退的，不算没进去
		var cfg := _load()
		cfg.set_value(SEC, "compat", true)
		cfg.set_value(SEC, "relaunch", true)
		cfg.set_value(SEC, "pending", "")
		_save(cfg)
	if dry():
		actions.append("restart " + " ".join(args))
		return
	OS.set_restart_on_exit(true, args)
	tree.quit()


## 原生消息框。**先把窗口最小化**：游戏是全屏的，消息框有可能被压在全屏窗口后面 ——
## 玩家看到的是「黑屏 + 游戏卡住不动」（它在等一个看不见的框点确定），比不弹还糟。
static func alert(text: String) -> void:
	if dry():
		actions.append("alert " + text)
		return
	var win := DisplayServer.window_get_mode()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	OS.alert(text, TranslationServer.translate("BOOT_AL_TITLE"))
	DisplayServer.window_set_mode(win)


## 几个 key 各翻一行、用换行接起来（ui.csv 里不写 `\n`，一行一个 key）
static func tr_lines(keys: Array) -> String:
	var out := PackedStringArray()
	for k in keys:
		out.append(TranslationServer.translate(String(k)) if not String(k).is_empty() else "")
	return "\n".join(out) + "\n"


static func detail_lines(which_driver: String) -> String:
	return "%s: %s\n%s: %s\n%s:\n%s" % [
			TranslationServer.translate("LOAD_D_RENDERER"), which_driver,
			TranslationServer.translate("LOAD_D_GPU"), gpu_line(),
			TranslationServer.translate("LOAD_D_LOG"), log_path()]


## 挂在 root 底下（不挂场景里 —— 切场景会把它一起放掉），数够主菜单画出来的帧数，
## 记一笔「这次进去了」，然后自己收掉。
class MenuShown extends Node:
	const FRAMES := 3
	var done := false

	func _ready() -> void:
		name = "boot_menu_shown"
		_count()

	func _count() -> void:
		for i in FRAMES:
			await RenderingServer.frame_post_draw
		on_menu_shown_static()
		done = true
		# 探针（端到端测兼容模式重启）：记完这一笔就退，重启出来的那个进程没人管得到它
		if OS.get_cmdline_user_args().has("--boot-quit-on-menu"):
			get_tree().quit()
		queue_free()

	func on_menu_shown_static() -> void:
		var s: GDScript = load("res://code/boot_guard.gd")
		s.call("on_menu_shown")


static func watch_menu(tree: SceneTree) -> void:
	if not armed():
		return
	tree.root.add_child.call_deferred(MenuShown.new())
