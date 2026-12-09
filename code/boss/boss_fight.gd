extends Node2D

## agent 牛来 boss 战 —— `floor_scene/boss/agent_boss.tscn` 的根。**规则全在这一个文件里**，
## 值班室（boss_office）/ 监控（boss_monitor）/ 抬头显示（boss_hud）只画和转达点击。
##
## 用户令 2026-09-11（原话，一句一条；旁边写的是本文件里落在哪）：
##
##     「boss战就是夺舍与精神分裂」                       六个人格轮着当家 -> switch_persona()
##     「每一个小时地图都不一样」                         （2026-09-11 晚改：换图不再卡整点，见下面「切换场景和哪个点没关系」）
##     「5:00的时候直接全部地图融合在一起变成一个6合1大地图」 -> fuse()（2026-09-11 深夜改成下面「5点之间每10秒」那条）
##     「每秒可以查看的监控按钮也不一样」                 （2026-09-11 被下面「摄像头…永久碰坏」那条换掉了）
##     「有些玩偶是需要控制其他玩偶来挡 有些是用门来防御」 Kind.DOOR / Kind.MID -> _knock()
##     「游戏失败会直接跳转一个命名输出并且闪烁 说明我没玩够的字样」 -> _fail() -> boss_fail.tscn
##     「保安室是扭曲的代码空间 并且有2个门和中间一个空走廊」 -> boss_office.gd
##     「玩家可以在监控里面点击玩具(必须翻到玩具所在页面)去按照最短路线进攻boss
##       或者走到其他房间(地图也会显示玩具路径)」          cmd_attack() / cmd_move()，路在 toy.path
##     「进攻的时候时间会流失」                           每只正在打的玩偶让钟每秒走 ATTACK_TIME 秒
##     「只要不打boss 时间就不会动」                       _clock()：钟自己不走了，**只有打 boss 的时候才走**（_attack_tick）
##     「全部提示都删掉即可 其他不动」                     不再有任何弹出提示（换人格 / 到门口 / 入侵到手 / 被策反 / 断电……）
##     「agent血量就是上面的时间 也就是6:00的时候agent就会被抑制住」 没有单独的血条，钟就是血量：hp_frac() = 离 06:00 还剩几成
##     「如果进攻的时候 boss切换地图 或者被boss反控 会刷新状态」 switch_persona()/_turn() 清 path/expo
##     「监控有一个准星 平时跟着鼠标 如果监控里面有玩具 就直接高速移动到玩具身上
##       然后显示hack按钮(这个玩具必须是没有被玩具控制的才可以hack)」 boss_monitor；hack_start()
##     「玩具攻击boss一段时间一定会被策反」               expo >= TURN_AFTER -> _turn()
##     「并且场上一定有一个玩具没有被策反」               _can_turn()：最后一只自由的不许转
##     「boss一段时间也可以策反玩具」                     （2026-09-11 夜改成下面「代码控制」那条）
##     「玩具堵玩具门/或者中间被玩具部署玩具防御一定会变成中立 中立就是直接不动」 cmd_deploy() -> Side.NEUTRAL + Task.BLOCK
##     「变化场景频率是每1逐步到5点每半分钟一次」         （被下面「切换场景和哪个点没关系」那条换掉了）
##     「入侵时间0.5秒即可并且玩家部署的玩具走动时间为1秒一个房间」 HACK_SEC = 0.5；PLAYER_STEP（后改 0.5，见下一条）
##     「玩具指挥移动时间改为0.5秒」                         PLAYER_STEP = 0.5：你指挥的玩偶 0.5 秒走一间
##     「如果玩具被hack 那么会瞬移到除了左右门和走廊的地方」 _warp_target()：随机一间屋（口子不算）
##     「如果是玩家控制 不会瞬移」                           _hack_tick()：你入侵到手的留在原地；瞬移的只剩 agent 黑掉的墙
##     「如果是中立 入侵不需要时间」                         hack_start()：休眠（中立）的一按就到手；agent 的照旧 HACK_SEC
##     「玩家入侵成功使用btn_confirm.ogg音效」               _hack_done()：到手那一下响 S_HACK_OK
##     「agent_break截出一段用来当玩家突破代码封印的音效
##       并且代码封印显示和破除的音效也找找」                 封上 S_SEAL_ON / 每按一下 S_SEAL_HIT / 挣开 S_SEAL_OFF
##     「并且玩家对玩偶的操作按钮点击播放这个os_click.mp3」
##     「玩家对玩偶的操作按钮点击播放改为wire_link.mp3」       boss_monitor._on_cmd()：五颗指挥键按下去响 wire_link
##     「并且里面的云雀探测可以使用s键」「在按钮上面说明」    boss_monitor._unhandled_input()：举着平板按 S = 放云雀；键上写 [S]
##     「如果boss正在被攻击会颤抖」                           boss_monitor：核心那张乱码牛来挨打时乱抖（在打的越多抖得越狠）
##     「打过boss后 解锁舆论结局 …」「打过boss后在新场景播放一段数码世界爆炸+崩塌画面然后在淡入淡出转舆论结局」
##                                                        leave() -> WIN_SCENE（ending/opinion.tscn，code/ending/opinion_end.gd）
##     「房间的图是完全随机生成 并且有10-12个房间」       boss_world.generate()，每局开打时现生成
##     「房间数量扩大到16-20」「并且长和宽至少有3」          boss_world：5x5 格上长 16~20 间，横竖都至少跨 3 格；屋图渲到 120 张
##     「到最后5点的房间布局是全部楼层的融合 数量是全部房间的总和」 （同上，被下一条换掉）
##     「设定玩家无法在boss所在地控制玩偶」                 _hackable()：站在核心那间的玩偶抢不过来（入侵键都不出）
##     「修复只要高频点击空格会导致无法进攻的bug」           cmd_attack / cmd_move / cmd_deploy：同一条命令再下一遍什么都不做
##     「改为5点之间每10秒变化50-55房间的地图 而不是全部合体 并且不显示p几字样」「p几字样一直都不显示」
##                                                        fuse()：5 点整换上一张 50~55 间的大图（boss_world.BIG），
##                                                        之后每 BIG_EVERY（10）秒整张重长一张 -> _enter_big()；
##                                                        地图上的 P1..P6 / P1-6 字样全删（boss_monitor）
##     「堵门堵久了也会被hack」「走廊堵久也一样」          _hold_tick()：三个口子上的中立墙站满 hold_sec() 秒
##                                                        就被 agent 黑掉 -> 归 agent + 瞬移到随机一间屋
##     「如果当前监控被封显示no single」                   boss_monitor：正翻着的那台没信号 = 雪花正中一块大字 NO SIGNAL
##     「agent会在20-30秒 18-28秒... 直到5点 10-20秒 的时候会使用数码屏蔽直接封玩家视角
##       需要点击空格5次解开 并且有进度条和提示」          _shield_tick() / shield_tap()；整屏那块画在 boss_shield.gd
##     「无信号是直接整个画面黑了+无信号」                 boss_monitor：坏掉的那台整个画面黑掉 + 正中「无信号」
##     「摄像头碰坏改为直接永久碰坏 玩家可以点击修复按钮
##       并且10 9 8 7 6 5*rand(1,2)秒0-5d点速度碰坏 修复是瞬间修复」 _break_tick() / repair()：坏了一直坏着，点「修复」当场好
##     「入侵的时候切换监控也可以继续入侵」                 _hack_tick()：hack 不用一直盯着那一台
##     「玩家想看到全部玩家位置要开云雀回声系统」           echo_ping()：平时地图上只看得到你派出去的，放一发云雀全部位置亮一下
##     「并且取消云雀冷却 可以直接播放」
##     「取消云雀冷却指的是云雀播放完后没有冷却 播放的时候有」
##     「那就一共冷却时间是1秒」                             ECHO_CD = 1：放完 1 秒就能再放（那会儿上一发还亮着）
##     「并且boss所在位置直接不显示玩偶操作按钮」             boss_monitor._sync_panel()：翻在核心那间时，脚下那五颗指挥键不出
##     「人格几的显示可以删掉了」                           boss_hud：右上那行「人格 N / 六合一」删了
##     「中间也不显示」（接「左右门不会显示玩具」）           boss_office：走廊也不画玩偶，底下那行状态和墙的倒计时条也删了
##     「监控里面 不需要显示agent血量」                       boss_monitor：核心头顶那条删了（抬头钟底下那条还在）
##     「并且随机控制逻辑改为每10秒钟有 百分之25 28 32 35 38 40的房间使用一次代码控制 然后这里面房间的玩具会被策反
##       并且一定有走廊 左右门的 玩具随机房间不包括走廊 和左右门 并且会有房间红起来代表即将感染」
##       （问过「一定有走廊 左右门的」是什么意思，用户答：「ai会在中间门口 和左右门口的地方一定会被感染」）
##                                                        _infect_tick()：每 INFECT_EVERY 秒挑 infect_frac() 成的屋（口子不在里面挑），
##                                                        提前 INFECT_WARN 秒红起来；到点那几间屋里的玩偶全部策反，
##                                                        **走廊 / 左门 / 右门三个口子每一波必定一起感染**（口子上的墙被黑掉、瞬移进屋）
##     「入侵的时候agent所在房间也必定会被入侵」               _pick_infect() / _core_in_wave()：每一波必定带上核心那间
##     「有东西靠近不会有提示」                               _arrive_approach()：agent 的玩偶走到口子上不再"咔哒"一声
##     「并且boss的hp提升一倍」                               HP_MUL = 2：血量 = 离 06:00 的时间，一个钟头 60 -> 120 秒
##     「看监控不消耗电 并且将电力和电力使用数据放监控里面」「只有这个场景的看监控不耗电」
##                                                        usage() 不再算监控（正片的监控照旧耗电）；电 / 用电挪进平板
##     「数码入侵改为随着时间需要1 1 2 3 4 5次解锁」           SHIELD_TAPS[点]：封上那一刻按钟点定要按几下
##     「切换场景和哪个点没关系 比如0点就是每30-40秒切换 然后28-38 26-36 24-34 22-32 20-30
##       并且切换会直接重置玩具被玩家控制状态」「只是速度有关」
##                                                        _switch_tick()：只按计时器换，钟点只管快慢（switch_range）；
##                                                        换的那一下你手里的玩偶全部脱手 -> _release_player_toys()
##
## ## 我定的、**等用户拍板**的几条（2026-09-11，都标了 [假设]）
##
##   （原来这里有一条假设"时间会流失 = agent 另有一条血，打光 = 赢"，2026-09-11 用户令改成：
##    血量就是钟，06:00 抑制住 = 赢；进攻 = 让钟走得更快。单独的 boss_hp 删了。）
##   [假设] 一只进攻的玩偶让钟每秒走 5 秒（`ATTACK_TIME`）：钟自己不走（用户令），一只打着 5 倍速，两只 10 倍速。
##          血量 = 6 个钟头 x 120 秒 = 720 秒 -> 一只一直打要打 144 秒。
##   [假设] 值班室有一条**电力**（同正片）：底耗 1 格、每扇关着的门 2 格（看监控不耗电是用户令）。电耗光 = 门全开、
##          监控灭、不能 hack。没有电这条的话两扇门永远关着，走门那三只就白做了。
##   [假设] "没有被玩具控制的才可以 hack" 读作"**不是你控制的**才能 hack"（休眠的 / agent 的都行）。
##   06:00 = agent 被抑制住 = 赢（用户令）。赢了那块牌子亮 2.5 秒自己进舆论结局，点一下提前进 [假设]。
##   [假设] 开局三只归 agent（牛来 / 豹拉 / 狼），三只休眠（牛来妈 / 蛇 / 牛来爸）。
##   [假设] 5 点那张大图每 10 秒重长一张 = **一次切换**（用户令「切换会直接重置玩具被玩家控制状态」照用）：
##          你手里的全部脱手、玩偶按同一间号搬进新图、路清空、核心搬到新图离出口最远那间；5 点整换上大图那一下也算一次。
##          新图的摄像头是新的：上一张大图上坏掉的机位不带过来（人格图上坏的照旧一直坏着）。
##   [假设] "重置玩具被玩家控制状态" = 你手里的（听你命令的）全部变回**休眠**：中立、原地不动、可以再 hack —— 不是归 agent。
##          你派去堵口子的墙本来就是中立，不算"你手里的"，不动。换图的间隔在开局和每换一次的那一刻按当时的钟点摇。
##   [假设] 口子上的墙站多久被黑：0 点 30 秒 -> 5 点 15 秒（`HOLD_SLOW / HOLD_FAST`）。被黑掉的那只直接开始找口子。
##   "被 hack 就瞬移"现在只剩 agent 黑掉的墙（站久了 / 代码控制扫到口子）；你入侵到手的**不瞬移**（用户令「如果是玩家控制
##   不会瞬移」）。agent 的"策反"（进攻打久了 / 代码控制扫到屋里）原地转过去、不瞬移。瞬移的落点不会是它原来那间。
##   [假设] 数码屏蔽隔多久：开局、以及每次解开的那一刻，按**当时的钟点**摇一个数（0 点 20..30 秒，每过一个钟头
##          两头各少 2 秒，5 点 10..20 秒）；封着的时候不计时。封着的时候世界照走（钟、玩偶、agent 都不停），
##          正在进行的 hack 不断（hack 不用盯着），但起不了新的。按住空格不放只算一下，要一下一下按。
##   [假设] 摄像头坏：隔多久 = 当时钟点那一档（0..5 点 10/9/8/7/6/5 秒）x rand(1,2)，开局和每坏一台之后按当时的钟点重摇；
##          坏的是**现在活着的图里、还好着的、不是核心那间**的一台（核心那间不坏，沿用原来"没信号"那条的规矩）；
##          坏了就一直坏着，换人格不会自己好（5 点大图每次重长是新图、新摄像头，那几台不带过去）。「修复」键在那一台的画面上（翻过去才点得到），
##          所以地图上坏掉的机位按钮照样点得动。
##   [假设] 云雀照 4F 那台：亮 2.6 秒淡掉、不耗电、平板举着才放得了（键在平板上）；**冷却一共 1 秒**（用户令）；亮的是**放出去那一刻**的
##          位置（快照、不跟着走 —— 4F 那条注释：淡出表示"这是几秒钟之前的位置"）。平时地图上一直看得到的只有
##          你派出去的：听你命令的（你的）和你派去堵口子的（中立墙）；agent 的、休眠的（包括来门口敲门的）都要放云雀才看得到。
##   [假设] hack 开始之后：翻到别的机位、那一台坏了、被数码屏蔽封住都不断；放下监控才断。
##   [假设] 代码控制：几间 = 现在活着的屋数 x 那一档（四舍五入、至少 1 间），5 点后按大图那 50~55 间算；核心那间必定在里面（用户令），
##          **算在那几成里**（不是另外加一间）。预警中核心换了地方（换图 / 大图重长），新的那间补进红的里面。
##          提前 3 秒红（地图上那几格 + 翻到那一间整个画面泛红）；这 3 秒里换图，红的跟着玩偶按同一间号搬过去。
##          屋里会被策反的 = 你的 + 休眠的；「场上一定有一个玩具没有被策反」照旧，最后一只自由的不转。第一波在开局 10 秒。
##   [假设] 口子被感染 = 站在那儿的中立墙归 agent、瞬移进一间屋（跟「堵门堵久了也会被hack」同一个落法，
##          也同「如果玩具被hack 那么会瞬移到除了左右门和走廊的地方」）；来敲门的本来就是 agent 的，不管。
##          预警时地图上三个口子也一起红。
##   [假设] 血量翻倍做成**一个钟头的长度翻倍**（60 -> 120 秒）：自己走到 06:00 要两倍时间，玩偶打它也要打两倍久
##          （每只照旧让钟每秒多走 ATTACK_TIME 秒）。钟点决定的那些快慢（换图 / 屏蔽 / 坏机位 / 代码控制）按钟点算，所以每档都拉长一倍。
##   [假设] 数码屏蔽要按几下，在**封上那一刻**按当时的钟点定，封着的时候跨了整点也不变。
##
## ## 状态都在这儿，界面只读
##
## `toys[i]` 是一只玩偶的全部状态（见 `_mk_toy`）。界面每帧读它，命令走 `cmd_*` / `hack_start()`。
## **不写盘**：这一屏不碰存档，能反复进。

