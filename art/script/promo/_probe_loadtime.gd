extends Node

## 探针：**一屏要加载多久**（用户问 2026-09-13「会不会有加载很久的问题」）—— 带窗口、真 GPU、一屏一进程
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_loadtime.tscn \
##         --windowed --resolution 1280x800 --position 0,0 --audio-driver Dummy -- <场景路径>
##
## 量四段：
##   boot    引擎起来到这个探针 _ready 的毫秒数（autoload、字体、翻译都在这段里）
##   load    ResourceLoader.load(场景)：读 .tscn + 它引用的全部贴图 / 音频（解码 PNG / WebP 就在这里）
##   inst    instantiate() + add_child + 各脚本 _ready
##   first   add_child 之后到第一帧画出来（GPU 上传贴图、编译管线）
## 然后再跑 60 帧，报最长的一帧（首帧之后还卡不卡）和显存。
##
## 数字只对**这台机器、热文件缓存**成立；给的是量级，不是承诺。

var _t := {}


func _ready() -> void:
	_t["boot"] = Time.get_ticks_msec()
	var a := OS.get_cmdline_user_args()
	if a.is_empty():
		printerr("用法: -- <场景路径>")
		get_tree().quit(2)
		return
	if not OS.get_user_data_dir().replace("\\", "/").contains("/niulai_probe/"):
		printerr("[loadtime] 拒绝跑：走 run_isolated.py")
		get_tree().quit(2)
		return
	_run(a[0])


func _run(path: String) -> void:
	await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var ps: PackedScene = ResourceLoader.load(path)
	var t1 := Time.get_ticks_usec()
	if ps == null:
		printerr("[loadtime] 加载不出来 ", path)
		get_tree().quit(3)
		return
	var sc := ps.instantiate()
	add_child(sc)
	var t2 := Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var t3 := Time.get_ticks_usec()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in 60:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	var vram := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var tex := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var ram := OS.get_static_memory_usage() / 1048576.0
	print("[loadtime] %-44s boot %5d ms | load %6.0f ms | inst %5.0f ms | first %5.0f ms | 之后最长一帧 %5.0f ms | 显存 %4.0f MB (贴图 %4.0f) | 内存 %4.0f MB"
			% [path.get_file(), int(_t["boot"]), (t1 - t0) / 1000.0, (t2 - t1) / 1000.0,
			(t3 - t2) / 1000.0, worst, vram, tex, ram])
	get_tree().quit(0)
