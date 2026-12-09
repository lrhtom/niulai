extends Node
## 写信附件那两个 bug 的回归探针（headless）。
##
##     Godot --headless --path <项目> art/script/promo/_probe_mail_att.tscn
##
## 用户 2026-09-10 报的两条：
##
##   1.「勾选了全部证据文件 + 勾选其他文件，但是无法提交」
##      —— 第一版 `_report_ok()` 要求附件**正好**是六份证据
##   2.「选择完文件后但是不发送，然后玩家删除文件，证据计数没有及时更新」
##      —— 草稿附件是一串 id，文件夹那边删了文件，这边的 id 还留着
##
## 走真的 OS 桌面（niulai_os.tscn 装在一个 SubViewport 里，**自己吃输入**，
## 见 os_walk.gd 那段 handle_input_locally 的教训），两扇窗都是 `open_app` 开的，
## 删文件走「文件夹」那颗键的 `_on_del()` 两下 —— 就是玩家那条路。
## 9 号位，跑完删掉。最后一段真的寄出举报，会切到老板结局那一屏。

const SCENE := "res://niulai_os.tscn"
const DOCS := preload("res://code/os/os_docs.gd")
const END := preload("res://code/endings.gd")
const SCRATCH := 9
const T_NEW := 2

var _ok := 0
var _bad := 0
var desk: Node
var mail: Node
var doc: Node


func _ready() -> void:
	if name != "runner":
		var r := Node.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		get_tree().create_timer(90.0).timeout.connect(func() -> void:
			print("[mailatt] TIMEOUT")
			get_tree().quit(2))
		return
	_run()


func _exit_tree() -> void:
	if name == "runner":
		var p := PlayersData.slot_path(SCRATCH)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(what: String, cond: bool, extra := "") -> void:
	if cond:
		_ok += 1
		print("  ok   %-44s %s" % [what, extra])
	else:
		_bad += 1
		print("  错!  %-44s %s" % [what, extra])


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## 窗里那个 app 本体（脚本是 `path` 的那个节点）。
func _app(win: Node, path: String) -> Node:
	if win.get_script() != null and (win.get_script() as Script).resource_path == path:
		return win
	for c in win.get_children():
		var r := _app(c, path)
		if r != null:
			return r
	return null


func _att() -> Array:
	return (mail.get("_att") as Array).duplicate()


func _note() -> String:
	var l := mail.get("_rep_note") as Label
	return l.text if l.visible else "(不显示)"


## 在「文件夹」里选中 id 那一份，按两下删除（玩家那条路）。
func _del_in_folder(id: String) -> void:
	var fid := "evid" if id.begins_with("evid_") else "call"
	var fs: Array = DOCS.folders()
	for i in fs.size():
		if String((fs[i] as Dictionary)["id"]) == fid:
			doc.call("_pick_fold", i)
	var files: Array = doc.get("_files")
	for j in files.size():
		if String((files[j] as Dictionary)["id"]) == id:
			doc.call("_pick_file", j)
	doc.call("_on_del")
	doc.call("_on_del")
	await _frames(3)


