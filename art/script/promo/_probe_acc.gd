extends Node2D

## 探针：账号页那个**撞名红字**的版面（只看排版，不写盘）
##
##     Godot --path . res://art/script/promo/_probe_acc.tscn
##
## 只 new 一个 gate_accounts、开新建弹框、把红字点亮。
## **一个存档都不建** —— 建号那条路由 _probe_names.gd 在临时 user 目录里验。
const ACC := preload("res://code/gate_accounts.gd")

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var lay := CanvasLayer.new()
	lay.layer = -1
	add_child(lay)
	lay.add_child(bg)
	var a: CanvasLayer = ACC.new()
	add_child(a)
	await get_tree().process_frame
	await get_tree().process_frame
	# 挑一个空位开新建框；三个位都满就拿 1 号（只看版面，不会真建）
	var n := 1
	for i in range(1, PlayersData.SLOTS + 1):
		if not PlayersData.slot_exists(i):
			n = i
			break
	a.call("_ask_new", n)
	await get_tree().process_frame
	a.call("_say_modal", "ACC_NAME_TAKEN")
	var e: Variant = a.get("_name_edit")
	if e is LineEdit:
		(e as LineEdit).text = "tom"
