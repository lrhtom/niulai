extends Node2D

## 探针：**2F 维修室里摆对的那一件要变金色**
##
##     Godot --headless --path <项目> art/script/promo/_probe_fix_gold.tscn
##
## 用户令 2026-09-09：「2 楼修复室里面的风扇和水管 如果对其了会变成金色」。
##
## ## 查的是「染色的判据跟通关的判据是不是同一条」
##
## 这是这个改动**唯一**会悄悄坏掉的地方：`_paint()` 里染色用一条判据、
## `is_done()` 里通关用另一条，两处一走散，玩家就会看见十件全是金的、
## 按确定却说没修好（或者反过来）。所以下面每一关都**同时**问这两件事，
## 逐件比对，不是只看颜色好不好看。
##
## 颜色好不好看不在这儿验 —— 那是拿 PIL 把倍率套到真贴图上用眼睛看的
## （`C_OK_MUL` 的注释里记了那个倍率是怎么解出来的）。
##
## ## 直接改 `_rot` 而不是去点
##
## 点一下只能转 90 度，而开局朝向是随机的，靠点没法凑出「第 0 件对、
## 第 1 件不对」这种确定的现场。这里直接写 `_rot` 再调 `_paint()`，
## 测的正是那两行新代码。
##
## **不碰 user://**：只加载场景、只改内存里的数组，不写任何存档。

const SCENE := "res://floor_scene/fix_room.tscn"
const TIMEOUT := 120.0

var _ok := 0
var _bad := 0


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
			print("[gold] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _run() -> void:
	var room: Node = (load(SCENE) as PackedScene).instantiate()
	add_child(room)
	for i in 20:
		await get_tree().process_frame

	# 面板不按路径找 —— 那条路径很长而且会随版面改。挑树里有 `_open_task`
	# 那个节点，找的正好就是要用的东西。
	var panel: Node = null
	for n in _walk(room):
		if n.has_method("_open_task"):
			panel = n
	_check("找得到维修面板（有 _open_task）", panel != null)
	if panel == null:
		_finish()
		return
	var gold: Color = panel.get("_tasks")[0].get("C_OK_MUL")
	print("[gold] 金色倍率 = ", gold)

	# SCRIPTS 顺序：0 wires / 1 fans / 2 locks / 3 reboot / 4 pipes / 5 ipset
	await _one(panel, 1, "风扇", func(t: Node, i: int) -> void:
		t.get("_rot")[i] = 0)                       # 机脚朝下 = 对
	await _one(panel, 4, "水管", func(t: Node, i: int) -> void:
		t.get("_rot")[i] = int(t.get("_want")[i]))  # 转到跟标一致 = 对

	# ---- 带窗口跑时顺手拍一张实拍（headless 是 dummy 渲染器，拍出来是空的）
	if OS.get_cmdline_user_args().has("shot"):
		await _shoot(room, panel)

	_finish()


## 把平板举起来、翻到维修页、开风扇那一关，一半摆对一半不对，拍一张。
##
## **必须不带 --headless 跑** —— headless 是 dummy 渲染器，截出来是空的
## （memory/godot-verify-loop）。平板收着的时候面板在画幅外，要先 `_on_hover`。
func _shoot(room: Node, panel: Node) -> void:
	var yq := room.get_node_or_null(^"bg/cam_yunque")
	if yq != null and yq.has_method("_on_hover"):
		yq.call("_on_hover", true)
	for i in 70:
		await get_tree().process_frame
	var tab := room.get_node_or_null(^"bg/cam_yunque/display_screen/sidebar/tab_fix")
	if tab != null:
		(tab as BaseButton).button_pressed = true
	for i in 40:
		await get_tree().process_frame
	panel.call("_open_task", 1)
	await get_tree().process_frame
	var t: Node = panel.get("_tasks")[1]
	var rot: Array = t.get("_rot")
	# 一半摆对（金）、一半还歪着（青）—— 一张图里两种状态都看得见
	for i in rot.size():
		rot[i] = 0 if i % 2 == 0 else 2
	t.call("_paint")
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://fix_gold.png")
	print("[gold] 实拍 -> user://fix_gold.png  %dx%d" % [img.get_width(), img.get_height()])


## 开某一关 -> 把第 0 件弄成「对的」、第 1 件弄成「错的」-> 逐件比对。
func _one(panel: Node, idx: int, label: String, make_ok: Callable) -> void:
	panel.call("_open_task", idx)
	await get_tree().process_frame
	var t: Node = panel.get("_tasks")[idx]
	var rot: Array = t.get("_rot")
	var btns: Array = t.get("_b")
	_check("%s：拿到 %d 件" % [label, btns.size()], btns.size() > 1)
	if btns.size() < 2:
		return

	# 第 0 件摆对，第 1 件**保证摆错**
	make_ok.call(t, 0)
	make_ok.call(t, 1)
	rot[1] = (int(rot[1]) + 1) % 4          # 从对的位置再转一下 = 一定不对
	t.call("_paint")
	await get_tree().process_frame

	var gold: Color = t.get("C_OK_MUL")
	var c0 := (btns[0] as CanvasItem).modulate
	var c1 := (btns[1] as CanvasItem).modulate
	_check("%s：摆对那件是金的（%s）" % [label, c0], c0.is_equal_approx(gold))
	_check("%s：摆错那件是原色（%s）" % [label, c1], c1.is_equal_approx(Color.WHITE))

	# **最关键的一条**：染色的判据必须跟 `is_done()` 同一条。
	# 全部摆对之后，既要 is_done()，又要每一件都是金的。
	for i in btns.size():
		make_ok.call(t, i)
	t.call("_paint")
	await get_tree().process_frame
	var all_gold := true
	for b in btns:
		if not (b as CanvasItem).modulate.is_equal_approx(gold):
			all_gold = false
	_check("%s：全摆对 -> is_done() 为真" % label, bool(t.call("is_done")))
	_check("%s：全摆对 -> %d 件全是金的" % [label, btns.size()], all_gold)
	_check("%s：进度也到 100（实际 %d）" % [label, int(t.call("progress"))],
			int(t.call("progress")) == 100)


func _walk(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for c in n.get_children():
		out.append_array(_walk(c))
	return out


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[gold] ok    %s" % label)
	else:
		_bad += 1
		print("[gold] 错!   %s" % label)


func _finish() -> void:
	print("[gold] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)
