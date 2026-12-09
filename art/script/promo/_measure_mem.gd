extends Node

## 量一屏吃多少内存 / 显存（配置要求那几条数字的出处）
##
##     APPDATA=%APPDATA%/niulai_probe/_promo  Godot --path . --windowed --resolution 1280x800 \
##         res://art/script/promo/_measure_mem.tscn -- res://main.tscn [秒]
##
## **一屏一个进程**：同一个进程里连着量几屏，前一屏的贴图还在资源缓存里，后面几屏的数都偏大。
## 场景是**真的切过去**（`change_scene_to_file`），不是塞进 SubViewport —— 要量的是玩家那台机器上
## 真跑起来的样子，渲染目标就是窗口本身。量的那个节点挂在 root 底下，切场景不会被带走。
##
## 读 Godot 自己的性能计数器：
##     MEMORY_STATIC             静态内存（脚本 / 资源）
##     RENDER_VIDEO_MEM_USED     显存总占用
##     RENDER_TEXTURE_MEM_USED   其中贴图

const DEFAULT_WAIT := 6.0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		printerr("[mem] 用法：-- <场景> [秒]")
		get_tree().quit(2)
		return
	if not OS.get_user_data_dir().replace("\\", "/").contains("/niulai_probe/"):
		printerr("[mem] 拒绝跑：不在隔离的 user 目录里（有的场景一进来就写存档）")
		get_tree().quit(2)
		return
	# 自己就是 current_scene，一切换场景自己就被释放了、协程跟着断 ——
	# 所以先在 root 底下复制一个自己（name = runner）来干活，同 _probe_door 的做法
	if name != "runner":
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	var scene := a[0]
	var wait := float(a[1]) if a.size() > 1 else DEFAULT_WAIT
	await get_tree().process_frame
	get_tree().change_scene_to_file(scene)
	var peak_v := 0.0
	var peak_t := 0.0
	var t := 0.0
	while t < wait:
		await get_tree().process_frame
		t += get_process_delta_time()
		peak_v = maxf(peak_v, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		peak_t = maxf(peak_t, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var mb := 1048576.0
	print("[mem] %s  static %.0f MB  video %.0f MB (峰值 %.0f)  textures %.0f MB (峰值 %.0f)  窗口 %s" % [
		scene, Performance.get_monitor(Performance.MEMORY_STATIC) / mb,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / mb, peak_v / mb,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / mb, peak_t / mb,
		DisplayServer.window_get_size()])
	get_tree().quit(0)