const W := preload("res://code/boss/boss_world.gd")
const OFFICE := preload("res://code/boss/boss_office.gd")
const SHIELD := preload("res://code/boss/boss_shield.gd")
const MONITOR := preload("res://code/boss/boss_monitor.gd")
const HUD := preload("res://code/boss/boss_hud.gd")
const FAIL := preload("res://code/boss/boss_fail.gd")
const SCENE_FADE := preload("res://code/scene_fade.gd")

const FAIL_SCENE := "res://floor_scene/boss/boss_fail.tscn"
## 撑到 06:00 之后去哪：舆论结局（用户令 2026-09-11「打过boss后 解锁舆论结局」
## 「打过boss后在新场景播放一段数码世界爆炸+崩塌画面然后在淡入淡出转舆论结局」）。原来是回 B2
const WIN_SCENE := "res://ending/opinion.tscn"

enum Side { BOSS, PLAYER, NEUTRAL }
## HUNT/KNOCK/RETREAT 是 agent 那边的；ATTACK/MOVE/DEPLOY 是你下的令；BLOCK 是站在口子上的中立墙
## **界面（boss_monitor / boss_office / boss_hud）按数字比这两个 enum**（Side 0/1/2，Task.ATTACK = 4）——
## 它们拿的是 `fight: Node`，够不着这里的名字。改顺序要一起改。
enum Task { IDLE, HUNT, KNOCK, RETREAT, ATTACK, MOVE, DEPLOY, BLOCK }

signal persona_switched(shard: int, fused: bool)
signal hour_changed(hour: int)
signal toy_turned(i: int)
signal game_over(kind: String)
signal shield_changed(on: bool)

## ---- 钟：一小时多少秒，跟正片一个数（`Global.HOUR_SECONDS_DEFAULT`），`_ready` 里取
var hour_sec := 60.0
## boss 的血量翻倍（用户令「并且boss的hp提升一倍」）：血量 = 离 06:00 的时间，所以一个钟头的长度 x HP_MUL [假设]
const HP_MUL := 2.0
const HOUR_MAX := 6
## 05:00 换上那张 50~55 间的大图（名字还叫 fuse / fused —— 原来是六张合体，用户改了，界面和探针都按这个名字读）
const FUSE_HOUR := 5

