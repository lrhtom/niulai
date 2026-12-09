@tool
extends EditorPlugin

## **数据位置保护**（2026-09-11 用户令：「在导出时加一道检查」「记死了，永远永远不要动数据位置」）。
##
## 玩家数据只能在 `%APPDATA%/Godot/app_userdata/Five night's at NIULAI/`。决定这个位置的是三项
## 项目设置：`use_custom_user_dir`、`custom_user_dir_name`、`config/name`（文件夹就叫项目名）。
## 这个插件保证它们永远是原样。
##
## ## 出过的事（同一天挪了两次）
##
##   1. 旧版探针包装脚本（run_isolated.py / run_name_probe.py）跑探针时往 project.godot 临时写
##      `use_custom_user_dir=true` + `custom_user_dir_name="niulai_probe"`，跑完删掉。
##      用户的编辑器一直开着，把这两行读进了内存、文件还原后内存里没撤 —— 导出的发布版
##      exe 里写死了探针目录，发布版的存档跟编辑器里 F5 的不是一份。
##   2. 照着改的时候只清了名字、没取消勾选：`use_custom_user_dir=true` + 空名字 =
##      `%APPDATA%/Five night's at NIULAI/`，发布版和 F5 一起挪进了一个空文件夹。
## 包装脚本已经改成换 APPDATA 环境变量、不再碰 project.godot；这个插件是剩下的那道保险。
##
## ## 做两件事
##
##   1. **插件启用 / 编辑器打开时**查一遍：不对就改回原样**并存盘**
##      （这时编辑器刚从磁盘读过 project.godot，拿内存存回去不会盖掉别人的改动）；
##   2. **每次导出开头**再查一遍（`_export_begin`）：不对就改回原样 ——
##      **这一次导出就是对的**（实测：_export_begin 里改的设置会进这次导出的 project.binary），
##      同时报一条错说清楚。这一步**不存盘**：出事的时候磁盘上那份往往是好的、
##      坏的是编辑器内存，不拿内存去盖磁盘。
##
## 导出插件中止不了导出，所以是「改对了再导」，不是「拦下来」。
##
## ## 启动页保护（2026-09-13 加的，同一个路子）
##
## 用户令「将一开始的黑幕改为动态 loading … 不再强制 D3D12 并且添加加载页面」：
## `run/main_scene` 改成了 `boot.tscn`（启动页 + 进不去时的报错），
## `rendering_device/driver.windows` 从 `d3d12` 改成了 `vulkan`（D3D12 只在「启动失败」时才退回，
## 驱动能起来但画不出东西的机器就一直黑着）。
## 改的时候用户的编辑器开着 —— 跟 09-11 那次一模一样：编辑器内存里还是 gate.tscn + d3d12，
## 从它导出的包就等于这两件事全没做。所以这两项也在同样两个时机查、同样改回。
## 2026-09-14 又加了窗口那几项（固定 1920x1080 窗口 / 不全屏 / 不能拖 / aspect = keep），同一个理由。

var _exp: ExportGuard


func _enter_tree() -> void:
	_exp = ExportGuard.new()
	add_export_plugin(_exp)
	var bad := ExportGuard.problems()
	if not bad.is_empty():
		ExportGuard.fix()
		ProjectSettings.save()
		ExportGuard.shout("[数据位置保护] 项目设置动过玩家数据的位置：%s。已经改回原样并存盘 —— %s"
				% ["；".join(bad), ExportGuard.HOME])
	var boot_bad := ExportGuard.boot_problems()
	if not boot_bad.is_empty():
		ExportGuard.boot_fix()
		ProjectSettings.save()
		ExportGuard.shout("[启动页保护] %s。已经改回并存盘" % "；".join(boot_bad))


func _exit_tree() -> void:
	if _exp != null:
		remove_export_plugin(_exp)
		_exp = null