func _run() -> void:
	print("[mailatt] 写信附件：多附文件能举报 / 删了文件草稿跟着少")
	PlayersData.slot = SCRATCH
	PlayersData.data = PlayersData.DEFAULT.duplicate(true)
	PlayersData.data["night"] = 6
	for id: String in DOCS.evid_ids():
		PlayersData.data[id] = true          # EVID 的 id == flag
	PlayersData.save_data()

	var vp := SubViewport.new()
	vp.size = Vector2i(2560, 1600)
	vp.handle_input_locally = true
	add_child(vp)
	desk = (load(SCENE) as PackedScene).instantiate()
	vp.add_child(desk)
	await _frames(70)
	desk.call("open_app", "doc")
	desk.call("open_app", "mail")
	await _frames(12)
	var opened: Dictionary = desk.get("_open")
	mail = _app(opened["mail"], "res://code/os/app_mail.gd")
	doc = _app(opened["doc"], "res://code/os/app_doc.gd")
	_check("两扇窗都开出来了", mail != null and doc != null)
	if mail == null or doc == null:
		get_tree().quit(1)
		return

	mail.call("_go_tab", T_NEW)
	var contacts: Array = (mail.get_script() as Script).get_script_constant_map()["CONTACTS"]
	for i in contacts.size():
		if String((contacts[i] as Dictionary)["name"]) == "MAIL_C_AMR":
			mail.call("_pick_to", i)
	_check("收件人是市场局", bool(mail.call("_is_amr")))

	# ---- bug 1：六份证据 + 别的文件
	print("[mailatt] >>> 六份证据全勾，再勾两份通话记录")
	for id: String in DOCS.evid_ids():
		mail.call("_toggle_att", id)
	mail.call("_toggle_att", "call_1")
	mail.call("_toggle_att", "call_2")
	_check("附件 8 份", _att().size() == 8, str(_att()))
	_check("算够格（多附不碍事）", bool(mail.call("_report_ok")))
	_check("红字不显示", not (mail.get("_rep_note") as Label).visible, _note())

	# ---- bug 2：挑完不寄，去文件夹删文件
	print("[mailatt] >>> 挑文件那层开着，去文件夹删掉通话记录 1")
	mail.call("_open_pick")
	await _frames(2)
	await _del_in_folder("call_1")
	_check("文件夹那边真删了", DOCS.is_deleted("call_1"))
	_check("草稿附件里没有 call_1 了", not _att().has("call_1"), str(_att()))
	_check("附件栏不再印它", not (mail.get("_v_att2") as Label).text.contains(DOCS.name_of("call_1")),
			(mail.get("_v_att2") as Label).text)
	var lst := mail.get("_pick_list") as Node
	_check("挑文件那一列也没有它了", lst.find_child("pk_call_1", false, false) == null)
	_check("仍然够格（六份还在）", bool(mail.call("_report_ok")))

	var victim: String = DOCS.evid_ids()[0]
	print("[mailatt] >>> 再删一份证据 %s" % victim)
	await _del_in_folder(victim)
	_check("草稿附件里没有它了", not _att().has(victim), str(_att()))
	_check("证据计数跟着掉到 5", int(mail.call("_evid_att")) == 5, str(mail.call("_evid_att")))
	var need := DOCS.evid_ids().size()
	_check("红字出来了、写的是 5/%d" % need,
			(mail.get("_rep_note") as Label).visible and _note().contains("5/%d" % need), _note())
	_check("不够格", not bool(mail.call("_report_ok")))
	var n0 := PlayersData.mail_list().size()
	mail.call("_on_send")
	await _frames(2)
	_check("举报没寄出去", PlayersData.mail_list().size() == n0)
	_check("没打出老板结局", not PlayersData.has_ending(END.BOSS))

	# ---- 寄得出去：把那一份还回来（只在 9 号位上改墓碑），六份 + 一份通话记录
	print("[mailatt] >>> 六份证据 + 通话记录 2，按举报")
	(PlayersData.data["doc_del"] as Array).erase(victim)
	PlayersData.save_data()
	desk.call("note_save_changed")
	mail.call("_toggle_att", victim)
	_check("又够格了", bool(mail.call("_report_ok")), str(_att()))
	n0 = PlayersData.mail_list().size()
	mail.call("_on_send")
	await _frames(2)
	_check("举报寄出去了（多了一封去信 + 市场局两封）",
			PlayersData.mail_list().size() == n0 + 3, "%d -> %d" % [n0, PlayersData.mail_list().size()])
	var sent: Dictionary = {}
	for m in PlayersData.mail_in("out"):
		sent = m
	_check("去信带着 7 份附件", (sent.get("att", []) as Array).size() == 7, str(sent.get("att")))
	_check("打出老板结局", PlayersData.has_ending(END.BOSS))

	print("[mailatt] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0 if _bad == 0 else 1)