## ---- 换图（用户令「切换场景和哪个点没关系 比如0点就是每30-40秒切换 然后28-38 26-36 24-34 22-32 20-30」
## 「只是速度有关」）：**不卡整点**，只按计时器换；第 h 点隔 SWITCH_LO..SWITCH_HI 秒，
## 每过一个钟头两头各少 SWITCH_DROP -> 4 点 22..32。
## **5 点那一档固定 BIG_EVERY 秒**（用户令 2026-09-11 深夜「改为5点之间每10秒变化50-55房间的地图」）：
## 换的是那张大图自己（整张重长），不是换人格
const SWITCH_LO := 30.0
const SWITCH_HI := 40.0
const SWITCH_DROP := 2.0
const BIG_EVERY := 10.0
## 切人格那一下整屏闪多久（着色器 flash 的衰减）
const FLASH_TAU := 0.18

## ---- 摄像头坏（用户令「摄像头碰坏改为直接永久碰坏 … 并且10 9 8 7 6 5*rand(1,2)秒0-5d点速度碰坏」）：
## 第 h 点隔 BREAK_BASE[h] x rand(1, 2) 秒坏一台
const BREAK_BASE: Array[float] = [10.0, 9.0, 8.0, 7.0, 6.0, 5.0]

## ---- 云雀回声（用户令「玩家想看到全部玩家位置要开云雀回声系统」）：亮多久照 4F 那台 [假设]。
## 冷却**一共 1 秒**（用户令 2026-09-12：先说「取消云雀冷却 可以直接播放」，再澄清「播放的时候有」，
## 最后定「那就一共冷却时间是1秒」）—— 4F 那台是亮 2.6 秒之后再等 3 秒；这一屏放完 1 秒就能再放，
## 那会儿上一发还亮着（亮和冷却是两回事）。
const ECHO_CD := 1.0
const ECHO_SHOW := 2.6

## ---- 电 [假设]：抄正片 power_lv 1 那档 —— 1 格用电撑 600 秒
const POWER_UNIT := 100.0 / 600.0
const USAGE_BASE := 1
const USAGE_DOOR := 2

## ---- **agent 那边**的玩偶走一步多久：0 点 6 秒 -> 5 点 2.4 秒（再乘每只自己的 spd）
const STEP_SLOW := 6.0
const STEP_FAST := 2.4
## ---- **你手下**的玩偶走一步多久：固定 0.5 秒一间（用户令 2026-09-11「玩家部署的玩具走动时间为1秒一个房间」，
## 深夜改「玩具指挥移动时间改为0.5秒」）。
## 不跟小时走、不乘每只的 spd —— 进攻 / 移动 / 去堵口子三种命令都是这个速度。
const PLAYER_STEP := 0.5
## 到口子之后给你几秒反应：0 点 4 秒 -> 5 点 2 秒；断电了只有 0.6 秒
const GRACE_SLOW := 4.0
const GRACE_FAST := 2.0
const GRACE_BLACKOUT := 0.6
## 被门 / 墙挡着敲几秒就退；退回去之后蒙几秒再来
const REPEL_SEC := 3.0
const RETREAT_STUN := 5.0

## ---- hack agent 的玩偶要多久（用户令 2026-09-11「入侵时间0.5秒即可」，第一版是 1.6 秒）。
## 休眠（中立）的**不要时间**，一按就到手（用户令「如果是中立 入侵不需要时间」）
const HACK_SEC := 0.5
## ---- 进攻：每只每秒打掉 agent 多少"时间"；打多久必被策反
## 用户令「进攻的时候时间会流失」+「agent血量就是上面的时间」+「只要不打boss 时间就不会动」：
## 钟自己不走，每只正在打的玩偶让钟每秒走几秒 [假设]
const ATTACK_TIME := 5.0
const TURN_AFTER := 10.0
## agent 自己多久策反一只：0 点 32 秒 -> 5 点 14 秒
## ---- 代码控制（用户令「随机控制逻辑改为每10秒钟有 百分之25 28 32 35 38 40的房间使用一次代码控制 然后这里面房间的玩具
## 会被策反」「会有房间红起来代表即将感染」）：每 INFECT_EVERY 秒一波，第 h 点挑 INFECT_FRAC[h] 的屋，提前 INFECT_WARN 秒红 [假设]
const INFECT_EVERY := 10.0
const INFECT_FRAC: Array[float] = [0.25, 0.28, 0.32, 0.35, 0.38, 0.40]
const INFECT_WARN := 3.0
## 感染那一下，那几格红着闪多久（地图上）
const INFECT_FLASH := 0.8
## 开局前几只归 agent [假设]
const START_BOSS := 3
## 口子上的中立墙站多久会被 agent 黑掉 [假设]：0 点 30 秒 -> 5 点 15 秒（用户令「堵门堵久了也会被hack」「走廊堵久也一样」）
const HOLD_SLOW := 30.0
const HOLD_FAST := 15.0
## agent 黑掉的墙瞬移之后，地图上那一格闪多久（给你找它用）
const WARP_PING := 2.5
## 开局 agent 那几只先蒙这么多秒再动 [假设]：豹拉 / 狼的出厂屋就是出口屋，不蒙的话开局 5 秒就到门口、
## 9 秒就输，玩家还没看清界面。读作"agent 在开机"。
const OPENING_HOLD := 12.0
## 数码屏蔽（用户令「agent会在20-30秒 18-28秒... 直到5点 10-20秒 的时候会使用数码屏蔽直接封玩家视角
## 需要点击空格5次解开」）：0 点隔 SHIELD_LO..SHIELD_HI 秒一次，每过一个钟头两头各少 SHIELD_DROP -> 5 点 10..20
const SHIELD_LO := 20.0
const SHIELD_HI := 30.0
const SHIELD_DROP := 2.0
## 按几下空格解开：0..5 点 1/1/2/3/4/5 下（用户令 2026-09-11 夜「数码入侵改为随着时间需要1 1 2 3 4 5次解锁」，原来固定 5 下）
const SHIELD_TAPS: Array[int] = [1, 1, 2, 3, 4, 5]

## 三段音（全是库里现成的）
const S_SWITCH := preload("res://audio/sfx/cam_switch_alt.ogg")
const S_DOOR := preload("res://audio/sfx/door_close.mp3")
const S_BREAK := preload("res://audio/ending/agent_break.mp3")
const S_POWER_OUT := preload("res://audio/sfx/power_out.ogg")
## 回声探测那一声：全作的回声探测共用这一个（audio/SOURCES.md）
const S_ECHO := preload("res://audio/sfx/echo_ping.mp3")
## 入侵到手那一声（用户令 2026-09-12「玩家入侵成功使用btn_confirm.ogg音效」）。原件已经压到 -13，原样播
const S_HACK_OK := preload("res://audio/ui/btn_confirm.ogg")
## ---- 代码封印（数码屏蔽）那三声（用户令 2026-09-12）
## 封上：一记电流击穿（4F 电击那条，库里现成的）
const S_SEAL_ON := preload("res://audio/sfx/shock_zap.mp3")
## 每按一下空格砸一下：**从 agent_break 里截的那 0.22 秒**（`art/script/gen_seal_sfx.py`，用户令「agent_break截出一段」）
const S_SEAL_HIT := preload("res://audio/sfx/seal_crack.mp3")
## 挣开了：系统重新起来那一声（牛来 OS 开机那条）—— 视角回来了 [假设，库里挑的]
const S_SEAL_OFF := preload("res://audio/ui/os_start.mp3")

## 开场：整屏突然一下白 + 一声雷，白再淡掉（用户令 2026-09-11「b2_void 播放完后 2 秒后跳到
## agent_boss 并且 agent_boss 开场是突然白一下伴随雷声 然后白色去掉淡出」）。
## 原来是 SCENE_FADE 从黑里淡出来那一秒，整个换掉了。见 `_flash_in()`。
##
## 雷是合成的（`art/script/gen_ending_sfx.py thunder`），峰值 -1 dBFS；放 -2 dB，
## 跟 B2 黑屏里刚响过的碎裂声（agent_break 峰值 -2、那边放 -1 dB）一个响度。
const S_THUNDER := preload("res://audio/ending/thunder.wav")
const THUNDER_DB := -2.0
const OPEN_WHITE := Color(1.0, 1.0, 1.0)
## 满白停多久（秒）。**只白一下**（用户原话「突然白一下」），不做闪电那种连闪
const OPEN_HOLD := 0.12
## 然后多久淡没（秒）。先快后慢（CUBIC / EASE_OUT）：像闪光的余辉，
## 80% 的时候已经只剩 1% 了，尾巴不会在画面上糊一层雾
const OPEN_FADE := 1.6