class ExportGuard extends EditorExportPlugin:
	## 项目名 = user 目录的文件夹名。**改它就是挪存档**（2026-09-08 改过一次，旧存档留在了旧文件夹）
	const NAME := "Five night's at NIULAI"
	const HOME := "%APPDATA%/Godot/app_userdata/Five night's at NIULAI"

	func _get_name() -> String:
		return "NiulaiExportGuard"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, path: String, _flags: int) -> void:
		var boot_bad := boot_problems()
		if not boot_bad.is_empty():
			boot_fix()
			shout(("[启动页保护] 编辑器里的设置会让 %s 跳过启动页 / 强制 D3D12 / 窗口不是固定 1920x1080：%s。这一次导出已经按" +
					"启动页 + Vulkan + 1920x1080 窗口导（导出的包没问题）；编辑器里也改回来了（没存盘）。" +
					"编辑器是在改 project.godot 之前打开的话，重开一下编辑器。") % [path.get_file(), "；".join(boot_bad)])
		var bad := problems()
		if bad.is_empty():
			return
		fix()
		shout(("[数据位置保护] 编辑器里的设置会把 %s 的存档挪走：%s。这一次导出已经按原来的位置导" +
				"（%s），导出的包没问题；编辑器里这几项也改回来了（没存盘，磁盘上的 project.godot 没动）。")
				% [path.get_file(), "；".join(bad), HOME])

	## 编辑器内存里那份项目设置，哪几项动了数据位置（一项一句）。空 = 没问题
	static func problems() -> PackedStringArray:
		var out := PackedStringArray()
		if bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)):
			var dir := String(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""))
			out.append("开了「使用自定义用户目录」（%s）" % (dir if not dir.is_empty() else "名字空着 = 用项目名"))
		var nm := String(ProjectSettings.get_setting("application/config/name", ""))
		if nm != NAME:
			out.append("项目名是「%s」，不是「%s」" % [nm, NAME])
		return out

	const BOOT_SCENE := "res://boot.tscn"
	const DRIVER_KEY := "rendering/rendering_device/driver.windows"

	## 窗口固定 1920x1080、不全屏、不能拖、画面比例锁死加黑边（用户令 2026-09-14）
	## 内部坐标 2560x1440 = 1920x1080 同比例放大 4/3（美术图都是 2560 宽，不用缩）
	const DISPLAY := {
		"display/window/size/viewport_width": 2560,
		"display/window/size/viewport_height": 1440,
		"display/window/size/mode": 0,
		"display/window/size/resizable": false,
		"display/window/size/window_width_override": 1920,
		"display/window/size/window_height_override": 1080,
		"display/window/stretch/aspect": "keep",
	}

	static func boot_problems() -> PackedStringArray:
		var out := PackedStringArray()
		for k: String in DISPLAY:
			if ProjectSettings.get_setting(k) != DISPLAY[k]:
				out.append("%s 是 %s，应该是 %s" % [k, ProjectSettings.get_setting(k), DISPLAY[k]])
		var ms := String(ProjectSettings.get_setting("application/run/main_scene", ""))
		# 存成 uid:// 的也认：编辑器存盘时可能把路径换成 uid
		if ms.begins_with("uid://"):
			var id := ResourceUID.text_to_id(ms)
			if ResourceUID.has_id(id):
				ms = ResourceUID.get_id_path(id)
		if ms != BOOT_SCENE:
			out.append("主场景是「%s」，不是启动页 %s" % [ms, BOOT_SCENE])
		if String(ProjectSettings.get_setting(DRIVER_KEY, "vulkan")) == "d3d12":
			out.append("Windows 渲染驱动被设成了 d3d12")
		return out

	static func boot_fix() -> void:
		for k: String in DISPLAY:
			ProjectSettings.set_setting(k, DISPLAY[k])
		ProjectSettings.set_setting("application/run/main_scene", BOOT_SCENE)
		if String(ProjectSettings.get_setting(DRIVER_KEY, "vulkan")) == "d3d12":
			ProjectSettings.set_setting(DRIVER_KEY, "vulkan")

	static func fix() -> void:
		ProjectSettings.set_setting("application/config/use_custom_user_dir", false)
		ProjectSettings.set_setting("application/config/custom_user_dir_name", "")
		ProjectSettings.set_setting("application/config/name", NAME)

	## 报错：输出面板一条红字 + 右下角一条提示（4.3 起才有 get_editor_toaster，没有就只打红字）
	static func shout(msg: String) -> void:
		push_error(msg)
		if EditorInterface.has_method("get_editor_toaster"):
			var t: Object = EditorInterface.call("get_editor_toaster")
			if t != null:
				t.call("push_toast", msg, 2)
