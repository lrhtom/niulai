extends Object

## 结算页那一声 —— **进到那一屏之后**才响（用户令 2026-09-12「这几个都是转到场景后播放」）
##
## 用户令 2026-09-12（分三次给的）：
##
##     「freesound_community-goodresult-82807.mp3 值班成功使用这个」
##     「兼职成功也使用这个」
##     「如果是兼职/值班失败 使用我们已经有的音效 thud.wav」
##
## 四屏共用这一处，成 / 败各一条：
##
##     值班成功  you_win_demo.tscn   （撑到 06:00）      OK   good_result.mp3
##     兼职成功  shift_win.tscn                          OK   good_result.mp3
##     值班失败  game_over.tscn      （被摸到那一屏）    BAD  thud.wav
##     兼职失败  shift_fail.tscn / shift_over.tscn       BAD  thud.wav
##
## `shift_over` 是"还没打卡就被摸到了"，也算这一班没干成，所以跟 fail 同一声。
##
## ## 播放器挂在**那一屏自己**身上，不挂 Global
##
## 玩家随时可能一点就走（结算页点哪儿都回去）。挂场景上 = 走的时候声音跟着停，
## 不会把一段欢快的号角带进主菜单。要"走了也放完"的话才该走 `Global.play_oneshot()`
## （牛来 OS 关机那一声就是那么放的，理由见 os_desktop._shutdown）。
##
## ## 音量
##
## 两条原件峰值都在 -1 dBFS 上下，按全作那条 -13 dBFS 的线各压 12 dB
## （art/script/quiet_sfx.py；那个文件已登记在那边的 PLAY_DB 里）。
## thud.wav 在 `audio/ending/`（那个目录不参与压制），所以只在这儿给音量。

## **文件名就是用户放进来时的那个**（他自己拷进 `audio/ui/` 的，2026-09-12 07:55）——
## 不改名：改了名 SOURCES.md 那张「原件 -> 成品」表就得两头对，而这条原件和成品本来是同一个文件。
## 同 `ui/lesiakower-minimalist-button-hover-sound-effect-399749.mp3` 那条的处理
const S_OK := preload("res://audio/ui/freesound_community-goodresult-82807.mp3")
const S_BAD := preload("res://audio/ending/thud.wav")
const DB_OK := -12.0
const DB_BAD := -12.0


## 在 `root` 底下挂一个播放器、当场放。返回那个播放器（探针要读它）。
static func play(root: Node, ok: bool) -> AudioStreamPlayer:
	if root == null:
		return null
	var p := AudioStreamPlayer.new()
	p.name = "result_sfx"
	p.stream = S_OK if ok else S_BAD
	p.volume_db = DB_OK if ok else DB_BAD
	root.add_child(p)
	p.play()
	return p