# ---------------------------------------------------------------- 状态
var hour := 0
var hour_t := 0.0
var shard := 0                  ## 现在当家的人格
var fused := false              ## 05:00 之后 = true：活着的是那张 50~55 间的大图（boss_world.BIG）
var switch_t := 0.0             ## 离下一次切换还有多久（5 点前换人格 / 5 点后大图重长）
var break_t := 0.0              ## 离下一台摄像头坏还有多久
var broken := {}                ## node -> true：坏掉的机位（修好之前一直坏着）
var echo_cd := 0.0              ## 云雀还要等几秒才能再放（一共 1 秒，用户令）
var echo_left := 0.0            ## 上一发云雀的位置还亮几秒
var echo_snap := {}             ## 上一发云雀放出去那一刻：玩偶 -> 它在哪个节点
var power := 100.0
var blackout := false
var door_closed := {W.AP_L: false, W.AP_R: false}
var boss_room := 0
var infect_t := 0.0             ## 离下一波代码控制还有多久
var infect_next: Array[int] = []    ## 下一波要感染的屋（进了预警那 INFECT_WARN 秒才挑出来、红起来）
var infect_last: Array[int] = []    ## 刚感染过的屋（地图上红闪 INFECT_FLASH 秒）
var infect_flash := 0.0
var flash := 0.0                ## 切人格那一下整屏闪，喂给两块着色器
var warp := 0.25                ## 代码空间的扭曲度，跟小时走
var toys: Array[Dictionary] = []
var hacking := -1               ## 正在 hack 第几只（-1 = 没有）
var hack_t := 0.0
var shield_t := 0.0             ## 离下一次数码屏蔽还有多久（封着的时候不走）
var shielded := false           ## 玩家的视角正被封着
var shield_hits := 0            ## 这一次已经按了几下空格
var shield_need_n := 1          ## 这一次要按几下（封上那一刻按钟点定）
## 地图生成的种子。-1 = 这一局随机（正常开打）；探针 / 截图探针填固定数，图就固定
var world_seed := -1
## 刚被黑掉瞬移进去的那一间（地图上闪一下）/ 还闪多久
var warp_node := -1
var warp_left := 0.0
var over := false
var over_kind := ""
## 探针用：true 时不换场景，只把结果记在 `result` 里
var test_mode := false
## 探针用：开场那声雷在复音播放器里的编号（-1 = 没放）
var open_voice := -1
var result := {}
var rng := RandomNumberGenerator.new()

var office: Control
var monitor: Control
var hud: Control
var shield: Control
var _sfx: AudioStreamPlayer
var _voices: AudioStreamPlaybackPolyphonic


func _ready() -> void:
	hour_sec = Global.HOUR_SECONDS_DEFAULT * HP_MUL
	rng.randomize()
	_build_audio()
	_init_world()
	if not test_mode:
		_build_ui()
		_flash_in()


func _build_audio() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.name = "sfx"
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 6
	_sfx.stream = poly
	add_child(_sfx)
	_sfx.play()
	_voices = _sfx.get_stream_playback() as AudioStreamPlaybackPolyphonic


## 返回复音播放器给的编号（放不出来是 -1）。调用方一般不管它
func _play(st: AudioStream, db := 0.0) -> int:
	if _voices != null:
		return _voices.play_stream(st, 0.0, db)
	return -1


func _build_ui() -> void:
	var l0 := CanvasLayer.new()
	l0.name = "office_layer"
	l0.layer = 1
	add_child(l0)
	office = Control.new()
	office.name = "office"
	office.set_script(OFFICE)
	office.set("fight", self)
	l0.add_child(office)

	var l1 := CanvasLayer.new()
	l1.name = "monitor_layer"
	l1.layer = 10
	add_child(l1)
	monitor = Control.new()
	monitor.name = "monitor"
	monitor.set_script(MONITOR)
	monitor.set("fight", self)
	l1.add_child(monitor)

	var l2 := CanvasLayer.new()
	l2.name = "hud_layer"
	l2.layer = 20
	add_child(l2)
	hud = Control.new()
	hud.name = "hud"
	hud.set_script(HUD)
	hud.set("fight", self)
	l2.add_child(hud)

	# 数码屏蔽：盖在值班室 / 监控 / 抬头上面（「直接封玩家视角」），失败那一下闪白（90）还在它上面
	var l3 := CanvasLayer.new()
	l3.name = "shield_layer"
	l3.layer = 30
	add_child(l3)
	shield = Control.new()
	shield.name = "shield"
	shield.set_script(SHIELD)
	shield.set("fight", self)
	l3.add_child(shield)


## 开局：0 点、人格 0、六只各站一间，前 START_BOSS 只归 agent、其余休眠。
func _init_world() -> void:
	# **地图每一局现生成**（用户令「房间的图是完全随机生成 并且有10-12个房间」）
	W.generate(world_seed if world_seed >= 0 else int(rng.randi()))
	hour = 0
	hour_t = 0.0
	shard = 0
	fused = false
	switch_t = _switch_every()
	power = 100.0
	blackout = false
	boss_room = W.boss_home(shard)
	infect_t = INFECT_EVERY
	infect_next.clear()
	infect_last.clear()
	infect_flash = 0.0
	shielded = false
	shield_hits = 0
	shield_need_n = shield_taps_at()
	shield_t = _shield_every()
	broken.clear()
	break_t = _break_every()
	echo_cd = 0.0
	echo_left = 0.0
	echo_snap.clear()
	toys.clear()
	var spots := W.pick_spawn(shard, W.TOYS.size(), rng)
	for i in W.TOYS.size():
		var t := _mk_toy(i)
		t["node"] = spots[i]
		if i < START_BOSS:
			t["side"] = Side.BOSS
			t["task"] = Task.RETREAT          # 蒙着，OPENING_HOLD 秒后自己转成 HUNT
			t["stun"] = OPENING_HOLD
		toys.append(t)
	_update_warp()


func _mk_toy(i: int) -> Dictionary:
	return {
		"i": i,
		"side": Side.NEUTRAL,
		"node": -1,             ## 房间号 / 口子号
		"path": [] as Array[int],   ## 接下来要走的节点（不含现在这个）
		"task": Task.IDLE,
		"target": -1,           ## MOVE 的目的屋 / DEPLOY 和 HUNT 的口子
		"step_t": 0.0,
		"expo": 0.0,            ## 进攻累计（策反计时）
		"knock_t": 0.0,
		"stun": 0.0,
		"hold": 0.0,            ## 站在口子上当墙站了多久（堵久了会被 agent 黑掉）
		"attacking": false,
	}


# ============================================================================
#  每帧
# ============================================================================
func _process(dt: float) -> void:
	if over:
		return
	_sim(dt)


## 一帧的规则。**拆出来是给探针用的**：探针按 0.1 秒一格喂，不用等真时间。
func _sim(dt: float) -> void:
	if over:
		return
	flash = maxf(0.0, flash - dt / FLASH_TAU * flash) if flash > 0.001 else 0.0
	_clock(dt)
	if over:
		return
	_switch_tick(dt)
	_break_tick(dt)
	_echo_tick(dt)
	_shield_tick(dt)
	_power_tick(dt)
	_hack_tick(dt)
	_hold_tick(dt)
	warp_left = maxf(0.0, warp_left - dt)
	for t in toys:
		_toy_tick(t, dt)
		if over:
			return
	_attack_tick(dt)
	_infect_tick(dt)


## 钟**自己不走**（用户令「只要不打boss 时间就不会动」）：hour_t 只在 _attack_tick 里往上加，这儿只把跨过的整点一个一个处理掉
func _clock(_dt: float) -> void:
	while hour_t >= hour_sec and not over:
		hour_t -= hour_sec
		hour += 1
		_on_hour(hour)


## 整点：5 点换上大图，6 点天亮。**整点不换图**（用户令「切换场景和哪个点没关系」「只是速度有关」）
func _on_hour(h: int) -> void:
	hour_changed.emit(h)
	_update_warp()
	if h >= HOUR_MAX:
		_win("dawn")
		return
	if h == FUSE_HOUR:
		fuse()


## 第 h 点隔多久换一次：(30 - 2h)..(40 - 2h) 秒（0 点 30..40 … 4 点 22..32），5 点固定 BIG_EVERY。h = -1 = 现在
func switch_range(h := -1) -> Vector2:
	var k := clampi(hour if h < 0 else h, 0, FUSE_HOUR)
	if k >= FUSE_HOUR:
		return Vector2(BIG_EVERY, BIG_EVERY)
	return Vector2(SWITCH_LO - SWITCH_DROP * k, SWITCH_HI - SWITCH_DROP * k)


func _switch_every() -> float:
	var r := switch_range()
	return rng.randf_range(r.x, r.y)


## 到点就换：5 点前换到**随便一个别的**人格，5 点后那张大图整张重长一张。下一次按那一刻的钟点重摇
func _switch_tick(dt: float) -> void:
	switch_t -= dt
	if switch_t > 0.0:
		return
	switch_t = _switch_every()
	if fused:
		W.regen_big(rng)
		_enter_big()
		return
	var to := shard
	while to == shard:
		to = rng.randi_range(0, W.SHARDS - 1)
	switch_persona(to)


## 切换的那一下，你手里的玩偶全部脱手（用户令「切换会直接重置玩具被玩家控制状态」）：
## 变回休眠 = 中立、原地不动、可以再 hack [假设]。你派去堵口子的墙本来就是中立，不动它
func _release_player_toys() -> void:
	for t in toys:
		if int(t["side"]) == Side.PLAYER:
			t["side"] = Side.NEUTRAL
			t["task"] = Task.IDLE
			t["target"] = -1
			_refresh_toy(t)


