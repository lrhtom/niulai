extends Node

## 走一遍**这一整条线**并逐屏截图 —— 证据 / 举报 / 两个结局 / 监狱
##
##     Godot --path . --windowed --resolution 640x400 --audio-driver Dummy \
##           --quit-after 4000 art/script/promo/end_walk.tscn -- user://endwalk zh_CN
##
##     参数 1  截图输出目录（user:// 下）
##     参数 2  语言（en / zh_CN），默认 zh_CN
##
## ## 为什么不能只跑 headless 探针
##
## `_probe_ending.gd` 验的是**数据**（表对不对、钱到没到、结局记没记）。
## 这一屏验的是**画面**：警灯有没有扫、字有没有超框、桌上那捆炸药摆在
## 桌面上还是浮在半空。headless 是 dummy 渲染器，截出来是空的
## （memory/godot-verify-loop）。所以这个脚本**必须带窗口跑**。
##
## ## ⚠ 它会真的写盘 —— 所以**换一个存档位跑**
##
## 要看证据夹里那六份、要看邮箱里那封军火广告，就得先把存档摆成那个样子。
## 但**不碰玩家的存档**：把 `PlayersData.slot` 设成 `SCRATCH`(9)，
## 写的是 `user://save_9.json` —— 游戏里不存在的一个位
## （memory/probe-deleted-user-save）。理由见 `SCRATCH` 上面那段。
##
## ## 渲到 SubViewport，不用主窗口
##
## 同 `os_walk.gd`：主窗口是 640x400，直接截等于截一张缩略图。
## SubViewport 钉死 2560x1600 = 项目基准分辨率。
## `handle_input_locally = true` —— 这个脚本一次真鼠标事件都不发，
## 全靠直接调方法驱动（os_walk 那边为这条注释付过代价）。

const END := preload("res://code/endings.gd")
const OS_SCENE := "res://niulai_os.tscn"
const OFFICE := "res://main.tscn"

## 探针专用的存档位。**9 号是游戏里不存在的位**（`PlayersData.SLOTS = 5`），
## 所以它对应的 `user://save_9.json` 跟玩家那三个号毫无关系。
##
## 2026-09-09 之前这儿走的是「搬开玩家的存档 -> 跑 -> 搬回来」，
## 结果被咬了两次：还原完之后进程还没退干净，这期间任何一次
## `save_data()` 都会把探针数据写回刚还原好的真文件。补了一句
## `load_data()` 之后又发生了一次 —— 那条路上「谁在什么时候写盘」
## 数不清，补哪一处都不算数。**换一个位跑，从根上不碰它们。**
const SCRATCH := 9

## 一屏建好之后等几帧再截。控件是这一帧建的，下一帧才排版。
const SETTLE := 70
const AFTER := 14

var _vp: SubViewport
var _out := "user://endwalk"


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	_out = a[0] if a.size() > 0 else "user://endwalk"
	var loc: String = a[1] if a.size() > 1 else "zh_CN"
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	# **不能用 `I18n.set_locale`** —— 那个会把语言写进玩家的 settings.cfg。
	# 走内部那个不落盘的入口（同 promo 里其它几个脚本）。
	I18n._set_locale_internal(loc, false)

	_vp = SubViewport.new()
	_vp.size = Vector2i(
			int(ProjectSettings.get_setting("display/window/size/viewport_width", 2560)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 1600)))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.handle_input_locally = true
	add_child(_vp)

	_use_scratch()
	_fake_save()
	DirAccess.make_dir_recursive_absolute(_out)
	await _run()
	_wipe()
	get_tree().quit(0)


func _exit_tree() -> void:
	_wipe()


# ---------------------------------------------------------------- 隔离
## 切到探针那个位。**不动玩家的任何文件**，见 `SCRATCH`。
func _use_scratch() -> void:
	_wipe()
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.save_data()
	print("%s 用 %d 号位跑：%s" % ["[endwalk]", SCRATCH,
			PlayersData.slot_path(SCRATCH)])


