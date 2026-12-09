extends Node

## 宣传截图用的**演示存档**（用户令 2026-09-12「更新双语宣传为正式版本 并且将图片也更新/添加」）
##
##     APPDATA=%APPDATA%/niulai_probe/_promo  Godot --path . --headless res://art/script/promo/_seed_promo.tscn
##
## 为什么要有：上一版宣传图（2026-09-09）的账号页拍的是**玩家自己的真存档**
## （`Anonymous NIGHT 6 FUNDS 661 BOSS`、`Tom NIGHT 1`），README 里专门提醒过。
## 这一版全部在一个换过 APPDATA 的目录里拍，存档是这里现摆的四个演示号。
##
## **路径里没有 `/niulai_probe/` 就拒绝跑** —— 那就是玩家的真存档目录
## （memory/probe-deleted-user-save）。
##
##     1 号  Alex   第 8 夜 · 老板 · 全套升级 · 六份证据 · 两个结局   <- 当前号，大部分截图用它
##     2 号  Mia    第 3 夜 · 实习生
##     3 号  Leo    第 6 夜 · 正式员工 · 炸过楼 -> 服刑中
##     4 号  Sam    第 1 夜
##     5 号  空

const GUARD := "/niulai_probe/"

const SEEDS := [
	[1, "Alex", {"night": 8, "rank": 3, "money": 4210, "cam_lv": 4, "torch_lv": 3, "power_lv": 3,
		"echo_lv": 2, "battery": 3, "papa": true, "agent": true, "exam_passed": true,
		"evid_tax": true, "evid_bribe": true, "evid_log": true, "evid_will": true,
		"evid_weight": true, "evid_labor": true, "endings": ["boss", "opinion"]}],
	[2, "Mia", {"night": 3, "rank": 0, "money": 380}],
	[3, "Leo", {"night": 6, "rank": 1, "money": 0, "endings": ["boom"], "jailed": true}],
	[4, "Sam", {"night": 1, "rank": 0, "money": 0}],
]


func _ready() -> void:
	var dir := OS.get_user_data_dir().replace("\\", "/")
	if not dir.contains(GUARD):
		printerr("[seed] 拒绝跑：user 目录 %s 不在 %s 里 —— 那是玩家的真存档" % [dir, GUARD])
		get_tree().quit(2)
		return
	for n in range(1, PlayersData.SLOTS + 1):
		if PlayersData.slot_exists(n):
			PlayersData.delete_slot(n)
	for s: Array in SEEDS:
		var n: int = s[0]
		if not PlayersData.create_slot(n, String(s[1])):
			printerr("[seed] %d 号建不出来" % n)
			get_tree().quit(1)
			return
		var d: Dictionary = s[2]
		for k in d.keys():
			PlayersData.data[k] = d[k]
		PlayersData.save_data()
		# 1 号那几封工资信：邮箱里不能是空的
		if n == 1:
			for night in [5, 6, 7]:
				PlayersData.post_mail("wage", night, 300 + night * 20)
	PlayersData.use_slot(1)
	for info: Dictionary in PlayersData.slot_list():
		print("[seed] %d  %s  night %d  money %d  rank %d  endings %s  jailed %s" % [
			int(info["slot"]), info["name"], int(info["night"]), int(info["money"]),
			int(info["rank"]), info["endings"], info["jailed"]])
	print("[seed] user 目录 ", dir)
	get_tree().quit(0)