## 换人格 = 换地图。**所有玩偶按"同一个房间下标"搬进新图**，路清空、进攻状态归零
## （用户令「如果进攻的时候 boss 切换地图 … 会刷新状态」），你手里的全部脱手（「切换会直接重置玩具被玩家控制状态」）。
## 站在口子上的不动 —— 口子是值班室的，不在 agent 脑子里。
func switch_persona(to: int) -> void:
	to = clampi(to, 0, W.SHARDS - 1)
	if to == shard and not fused:
		return
	shard = to
	boss_room = W.boss_home(shard)
	_release_player_toys()
	# 预警中的那几间跟着玩偶按同一间号搬过去（红的还是"屋里那几只"要被感染）
	for k in infect_next.size():
		infect_next[k] = W.same_slot(infect_next[k], shard)
	_core_in_wave()
	infect_last.clear()
	for t in toys:
		var n := int(t["node"])
		if W.is_room(n):
			t["node"] = W.same_slot(n, shard)
		_refresh_toy(t)
	_cancel_hack()
	flash = 1.0
	_play(S_SWITCH, -4.0)
	persona_switched.emit(shard, fused)
## 05:00：换上那张 50~55 间的大图（用户令「改为5点之间每10秒变化50-55房间的地图 而不是全部合体」）。
## 这一下也算一次切换 [假设]：你手里的脱手、玩偶按间号搬进大图，之后每 BIG_EVERY 秒重长一张（`_switch_tick`）
func fuse() -> void:
	if fused:
		return
	fused = true
	W.regen_big(rng)
	_enter_big()


## 大图换上 / 重长之后：**跟换人格同一套**（`switch_persona`）—— 玩偶按同一间号搬家、路清空、
## 你手里的全部脱手，站在口子上的不动；再多几件大图才有的事：
##   · 节点号是复用的（`BIG * STRIDE + i`），上一张图上坏掉的机位 / 刚瞬移那一格 / 云雀快照都是按号记的 ——
##     坏的清掉（新图的摄像头是新的 [假设]），另外两样按同一间号搬过去（跟玩偶一起搬，指的还是那几只）
##   · 下一次固定 BIG_EVERY 秒后
func _enter_big() -> void:
	boss_room = W.boss_home(W.BIG)
	_release_player_toys()
	for k in infect_next.size():
		infect_next[k] = W.same_slot(infect_next[k], W.BIG)
	_core_in_wave()
	infect_last.clear()
	for n in broken.keys():
		if int(n) >= W.BIG * W.STRIDE and int(n) < (W.BIG + 1) * W.STRIDE:
			broken.erase(n)
	for i in echo_snap.keys():
		if not W.is_approach(int(echo_snap[i])):
			echo_snap[i] = W.same_slot(int(echo_snap[i]), W.BIG)
	if warp_node >= 0 and not W.is_approach(warp_node):
		warp_node = W.same_slot(warp_node, W.BIG)
	for t in toys:
		var n := int(t["node"])
		if not W.is_approach(n):
			t["node"] = W.same_slot(n, W.BIG)
		_refresh_toy(t)
	_cancel_hack()
	switch_t = BIG_EVERY
	flash = 1.0
	_play(S_SWITCH, -4.0)
	persona_switched.emit(shard, fused)


## 一只玩偶的"进行中"状态清掉：路、进攻累计、正在进攻的标志。
## agent 的那些回到 HUNT 重新规划；你的那些**停下来等新命令**（刷新 = 你得再点一次）。
func _refresh_toy(t: Dictionary) -> void:
	t["path"] = [] as Array[int]
	t["expo"] = 0.0
	t["attacking"] = false
	t["step_t"] = 0.0
	var task := int(t["task"])
	var n := int(t["node"])
	match int(t["side"]):
		Side.BOSS:
			if W.is_room(n):
				t["task"] = Task.HUNT
				t["target"] = -1
		Side.PLAYER:
			if task in [Task.ATTACK, Task.MOVE, Task.DEPLOY]:
				t["task"] = Task.IDLE
				t["target"] = -1
		Side.NEUTRAL:
			pass                # 休眠的 / 堵口子的本来就不动


func _update_warp() -> void:
	warp = lerpf(0.25, 1.0, clampf(float(hour) / float(FUSE_HOUR), 0.0, 1.0))


# ============================================================================
#  摄像头坏（用户令 2026-09-11「摄像头碰坏改为直接永久碰坏 玩家可以点击修复按钮
#  并且10 9 8 7 6 5*rand(1,2)秒0-5d点速度碰坏 修复是瞬间修复」—— 换掉了原来「每秒重摇没信号」那套）
# ============================================================================
## 第 h 点隔多久坏一台的底数（秒）；真正的间隔 = 底数 x rand(1, 2)。h = -1 = 现在
func break_base(h := -1) -> float:
	return BREAK_BASE[clampi(hour if h < 0 else h, 0, BREAK_BASE.size() - 1)]


func _break_every() -> float:
	return break_base() * rng.randf_range(1.0, 2.0)


func _break_tick(dt: float) -> void:
	break_t -= dt
	if break_t <= 0.0:
		break_t = _break_every()
		_break_one()


## 坏一台：现在活着的图里、还好着的、不是核心那间 [假设]。返回坏的是哪台；全坏光了这一次就不坏（-1）
func _break_one() -> int:
	var pool: Array[int] = []
	for n in W.active_rooms(fused, shard):
		if n != boss_room and not broken.has(n):
			pool.append(n)
	if pool.is_empty():
		return -1
	var n := pool[rng.randi_range(0, pool.size() - 1)]
	broken[n] = true
	return n


func is_broken(n: int) -> bool:
	return broken.has(n)


## 修复：当场就好（用户令「修复是瞬间修复」）。监控那一台画面上的「修复」键调
func repair(n: int) -> void:
	broken.erase(n)


# ============================================================================
#  云雀回声（用户令 2026-09-11「玩家想看到全部玩家位置要开云雀回声系统」）
# ============================================================================
## 放一发：记下**这一刻**每只在哪（快照），亮 ECHO_SHOW 秒淡掉；不耗电 [假设，照 4F]。
## **冷却一共 1 秒**（用户令 2026-09-12「那就一共冷却时间是1秒」）：放完 1 秒就能再放，那会儿上一发还亮着。
## 返回真 = 真的放出去了（局完了、还在冷却都放不了）。只在真放出去那一下响（跟 4F / f3_echo 一个规矩）
func echo_ping() -> bool:
	if over or echo_cd > 0.0:
		return false
	echo_cd = ECHO_CD
	echo_left = ECHO_SHOW
	echo_snap.clear()
	for t in toys:
		echo_snap[int(t["i"])] = int(t["node"])
	_play(S_ECHO)
	return true


func _echo_tick(dt: float) -> void:
	echo_cd = maxf(0.0, echo_cd - dt)
	echo_left = maxf(0.0, echo_left - dt)


## 上一发云雀还剩几成亮（1 = 刚放，0 = 灭了）
func echo_frac() -> float:
	return clampf(echo_left / ECHO_SHOW, 0.0, 1.0)


## 不放云雀地图上也看得到的：听你命令的 + 你派去堵口子的中立墙 [假设]
func always_seen(i: int) -> bool:
	var t := toys[i]
	var side := int(t["side"])
	return side == Side.PLAYER or (side == Side.NEUTRAL and int(t["task"]) == Task.BLOCK)


# ============================================================================
#  数码屏蔽（用户令「agent会在20-30秒 18-28秒... 直到5点 10-20秒 的时候会使用数码屏蔽直接封玩家视角
#  需要点击空格5次解开 并且有进度条和提示」）
# ============================================================================
## 第 h 点这一次隔多久：x..y 秒（0 点 20..30，每点两头各少 2 秒，5 点 10..20）。h = -1 = 现在
func shield_range(h := -1) -> Vector2:
	var k := clampi(hour if h < 0 else h, 0, FUSE_HOUR)
	return Vector2(SHIELD_LO - SHIELD_DROP * k, SHIELD_HI - SHIELD_DROP * k)


func _shield_every() -> float:
	var r := shield_range()
	return rng.randf_range(r.x, r.y)


## 封着的时候不计时 —— 下一次从解开那一刻、按那时的钟点重新摇 [假设]
func _shield_tick(dt: float) -> void:
	if shielded:
		return
	shield_t -= dt
	if shield_t <= 0.0:
		shielded = true
		shield_hits = 0
		shield_need_n = shield_taps_at()
		_play(S_SEAL_ON, -2.0)
		shield_changed.emit(true)


## 第 h 点封上要按几下（0..5 点 1/1/2/3/4/5）。h = -1 = 现在
func shield_taps_at(h := -1) -> int:
	return SHIELD_TAPS[clampi(hour if h < 0 else h, 0, SHIELD_TAPS.size() - 1)]


## 空格按一下（`boss_shield` 转过来）。按满这一次要的下数就解开
func shield_tap() -> void:
	if not shielded or over:
		return
	shield_hits += 1
	_play(S_SEAL_HIT)                       # 砸一下就裂一声（最后那一下跟"挣开"叠着响）
	if shield_hits >= shield_need_n:
		shielded = false
		shield_hits = 0
		shield_t = _shield_every()
		_play(S_SEAL_OFF, -4.0)
		shield_changed.emit(false)