## 把探针那个位删掉。**幂等**，而且删的是一个玩家永远看不到的文件，
## 所以就算漏删也只是留个垃圾。
func _wipe() -> void:
	# 正本 + .tmp/.bak/.broken 一起删（players_data.slot_files，2026-09-11）
	for p: String in PlayersData.slot_files(SCRATCH):
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))




## 摆一份"什么都拿到了"的存档：六份证据 + 一件炸药 + 一笔钱 + 五夜全过。
## **只写内存那份的落盘**，用户的已经搬走了。
func _fake_save() -> void:
	const DOCS := preload("res://code/os/os_docs.gd")
	for e: Dictionary in DOCS.EVID:
		PlayersData.data[String(e["flag"])] = true
	PlayersData.data["night"] = 6
	PlayersData.data["money"] = 9000
	PlayersData.data["tnt"] = true
	PlayersData.data["rank"] = PlayersData.Rank.MANAGER
	PlayersData.save_data()


# ---------------------------------------------------------------- 截图
func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	var p := "%s/%s.png" % [_out, nm]
	img.save_png(p)
	print("[endwalk] %-22s %dx%d" % [nm, img.get_width(), img.get_height()])


func _wait(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## 等到某一屏自己的时钟走到 `t` 秒（那一屏得有个 `_t`）。
func _until(sc: Node, t: float) -> void:
	var guard := 0
	while float(sc.get("_t")) < t and guard < 3000:
		await get_tree().process_frame
		guard += 1


## 换一屏。旧的先摘干净 —— 留着的话两屏叠在一起，截出来分不清谁是谁。
func _load(path: String) -> Node:
	for c in _vp.get_children():
		_vp.remove_child(c)
		c.queue_free()
	await get_tree().process_frame
	var ps := load(path) as PackedScene
	if ps == null:
		printerr("[endwalk] 载不进 ", path)
		return null
	var sc := ps.instantiate()
	_vp.add_child(sc)
	return sc


# ============================================================================
func _run() -> void:
	await _os_pages()
	await _office()
	await _endings()


## 牛来 OS：证据夹 + 军火广告 + 写信那一页（举报）。
func _os_pages() -> void:
	var desk := await _load(OS_SCENE)
	if desk == null:
		return
	await _wait(SETTLE)

	# ---- 文件夹：翻到证据夹
	desk.call("open_app", "doc")
	await _wait(AFTER)
	var dw: Variant = (desk.get("_open") as Dictionary).get("doc")
	var doc: Node = _find(dw as Node, "_pick_fold") if dw != null else null
	if doc != null:
		desk.call("raise", dw)
		await _wait(AFTER)
		var nf: int = (doc.get("_fold_btn") as Array).size()
		for i in nf:
			doc.call("_pick_fold", i)
			await _wait(AFTER)
			await _shot("01_doc_%d" % i)
		# 最后一夹（证据）里逐份翻，顺便把删除键举起来看一眼
		var nfiles: int = (doc.get("_files") as Array).size()
		for i in mini(nfiles, 3):
			doc.call("_pick_file", i)
			await _wait(AFTER)
			await _shot("02_doc_file_%d" % i)
		doc.call("_on_del")               # 第一下只是举起确认，不会真删
		await _wait(AFTER)
		await _shot("03_doc_del_armed")

	# ---- 邮箱：军火广告 + 写信页
	desk.call("open_app", "mail")
	await _wait(AFTER)
	var mw: Variant = (desk.get("_open") as Dictionary).get("mail")
	var mail: Node = _find(mw as Node, "_go_tab") if mw != null else null
	if mail != null:
		desk.call("raise", mw)
		await _wait(AFTER)
		# 收件箱里挑那封军火广告
		var lst: Array = mail.get("_mail")
		for i in lst.size():
			if String((lst[i] as Dictionary).get("kind", "")) == PlayersData.ARMS_KIND:
				mail.call("_select", i)
		await _wait(AFTER)
		await _shot("04_mail_arms")
		# 写信页：收件人挑市场局，什么都不附 -> 该显示「证据不足」
		mail.call("_go_tab", int(mail.get("T_NEW")))
		var cts: Array = mail.get("CONTACTS")
		mail.call("_pick_to", cts.size() - 1)
		await _wait(AFTER)
		await _shot("05_mail_report_short")
		# 六份全附上 -> 键上该写「举报」、红字该消失
		const DOCS2 := preload("res://code/os/os_docs.gd")
		for id in DOCS2.evid_ids():
			mail.call("_toggle_att", String(id))
		await _wait(AFTER)
		await _shot("06_mail_report_ready")
		# **绝不调 `_on_send`** —— 那会真的切场景 + 写存档（os_walk 同）。


## 值班室：桌上那捆炸药。
func _office() -> void:
	Global.start_night(1)
	var sc := await _load(OFFICE)
	if sc == null:
		return
	await _wait(SETTLE)
	await _shot("07_office_tnt")
	# 举起确认那一下（第一次点）
	var tnt := _find_name(sc, &"desk_tnt")
	if tnt != null:
		tnt.call("_on_pressed")
		await _wait(AFTER)
		await _shot("08_office_tnt_armed")
	Global.running = false


## 三个结局屏。打字机那两屏各截三张：开场、第一句、翻到最后一句。
func _endings() -> void:
	for e: Dictionary in END.ALL:
		var id := String(e["id"])
		var sc := await _load(String(e["scene"]))
		if sc == null:
			continue
		await _wait(20)
		await _shot("09_%s_open" % id)          # 只有画面，字还没出
		if id == END.BOOM:
			# 自爆那屏 2026-09-10 起是实时 3D：楼一层一层往上炸、烧着、镜头晃 8 字，
			# 然后才出字。**按它自己的时间表等**（`subs_at()`），别写死帧数 ——
			# 层数 / 节奏改一次这儿就对不上。中间补两张：炸到一半 / 炸完烧起来。
			await _until(sc, float(sc.get("T_FIRST")) + 3.0 * float(sc.get("T_STEP")) + 0.25)
			await _shot("09b_boom_blast")
			await _until(sc, float(sc.call("last_blast_at")) + 1.6)
			await _shot("09c_boom_burn")
			await _until(sc, float(sc.call("subs_at")) + 0.7)
		else:
			await _wait(140)
		await _shot("10_%s_line1" % id)
		var ty := _find_name(sc, &"typer")
		if ty != null:
			var n: int = int(ty.call("line_count"))
			# 翻到倒数第二句就停 —— 翻完最后一句会触发 `finished`，
			# 那一下会淡黑 + 切场景，截到的是一张黑图。
			for i in maxi(0, n - 2):
				ty.call("_next")
				await _wait(4)
			await _wait(60)
			await _shot("11_%s_last" % id)
		# 自爆那屏再等几秒截一张：8 字晃到另一头、火烧到最旺
		# —— **只截一张的话看不出镜头在动**。
		if id == END.BOOM:
			await _wait(240)
			await _shot("11b_boom_fire")
	# 牢房
	var pr := await _load(END.PRISON_SCENE)
	if pr != null:
		await _wait(120)
		await _shot("12_prison")


# ---------------------------------------------------------------- 找节点
func _find(n: Node, m: String) -> Node:
	if n == null:
		return null
	if n.has_method(m):
		return n
	for c in n.get_children():
		var r := _find(c, m)
		if r != null:
			return r
	return null


func _find_name(n: Node, nm: StringName) -> Node:
	if n.name == nm:
		return n
	for c in n.get_children():
		var r := _find_name(c, nm)
		if r != null:
			return r
	return null
