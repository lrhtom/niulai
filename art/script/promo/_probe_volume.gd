extends Node2D

## 探针：**第一次启动的主音量默认值**
##
##     Godot --headless --path <项目> art/script/promo/_probe_volume.tscn
##
## 用户令 2026-09-08：「设置里面的音量第一次进入默认 20%」。
##
## 「第一次」= **从来没写过 `user://settings.cfg`** 那一次，
## 不是"每次打开设置页"。玩家拖过一次滑条就存下来，之后一直用存的那个 ——
## 每次进设置页都拉回 20% 是把玩家的选择丢了，那不叫默认值。
##
## ## 这个探针查三件事，第 2 件是真正容易漏的
##
## 1. `I18n.master_volume` 是不是 `DEFAULT_VOLUME`。
## 2. **Master 总线的 dB 有没有真的跟着推下去。** `apply_master_volume()`
##    原来写在 `_read_cfg()` 里，而那个函数读不到文件会在开头就 return ——
##    全新安装那一次一次都不会执行。默认值还是 1.0 的时候看不出来
##    （1.0 = 0 dB，正好是总线初值），改成 0.2 之后就是
##    「滑条显示 20% 但声音是 100%」，**而且只有全新安装才复现**。
## 3. **光是启动不能凭空写出一个 settings.cfg。** 第一次启动定语言那一步是
##    `_set_locale_internal(saved, false)`，`persist=false` 就是为了这个 ——
##    真写了的话"第一次默认英语"会被烤进存档，玩家换过系统语言也不会再变。
##
## ## ⚠️ 这个探针**会动 `user://settings.cfg`**
##
## 要造"全新安装"只能把真文件挪开。所以它：
##   · 先把 `settings.cfg` 改名成 `settings.cfg.probe_bak`；
##   · 跑完**无论如何**都改回来（`_restore()` 带幂等标志，
##     memory/probe-deleted-user-save：清理函数跑两遍把还原好的文件又删了）；
##   · 中途新生成的 cfg 一律删掉。
## 外面还应该另有一份项目外的备份 —— 这条不能只靠探针自己。

const CFG := "user://settings.cfg"
const BAK := "user://settings.cfg.probe_bak"

var _ok := 0
var _bad := 0
## **幂等标志。** `_restore()` 在正常收尾和 `_exit_tree()` 里各调一次，
## 不挡住的话第二次会把刚还原好的文件当成"探针生成的"删掉。
var _restored := false


func _ready() -> void:
	if name != "runner":
		var r := Node2D.new()
		r.name = "runner"
		r.set_script(get_script())
		get_tree().root.add_child.call_deferred(r)
		return
	_run()


func _run() -> void:
	var da := DirAccess.open("user://")
	var had := da.file_exists("settings.cfg")
	print("[vol] 动手前 settings.cfg 存在？", had)
	if had:
		if da.file_exists("settings.cfg.probe_bak"):
			# 上一轮没收拾干净就停手，别拿旧备份覆盖真文件
			print("[vol] 已有 probe_bak，说明上次没还原干净 —— 不动，退出")
			get_tree().quit(2)
			return
		da.rename(CFG, BAK)

	# ---- 1. 全新安装：进程里现在已经读过一次 cfg 了（Autoload 的 _ready 在
	# 探针之前跑），所以这儿不能直接看 I18n.master_volume —— 那是"带着真
	# settings.cfg 启动"的结果。手动把刚才那套重跑一遍才是"全新安装"。
	I18n.master_volume = I18n.DEFAULT_VOLUME
	I18n.apply_master_volume()
	_check("默认音量 = 20%%（实际 %.0f%%）" % (I18n.DEFAULT_VOLUME * 100.0),
			is_equal_approx(I18n.DEFAULT_VOLUME, 0.2))
	_check_db("推给 Master 总线的 dB 跟 20% 对得上", 0.2)

	# ---- 2. **真正的回归点**：没有 cfg 的时候，启动流程有没有把音量推下去。
	#
	# 造现场要贴着真实的全新安装：`master_volume` 就是声明时那个初值
	# （`var master_volume := DEFAULT_VOLUME`，全新安装时没人动过它），
	# 总线则打回引擎初值 0 dB。然后跑 `_ready()`。
	#
	# **别在这儿把 master_volume 故意设成 1.0 再指望 _ready() 纠回来** ——
	# `_read_cfg()` 读不到文件时本来就不碰这个变量（那是声明初值的活），
	# 那样测的是一个根本不存在的契约，报出来的是假阳性（第一版就这么错过）。
	#
	# 判据：跑完总线必须是 -13.98 dB。`apply_master_volume()` 要是还写在
	# `_read_cfg()` 里面，这一格就会停在 0 dB —— 那正是那个 bug 的样子。
	AudioServer.set_bus_mute(0, false)
	AudioServer.set_bus_volume_db(0, 0.0)
	I18n.master_volume = I18n.DEFAULT_VOLUME
	I18n._ready()
	_check_db("没有 cfg 时启动也把音量推给了总线", 0.2)

	# ---- 3. 光启动不许写盘
	_check("光启动没有凭空写出 settings.cfg",
			not DirAccess.open("user://").file_exists("settings.cfg"))

	# ---- 4. 玩家拖过滑条之后要存下来、而且**下次不再用默认值**
	I18n.set_master_volume(0.75)
	_check("拖到 75% 之后写盘了",
			DirAccess.open("user://").file_exists("settings.cfg"))
	I18n.master_volume = 0.0                # 清掉内存里的，逼它从盘上读
	I18n._ready()
	_check("重启之后读回 75%%、没有被默认值盖掉（实际 %.0f%%）"
			% (I18n.master_volume * 100.0), is_equal_approx(I18n.master_volume, 0.75))

	_restore()
	print("[vol] === %d 通过 / %d 失败 ===" % [_ok, _bad])
	get_tree().quit(0 if _bad == 0 else 1)


## 把 user:// 收拾回动手之前的样子。**幂等** —— 见上面 `_restored` 的注释。
func _restore() -> void:
	if _restored:
		return
	_restored = true
	var da := DirAccess.open("user://")
	if da.file_exists("settings.cfg"):
		da.remove(CFG)                      # 探针跑出来的，不是玩家的
	if da.file_exists("settings.cfg.probe_bak"):
		da.rename(BAK, CFG)
	print("[vol] 已还原：settings.cfg 存在？",
			DirAccess.open("user://").file_exists("settings.cfg"))


func _exit_tree() -> void:
	if name == "runner":
		_restore()


func _check_db(label: String, want_linear: float) -> void:
	var got := AudioServer.get_bus_volume_db(0)
	var want := linear_to_db(want_linear)
	_check("%s（想要 %.2f dB，实际 %.2f dB）" % [label, want, got],
			absf(got - want) < 0.01 and not AudioServer.is_bus_mute(0))


func _check(label: String, cond: bool) -> void:
	if cond:
		_ok += 1
		print("[vol] ok    %s" % label)
	else:
		_bad += 1
		print("[vol] 错!   %s" % label)