func shield_need() -> int:
	return shield_need_n


# ============================================================================
#  电 [假设]
# ============================================================================
## 用了几格电：底耗 + 每扇关着的门。**看监控不耗电**（用户令「看监控不消耗电」「只有这个场景的看监控不耗电」）
func usage() -> int:
	var u := USAGE_BASE
	for ap in door_closed:
		if door_closed[ap]:
			u += USAGE_DOOR
	return u


## 用电最多几格（平板上那一排格子画几格）
func usage_max() -> int:
	return USAGE_BASE + USAGE_DOOR * door_closed.size()


func _power_tick(dt: float) -> void:
	if blackout:
		return
	power -= float(usage()) * dt * POWER_UNIT
	if power <= 0.0:
		power = 0.0
		blackout = true
		for ap in door_closed:
			door_closed[ap] = false
		_cancel_hack()
		if monitor != null:
			monitor.call("force_down")
		_play(S_POWER_OUT, -3.0)
func toggle_door(ap: int) -> void:
	if over or blackout or not door_closed.has(ap):
		return
	door_closed[ap] = not door_closed[ap]
	_play(S_DOOR, -8.0)


func is_door_closed(ap: int) -> bool:
	return bool(door_closed.get(ap, false))


## 站在这个口子上当墙的那只（-1 = 没有）
func blocker_at(ap: int) -> int:
	for t in toys:
		if int(t["side"]) == Side.NEUTRAL and int(t["task"]) == Task.BLOCK and int(t["node"]) == ap:
			return int(t["i"])
	return -1


## 正在敲这个口子的 agent 玩偶（-1 = 没有）
func knocker_at(ap: int) -> int:
	for t in toys:
		if int(t["side"]) == Side.BOSS and int(t["task"]) == Task.KNOCK and int(t["node"]) == ap:
			return int(t["i"])
	return -1


## 这个口子现在挡得住吗：门关着（L/R）或者有一只中立玩偶站着（三个口子都算）
func approach_blocked(ap: int) -> bool:
	if blocker_at(ap) >= 0:
		return true
	return ap != W.AP_M and is_door_closed(ap)


# ============================================================================
#  hack（用户令：准星咬上、显示 hack 按钮、只有不是你控制的才能 hack）
# ============================================================================
func can_hack(i: int) -> bool:
	return not shielded and _hackable(i)


## 这只还能不能被 hack（起头和接着算都看它）：不是你的、在屋里、没断电、局没完，
## **而且不在 agent 核心那间**（用户令 2026-09-11「设定玩家无法在boss所在地控制玩偶」）——
## 核心那间是 agent 的地盘，站在里面的玩偶你抢不过来。
## 判在这儿而不是只判 `can_hack`：正在算的那一下核心跳到它头上（换图 / 大图重长），
## `_hack_tick` 读的也是这个函数，会当场把 hack 掐掉。
## 你**已经到手**的玩偶不受影响：进攻本来就是让它走进核心那间打（`cmd_attack`）。
func _hackable(i: int) -> bool:
	if over or blackout or i < 0 or i >= toys.size():
		return false
	var t := toys[i]
	if int(t["node"]) == boss_room:
		return false
	return int(t["side"]) != Side.PLAYER and W.is_room(int(t["node"]))


func hack_start(i: int) -> void:
	if not can_hack(i):
		return
	if hacking == i:
		return
	# 中立（休眠）的不要时间，一按就到手（用户令「如果是中立 入侵不需要时间」）；正在算的别的那只不打断
	if int(toys[i]["side"]) == Side.NEUTRAL:
		_hack_done(i)
		return
	hacking = i
	hack_t = 0.0


func _cancel_hack() -> void:
	hacking = -1
	hack_t = 0.0


## hack 一开始就一直算到 HACK_SEC（用户令 2026-09-11「入侵的时候切换监控也可以继续入侵」）：
## 翻到别的机位、那一台坏了、被数码屏蔽封住都不断 [假设]。断的只有：监控放下了 [假设]，
## 或者它不再能被 hack（变成你的 / 走出屋 / 断电 / 局完）。
func _hack_tick(dt: float) -> void:
	if hacking < 0:
		return
	if not _hackable(hacking):
		_cancel_hack()
		return
	if monitor != null and not bool(monitor.call("is_up")):
		_cancel_hack()
		return
	var t := toys[hacking]
	hack_t += dt
	if hack_t >= HACK_SEC:
		var i := hacking
		_cancel_hack()
		_hack_done(i)


## 到手：归你、停下等命令、**留在原地**（用户令「如果是玩家控制 不会瞬移」；原来按「如果玩具被hack 那么会瞬移…」瞬移走）
func _hack_done(i: int) -> void:
	var t := toys[i]
	t["side"] = Side.PLAYER
	t["task"] = Task.IDLE
	t["target"] = -1
	t["path"] = [] as Array[int]
	t["expo"] = 0.0
	t["attacking"] = false
	_play(S_HACK_OK)              # 到手那一声（用户令「玩家入侵成功使用btn_confirm.ogg音效」）
	toy_turned.emit(i)
## 墙被 agent 黑掉之后瞬移去哪：**现在活着的图里随机一间屋**（口子——左门、右门、走廊——不在屋的名单里，
## 所以天然排除），而且不是它原来那间，不然看着像没动。
func _warp_target(from: int) -> int:
	var rooms := W.active_rooms(fused, shard)
	var pool: Array[int] = []
	for n in rooms:
		if n != from:
			pool.append(n)
	if pool.is_empty():
		return rooms[0] if not rooms.is_empty() else from
	return pool[rng.randi_range(0, pool.size() - 1)]


func _ping(n: int) -> void:
	warp_node = n
	warp_left = WARP_PING


func hold_sec() -> float:
	return lerpf(HOLD_SLOW, HOLD_FAST, clampf(float(hour) / float(FUSE_HOUR), 0.0, 1.0))


## 口子 ap 上那堵墙站了几成（0..1；没有墙 = -1）。地图 / 值班室拿它画倒计时
func hold_progress(ap: int) -> float:
	var b := blocker_at(ap)
	if b < 0:
		return -1.0
	return clampf(float(toys[b]["hold"]) / hold_sec(), 0.0, 1.0)


## 三个口子上的中立墙：站满 hold_sec() 秒就被 agent 黑掉（用户令「堵门堵久了也会被hack」「走廊堵久也一样」）。
## 被黑掉 = 归 agent + 瞬移到随机一间屋（同上一条「被 hack 就瞬移」），然后照常找口子。
## **最后一只非 agent 的黑不掉**（「场上一定有一个玩具没有被策反」）—— 那时候计时钉在满格，墙一直站着。
func _hold_tick(dt: float) -> void:
	for t in toys:
		if int(t["side"]) != Side.NEUTRAL or int(t["task"]) != Task.BLOCK:
			continue
		t["hold"] = float(t["hold"]) + dt
		if float(t["hold"]) < hold_sec():
			continue
		var i := int(t["i"])
		if not _can_turn(i):
			t["hold"] = hold_sec()
			continue
		_hack_wall(t)


## 口子上的墙被 agent 黑掉：归 agent、瞬移进一间屋（「如果玩具被hack 那么会瞬移到除了左右门和走廊的地方」）、照常去找口子。
## 站久了（_hold_tick）和代码控制扫到口子（_infect）都走这里
func _hack_wall(t: Dictionary) -> void:
	var to := _warp_target(-1)
	t["side"] = Side.BOSS
	t["task"] = Task.HUNT
	t["target"] = -1
	t["path"] = [] as Array[int]
	t["hold"] = 0.0
	t["step_t"] = 0.0
	t["node"] = to
	_ping(to)
	toy_turned.emit(int(t["i"]))
func turn_after() -> float:
	return TURN_AFTER


func hack_progress() -> float:
	return clampf(hack_t / HACK_SEC, 0.0, 1.0) if hacking >= 0 else 0.0


# ============================================================================
#  你的命令
# ============================================================================
func _mine(i: int) -> bool:
	return not over and i >= 0 and i < toys.size() \
			and int(toys[i]["side"]) == Side.PLAYER and W.is_room(int(toys[i]["node"]))


## 按最短路去打 agent 核心
##
## **同一条命令再下一遍 = 什么都不做**（三条命令都是）。用户 2026-09-11 报的 bug「高频点击空格会导致无法进攻」：
## 原来每下一次都 `_plan()` 重排、把走了一半的那一步（step_t）清零 —— 你的玩偶 0.5 秒一间，
## 空格按得比这快就**永远迈不出第一步**；W 堵走廊同理。顺带堵掉一个漏洞：原来重按进攻会把
## expo（打多久必被策反）清零，狂按就永远不会被策反。
func cmd_attack(i: int) -> void:
	if not _mine(i):
		return
	var t := toys[i]
	if int(t["task"]) == Task.ATTACK and int(t["target"]) == boss_room:
		return
	t["task"] = Task.ATTACK
	t["target"] = boss_room
	t["expo"] = 0.0
	t["attacking"] = false
	_plan(t, boss_room)


