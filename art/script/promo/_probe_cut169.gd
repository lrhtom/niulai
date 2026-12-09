extends Node

## 探针：16:10 → 16:9 会被切掉的元素（用户令 2026-09-14「将游戏分辨率写死为 1920x1080」
## 「全部元素也按照 1920x1080 重置 位置和分布」）
##
##     python art/script/run_isolated.py res://art/script/promo/_probe_cut169.tscn \
##         --windowed --resolution 640x400 --position 0,0 --audio-driver Dummy -- <场景> <输出前缀> [poke]
##
## 同一个场景各开一遍 2560x1600 和 2560x1440 的 SubViewport，树里每个**画得出东西**的节点
## （Sprite2D / Label / Button / TextureRect / ColorRect / Panel …，看不见的也算，标「隐藏」）
## 换算到视口坐标：**在 1600 高那屏里整个在画面里、在 1440 高那屏里有一截出了画面**的，列出来。
## 本来就比画面大的背景（宽高都超出视口）另列一类「背景」，要看的是它有没有被裁掉关键内容。
##
## 顺带各存一张截图：<输出前缀>_1600.png / _1440.png。

var _shots := ""


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 2:
		printerr("用法: -- <场景> <输出前缀> [poke]")
		get_tree().quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var poke := a[2] if a.size() > 2 else "-"
	var r1600 := await _run(a[0], Vector2i(2560, 1600), poke, a[1] + "_1600.png")
	var r1440 := await _run(a[0], Vector2i(2560, 1440), poke, a[1] + "_1440.png")
	var cut := PackedStringArray()
	var bg := PackedStringArray()
	for k in r1440:
		var r: Rect2 = r1440[k]["rect"]
		var view := Rect2(0, 0, 2560, 1440)
		if not r1600.has(k):
			continue
		var r0: Rect2 = r1600[k]["rect"]
		var view0 := Rect2(0, 0, 2560, 1600)
		# 露在画面里的比例。原来就故意探出边一点的（值班室底边的横条探出 8px）也要算：
		# 看的是「16:9 下比 16:10 下少露了多少」，少了一成以上就报
		var f0 := _frac(r0, view0)
		var f1 := _frac(r, view)
		var tag: String = r1440[k]["tag"]
		if r.size.x >= 2400.0 and r.size.y >= 1400.0:
			# 整屏大的：原来盖满 1600、现在有没有被裁
			if r0.position.y <= 4.0 and r0.end.y >= 1596.0 and not (r.position.y <= 4.0 and r.end.y >= 1436.0):
				bg.append("%s  %s  1600:%s  1440:%s" % [k, tag, _rs(r0), _rs(r)])
			elif r0.size.y <= 1604.0 and r.size.y > 1444.0:
				bg.append("%s  %s  1600:%s  1440:%s（整屏图，1440 下被裁 %d px）" % [k, tag, _rs(r0), _rs(r), int(r.size.y - 1440.0)])
			continue
		if f0 > 0.3 and f1 < f0 - 0.1:
			cut.append("%s  %s  露出 %d%% -> %d%%  1600:%s  1440:%s" % [k, tag, int(f0 * 100), int(f1 * 100), _rs(r0), _rs(r)])
	print("[cut] %s  切掉 %d 个  整屏图 %d 个" % [a[0], cut.size(), bg.size()])
	for c in cut:
		print("[cut]   切  ", c)
	for b in bg:
		print("[cut]   图  ", b)
	get_tree().quit(0)


func _run(path: String, size: Vector2i, poke: String, shot: String) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = size
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	vp.handle_input_locally = true
	add_child(vp)
	var sc: Node = (load(path) as PackedScene).instantiate()
	vp.add_child(sc)
	for i in 45:
		await get_tree().process_frame
	if poke != "-":
		for step in poke.split("|"):
			var kv := step.split(":")
			if kv[0] == "wait":
				for i in int(kv[1]):
					await get_tree().process_frame
			elif kv[0] == "call":
				var n := sc.get_node_or_null(NodePath(kv[1]))
				if n == null:
					printerr("[cut] 找不到 ", kv[1])
				elif kv.size() > 3:
					n.call(kv[2], _val(kv[3]))
				else:
					n.call(kv[2])
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null:
		img.save_png(shot)
	var out := {}
	for n in _walk(sc):
		var ci := n as CanvasItem
		if ci == null:
			continue
		var r := _screen_rect(ci)
		if r.size.x < 2.0 or r.size.y < 2.0:
			continue
		out[str(sc.get_path_to(n))] = {"rect": r, "tag": "[%s%s]" % [n.get_class(), "" if ci.is_visible_in_tree() else " 隐藏"]}
	sc.queue_free()
	vp.queue_free()
	await get_tree().process_frame
	return out


func _val(s: String) -> Variant:
	if s == "true":
		return true
	if s == "false":
		return false
	if s.is_valid_int():
		return int(s)
	return s


func _frac(r: Rect2, view: Rect2) -> float:
	var a := r.size.x * r.size.y
	if a <= 0.0:
		return 0.0
	var i := r.intersection(view)
	return (i.size.x * i.size.y) / a


func _rs(r: Rect2) -> String:
	return "(%d,%d %dx%d)" % [r.position.x, r.position.y, r.size.x, r.size.y]


func _walk(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_walk(c))
	return out


func _screen_rect(ci: CanvasItem) -> Rect2:
	var local := Rect2()
	if ci is Sprite2D:
		var s := ci as Sprite2D
		if s.texture == null:
			return Rect2()
		local = s.get_rect()
	elif ci is Label:
		if (ci as Label).text.strip_edges().is_empty():
			return Rect2()
		local = Rect2(Vector2.ZERO, (ci as Control).size)
	elif ci is BaseButton or ci is TextureRect or ci is ColorRect or ci is Panel or ci is PanelContainer \
			or ci is NinePatchRect or ci is LineEdit or ci is ProgressBar or ci is RichTextLabel:
		local = Rect2(Vector2.ZERO, (ci as Control).size)
	else:
		return Rect2()
	if not ci.is_inside_tree():
		return Rect2()
	var xf := ci.get_global_transform_with_canvas()
	var p := [xf * local.position, xf * Vector2(local.end.x, local.position.y),
			xf * local.end, xf * Vector2(local.position.x, local.end.y)]
	var r := Rect2(p[0], Vector2.ZERO)
	for q in p:
		r = r.expand(q)
	return r