## 走到某间屋
func cmd_move(i: int, node: int) -> void:
	if not _mine(i) or not W.is_room(node) or not W.active_rooms(fused, shard).has(node):
		return
	var t := toys[i]
	if int(t["task"]) == Task.MOVE and int(t["target"]) == node:
		return                              # 同一条命令再下一遍不重来（见 cmd_attack）
	t["task"] = Task.MOVE
	t["target"] = node
	t["attacking"] = false
	_plan(t, node)


## 去堵一个口子。到了就变中立、再也不动（用户令）。
func cmd_deploy(i: int, ap: int) -> void:
	if not _mine(i) or not W.is_approach(ap):
		return
	if blocker_at(ap) >= 0:
		return
	var t := toys[i]
	if int(t["task"]) == Task.DEPLOY and int(t["target"]) == ap:
		return                              # 同一条命令再下一遍不重来（见 cmd_attack）：狂按 W 也照样走过去
	t["task"] = Task.DEPLOY
	t["target"] = ap
	t["attacking"] = false
	_plan(t, ap)


func _plan(t: Dictionary, to: int) -> void:
	var p := W.path(int(t["node"]), to, fused, shard)
	if p.size() >= 1:
		p.pop_front()           # 第一个是自己所在
	t["path"] = p
	t["step_t"] = 0.0


# ============================================================================
#  玩偶每帧
# ============================================================================
func step_sec() -> float:
	return lerpf(STEP_SLOW, STEP_FAST, clampf(float(hour) / float(FUSE_HOUR), 0.0, 1.0))


func grace_sec() -> float:
	if blackout:
		return GRACE_BLACKOUT
	return lerpf(GRACE_SLOW, GRACE_FAST, clampf(float(hour) / float(FUSE_HOUR), 0.0, 1.0))


func _toy_tick(t: Dictionary, dt: float) -> void:
	match int(t["side"]):
		Side.NEUTRAL:
			return              # 中立 = 直接不动（用户令）
		Side.BOSS:
			_boss_toy_tick(t, dt)
		Side.PLAYER:
			_player_toy_tick(t, dt)


func _boss_toy_tick(t: Dictionary, dt: float) -> void:
	var task := int(t["task"])
	if task == Task.RETREAT:
		t["stun"] = float(t["stun"]) - dt
		if float(t["stun"]) <= 0.0:
			t["task"] = Task.HUNT
		return
	if task == Task.KNOCK:
		_knock(t, dt)
		return
	# HUNT（含刚被策反 / 刚换图的 IDLE）：没路就规划一条去最近的可用口子
	if (t["path"] as Array).is_empty():
		var ap := _pick_approach(t)
		if ap < 0:
			return
		t["task"] = Task.HUNT
		t["target"] = ap
		_plan(t, ap)
		if (t["path"] as Array).is_empty():
			return
	_walk(t, dt)


## 走门的挑离自己近的那扇（牛来）；只走一边的就那一边；走走廊的就是走廊。
func _pick_approach(t: Dictionary) -> int:
	var def: Dictionary = W.TOYS[int(t["i"])]
	var best := -1
	var best_n := 1 << 20
	for ap in def["pref"]:
		var p := W.path(int(t["node"]), int(ap), fused, shard)
		if p.size() > 0 and p.size() < best_n:
			best = int(ap)
			best_n = p.size()
	return best


## 沿 path 走一步一步。到口子 -> KNOCK；到目的地 -> 各任务收尾。
##
## 你的玩偶固定 PLAYER_STEP 一步；agent 的按小时 + 每只的 spd。
## **走完一步减掉一步的时长，不清零**：清零会把每一步多出来的那一点（最多一帧）扔掉，
## 60 帧下"1 秒一间"会变成 1.017 秒一间，走得越远差得越多。
func _walk(t: Dictionary, dt: float) -> void:
	var need := PLAYER_STEP
	if int(t["side"]) == Side.PLAYER:
		t["step_t"] = float(t["step_t"]) + dt
	else:
		t["step_t"] = float(t["step_t"]) + dt * float(W.TOYS[int(t["i"])]["spd"])
		need = step_sec()
	# 1e-6：0.1 累加十次是 0.9999999999999999，不留这点余量第十下踩不到 1 秒
	if float(t["step_t"]) + 1e-6 < need:
		return
	t["step_t"] = maxf(0.0, float(t["step_t"]) - need)
	var path: Array = t["path"]
	if path.is_empty():
		return
	var nxt := int(path.pop_front())
	t["node"] = nxt
	if W.is_approach(nxt):
		_arrive_approach(t, nxt)
	elif path.is_empty():
		_arrive_room(t)


func _arrive_approach(t: Dictionary, ap: int) -> void:
	t["path"] = [] as Array[int]
	if int(t["side"]) == Side.BOSS:
		# 不出声（用户令「有东西靠近不会有提示」）—— 原来到口子上"咔哒"一声
		t["task"] = Task.KNOCK
		t["knock_t"] = 0.0
	else:
		# 你派去堵口子的：到了就变中立、永远站着（用户令「一定会变成中立 中立就是直接不动」）
		t["side"] = Side.NEUTRAL
		t["task"] = Task.BLOCK
		t["target"] = ap
		t["attacking"] = false
		t["expo"] = 0.0
		t["hold"] = 0.0
		toy_turned.emit(int(t["i"]))
func _arrive_room(t: Dictionary) -> void:
	match int(t["task"]):
		Task.MOVE:
			t["task"] = Task.IDLE
			t["target"] = -1
		Task.ATTACK:
			if int(t["node"]) != boss_room:
				_plan(t, boss_room)     # 核心跳走了，接着追
		_:
			pass


## 站在口子上：挡着 -> 敲 REPEL_SEC 秒就退；没挡 -> grace 秒之后进屋 = 你输
func _knock(t: Dictionary, dt: float) -> void:
	var ap := int(t["node"])
	t["knock_t"] = float(t["knock_t"]) + dt
	if approach_blocked(ap):
		if float(t["knock_t"]) >= REPEL_SEC:
			_retreat(t)
		return
	if float(t["knock_t"]) >= grace_sec():
		_fail(int(t["i"]), ap)


## 被挡回去：随便扔回活着的一间屋，蒙几秒
func _retreat(t: Dictionary) -> void:
	var rooms := W.active_rooms(fused, shard)
	t["node"] = rooms[rng.randi_range(0, rooms.size() - 1)]
	t["task"] = Task.RETREAT
	t["stun"] = RETREAT_STUN
	t["path"] = [] as Array[int]
	t["knock_t"] = 0.0
	t["target"] = -1


func _player_toy_tick(t: Dictionary, dt: float) -> void:
	match int(t["task"]):
		Task.ATTACK, Task.MOVE, Task.DEPLOY:
			if int(t["task"]) == Task.ATTACK and (t["path"] as Array).is_empty() \
					and int(t["node"]) != boss_room:
				_plan(t, boss_room)     # 核心跳走了
			if not (t["path"] as Array).is_empty():
				_walk(t, dt)
		_:
			pass


# ============================================================================
#  进攻 / 策反
# ============================================================================
## 在核心那间屋、任务是进攻 = 正在打。**每只让钟每秒多走 ATTACK_TIME 秒**（agent 的血量就是这口钟，
## 走到 06:00 就被抑制住）；打满 TURN_AFTER 秒必被策反。
func _attack_tick(dt: float) -> void:
	var n_att := 0
	for t in toys:
		var att := int(t["side"]) == Side.PLAYER and int(t["task"]) == Task.ATTACK \
				and int(t["node"]) == boss_room and (t["path"] as Array).is_empty()
		t["attacking"] = att
		if not att:
			continue
		n_att += 1
		hour_t += ATTACK_TIME * dt          # 下一帧 _clock 会把跨过的整点一个一个处理掉
		t["expo"] = float(t["expo"]) + dt
		if float(t["expo"]) >= TURN_AFTER:
			if _can_turn(int(t["i"])):
				_turn(int(t["i"]))
			else:
				t["expo"] = TURN_AFTER      # 最后一只自由的：钉住，不转


## 第 h 点这一波挑几成屋（0..5 点 25/28/32/35/38/40%）。h = -1 = 现在
func infect_frac(h := -1) -> float:
	return INFECT_FRAC[clampi(hour if h < 0 else h, 0, INFECT_FRAC.size() - 1)]


## 这一波挑几间：活着的屋数 x 那一档，四舍五入、至少 1 间 [假设]
func infect_count() -> int:
	var n := W.active_rooms(fused, shard).size()
	return clampi(roundi(float(n) * infect_frac()), 1, n)


## 代码控制（用户令 2026-09-11「随机控制逻辑改为每10秒钟有 百分之25 28 32 35 38 40的房间使用一次代码控制
## 然后这里面房间的玩具会被策反 … 玩具随机房间不包括走廊 和左右门 并且会有房间红起来代表即将感染」）：
## 离这一波还剩 INFECT_WARN 秒时挑好屋、红起来；到点那几间屋里的玩偶全部策反。
## 口子（左门 / 右门 / 走廊）不在随机挑的里面，但**每一波必定一起感染**（用户答「ai会在中间门口 和左右门口的地方
## 一定会被感染」）：口子上的中立墙被黑掉、瞬移进屋（`_hack_wall`）。
func _infect_tick(dt: float) -> void:
	infect_flash = maxf(0.0, infect_flash - dt)
	infect_t -= dt
	if infect_next.is_empty() and infect_t <= INFECT_WARN:
		_pick_infect()
	if infect_t > 0.0:
		return
	infect_t = INFECT_EVERY
	_infect(infect_next)
	infect_next.clear()


func _pick_infect() -> void:
	var pool: Array[int] = W.active_rooms(fused, shard).duplicate()
	var out: Array[int] = []
	# agent 核心那间必定在里面（用户令「入侵的时候agent所在房间也必定会被入侵」），算在那几成里 [假设]
	if pool.has(boss_room):
		out.append(boss_room)
		pool.erase(boss_room)
	var k := infect_count()
	while out.size() < k and not pool.is_empty():
		var j := rng.randi_range(0, pool.size() - 1)
		out.append(pool[j])
		pool.remove_at(j)
	infect_next = out


## 那几间屋里的玩偶全部策反（你的 + 休眠的），三个口子上的墙黑掉；最后一只自由的不转（「场上一定有一个玩具没有被策反」）
func _infect(rooms: Array[int]) -> void:
	infect_last = rooms.duplicate()
	infect_flash = INFECT_FLASH
	for t in toys:
		var i := int(t["i"])
		var n := int(t["node"])
		if int(t["side"]) == Side.BOSS or not _can_turn(i):
			continue
		if W.is_approach(n):
			_hack_wall(t)
		elif rooms.has(n):
			_turn(i)


## 预警中核心换了地方（换图 / 大图重长）：新的那间补进这一波（「agent所在房间也必定会被入侵」）
func _core_in_wave() -> void:
	if not infect_next.is_empty() and not infect_next.has(boss_room):
		infect_next.append(boss_room)


## 这一格马上要被感染吗：红的那几间屋；预警中三个口子也算（每一波必定带上）
func is_infect_warned(n: int) -> bool:
	if infect_next.is_empty():
		return false
	return infect_next.has(n) or W.is_approach(n)


## 刚感染完那几格还红着闪几成（1 = 刚感染，0 = 灭了）
func infect_flash_frac() -> float:
	return clampf(infect_flash / INFECT_FLASH, 0.0, 1.0)


## 「场上一定有一个玩具没有被策反」：把第 i 只转过去之后还剩不剩一只非 agent 的
func _can_turn(i: int) -> bool:
	var free := 0
	for t in toys:
		if int(t["i"]) != i and int(t["side"]) != Side.BOSS:
			free += 1
	return free >= 1


func _turn(i: int) -> void:
	var t := toys[i]
	t["side"] = Side.BOSS
	t["task"] = Task.HUNT
	t["target"] = -1
	t["path"] = [] as Array[int]
	t["expo"] = 0.0
	t["attacking"] = false
	t["step_t"] = 0.0
	if hacking == i:
		_cancel_hack()
	toy_turned.emit(i)
# ============================================================================
#  查询（给界面）
# ============================================================================
## 这会儿有几只在打核心（监控里核心颤抖用：用户令「如果boss正在被攻击会颤抖」）
func attackers() -> int:
	var n := 0
	for t in toys:
		if bool(t["attacking"]):
			n += 1
	return n


func toys_at(node: int) -> Array[int]:
	var out: Array[int] = []
	for t in toys:
		if int(t["node"]) == node:
			out.append(int(t["i"]))
	return out


func active_rooms() -> Array[int]:
	return W.active_rooms(fused, shard)


## agent 的血量 = 离 06:00 还剩几成（1 = 00:00，0 = 06:00 被抑制住）
func hp_frac() -> float:
	var done := (float(hour) + hour_t / hour_sec) / float(HOUR_MAX)
	return clampf(1.0 - done, 0.0, 1.0)


## 离 06:00 还剩多久，"05:12" 这样（游戏里的时分）
func time_left_text() -> String:
	var left := maxi(0, int(ceil((1.0 - (float(hour) + hour_t / hour_sec) / float(HOUR_MAX)) * float(HOUR_MAX) * 60.0)))
	return "%02d:%02d" % [int(left / 60), left % 60]


func time_text() -> String:
	var m := clampi(int(hour_t / hour_sec * 60.0), 0, 59)
	return "%02d:%02d" % [mini(hour, HOUR_MAX), m if hour < HOUR_MAX else 0]


func side_key(i: int) -> String:
	var t := toys[i]
	match int(t["side"]):
		Side.BOSS: return "BOSS_SIDE_BOSS"
		Side.PLAYER:
			match int(t["task"]):
				Task.ATTACK: return "BOSS_SIDE_ATTACK"
				Task.MOVE: return "BOSS_SIDE_MOVE"
				Task.DEPLOY: return "BOSS_SIDE_DEPLOY"
			return "BOSS_SIDE_PLAYER"
		_:
			return "BOSS_SIDE_BLOCK" if int(t["task"]) == Task.BLOCK else "BOSS_SIDE_DORMANT"


# ============================================================================
#  收场
# ============================================================================
## 输了：**直接跳**那一屏命令行输出（用户令「直接跳转一个命名输出并且闪烁」）。
## 只闪一下白、放一声碎裂，不放跳杀 —— "直接"。
func _fail(i: int, ap: int) -> void:
	if over:
		return
	over = true
	over_kind = "fail"
	game_over.emit("fail")
	FAIL.last = {"toy": String(W.TOYS[i]["key"]), "name": String(W.TOYS[i]["name"]),
			"ap": W.ap_key(ap), "time": time_text()}
	result = {"kind": "fail", "toy": String(W.TOYS[i]["key"]), "ap": ap, "hour": hour}
	if test_mode:
		return
	_play(S_BREAK, -2.0)
	_flash_out()


## 开场那一下白（用户令见 `S_THUNDER` 那段）。
##
## **黑直接切白，不渐变**：从 B2 黑屏过来前面是 2 秒纯黑，渐亮就读成"天亮了"，
## 硬切才读作"劈下来"。雷跟白**同一帧**起 —— 整屏白 = 近处劈的，近雷不隔秒数
## （远雷才是先闪后响）；雷的主爆本身在第 25 毫秒，前面那点是撕裂声。
##
## 层号跟 SCENE_FADE 同一档（80）：盖住值班室 / 监控 / 抬头 / 数码屏蔽（30），
## 输了那一下闪白（90）还在它上面。淡的过程中**吃鼠标**（同 SCENE_FADE 的理由：
## 画面还白着，看不见自己点了什么）。淡完自己收掉。
##
## 大小直接给视口尺寸，不靠 `set_anchors_preset` —— CanvasLayer 底下只设锚点的
## Control 放进 SubViewport（截图探针）里是 0x0（memory/godot-verify-loop）。
func _flash_in() -> void:
	var lay := CanvasLayer.new()
	lay.name = "open_flash"
	lay.layer = SCENE_FADE.LAYER
	add_child(lay)
	var r := ColorRect.new()
	r.name = "white"
	r.color = OPEN_WHITE
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.position = Vector2.ZERO
	r.size = Vector2(get_viewport().get_visible_rect().size)
	lay.add_child(r)
	open_voice = _play(S_THUNDER, THUNDER_DB)
	var tw := lay.create_tween()
	tw.tween_interval(OPEN_HOLD)
	tw.tween_property(r, "color:a", 0.0, OPEN_FADE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw.finished
	if is_instance_valid(lay):
		lay.queue_free()


func _flash_out() -> void:
	var lay := CanvasLayer.new()
	lay.name = "fail_flash"
	lay.layer = 90
	add_child(lay)
	var r := ColorRect.new()
	r.color = Color(0.86, 0.94, 1.0, 0.9)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r.position = Vector2.ZERO
	r.size = Vector2(get_viewport().get_visible_rect().size)
	lay.add_child(r)
	var tw := create_tween()
	tw.tween_property(r, "color", Color(0, 0, 0, 1), 0.45).set_trans(Tween.TRANS_EXPO)
	await tw.finished
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(FAIL_SCENE)


## 赢了：打光 agent 的时间（kill）/ 撑到 06:00（dawn）[假设]。界面出一块牌子，点一下回 B2。
func _win(kind: String) -> void:
	if over:
		return
	over = true
	over_kind = kind
	result = {"kind": kind, "hour": hour, "hp": hp_frac()}
	game_over.emit(kind)


## 赢了 -> 淡黑 -> 舆论结局（`boss_hud` 调：牌子亮 WIN_HOLD 秒自己走，点一下提前走）
func leave() -> void:
	if test_mode:
		return
	SCENE_FADE.play_out(self, 1.0)
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return
	get_tree().change_scene_to_file(WIN_SCENE)


## 探针用：一眼看清全局
func state() -> Dictionary:
	return {"hour": hour, "shard": shard, "fused": fused, "boss_room": boss_room,
			"hp": hp_frac(), "power": power, "blackout": blackout, "over": over,
			"kind": over_kind, "broken": broken.keys(), "hacking": hacking, "echo_left": echo_left,
			"shielded": shielded, "shield_hits": shield_hits, "shield_t": shield_t,
			"infect_next": infect_next.duplicate(), "infect_t": infect_t}
