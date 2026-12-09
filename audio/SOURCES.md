# 音效来源与许可登记

本文件跟 `art/lib/LICENSES.md` 一个作用：**每下一个素材，同一次操作里就登记**，
别攒着以后补。约定见 memory/art-asset-folders.md。

原件在 `art/lib/audio/<pack>/`（工程区，不进游戏）；挑中的才处理进
`audio/{sfx,ui,ambience,jumpscare,music}/`。全部文件清单见
`art/lib/audio/_inventory.txt`。

| 包 | 来源 | 许可 | 下载日期 | 文件数 | 用途 |
|---|---|---|---|---|---|
| interface-sounds | https://kenney.nl/assets/interface-sounds | CC0 1.0 | 2026-08-27 | 100 | 界面音：页签切换、按钮按下、确认/取消 |
| ui-audio | https://kenney.nl/assets/ui-audio | CC0 1.0 | 2026-08-27 | 52 | 界面音补充：滴答、开关、面板反馈 |
| impact-sounds | https://kenney.nl/assets/impact-sounds | CC0 1.0 | 2026-08-27 | 130 | 撞击/闷响：卷帘门到位、重物落地 |
| sci-fi-sounds | https://kenney.nl/assets/sci-fi-sounds | CC0 1.0 | 2026-08-27 | 73 | 电子嗡鸣、伺服、扫描 —— 平板和监控用得上 |
| digital-audio | https://kenney.nl/assets/digital-audio | CC0 1.0 | 2026-08-27 | 63 | 数字故障音、噪点爆音 —— 切画面的干扰 |
| bigsoundbank | https://bigsoundbank.com | CC0（逐条页面核过） | 2026-08-30 | 16 | 门口对讲机来电铃 + 手持对讲机（Midland G7）按键/开机/底噪 + 电话挂机 |
| user | 用户自己下的（见下方 ⚠️） | **待确认** | 2026-09-04 | 5 | 维修室关灯/跳闸、连线接上、开锁、回声探测、**4F 电击** |
| （自制） | `art/script/gen_car_sound.py` 合成 | 自有，无第三方素材 | 2026-09-08 | 2 | 首页那辆车驶过的声音（`car_pass_l2r/r2l.wav`），左右声像扫是烤进文件里的 |
| （自制） | `art/script/gen_balloon_sfx.py` 合成 | 自有，无第三方素材 | 2026-09-12 | 1 | 4F **吸氧**那一下的气球吹动声 `audio/sfx/balloon_fill.ogg`（3 秒、**无缝循环**、峰值 -13 dBFS）。用户令 2026-09-12「吸氧添加气球吹动音效」。三层：气流（700~5000 Hz 带通噪声）+ 橡胶（320/540/880 Hz 三条窄谐振，**没有这层就是一条纯风声、听着像漏气不像吹气球**）+ 身子（150 Hz 以下）。「越吹越紧」不烤进文件，由 `f4_fill.gd` 按氧气抬 `pitch_scale`（0.92 -> 1.12）—— 烤进去就只有一种长度。细节见 FLOOR4.md「六之五」 |
| （自制） | `art/script/gen_breath_sfx.py` 合成 | 自有，无第三方素材 | 2026-09-12 | 1 | 4F 的**喘气** `audio/sfx/breath.ogg`（10 秒、5 口气、**无缝循环**、峰值 -13 dBFS）。用户令 2026-09-12「喘气音效引入」「氧气低的时候声音慢慢放大（实际上是一直在放只是音量是 0」——所以它**整层从进场放到离场**，只有音量跟着氧气走（`f4_floor.breath_at()`），不在 `Global` 那两张场景白名单里。包里一条呼吸都没有，而这一层的人是**背着气瓶**的，该响的是调节器里的气流不是嗓子：带通噪声 + 包络就够。细节见 FLOOR4.md「六之四」 |
| （自制） | `art/script/gen_engine_starter.py` 合成 | 自有，无第三方素材 | 2026-09-11 | 3 | 制作引擎「默认素材」里的跳杀尖叫 / 6 点钟声 / 主菜单底音（`engine_web/starter/sounds/`），见文末那一节 |
| （自制） | `art/script/gen_ending_sfx.py` 合成 | 自有，无第三方素材 | 2026-09-09 | 2 | 两个结局那两声：`audio/ending/police_siren.wav`（警笛，**能无缝循环**）、`audio/ending/explosion.wav`（爆炸）、`audio/ending/fire.wav`（楼烧着的火声，**能无缝循环**，2026-09-10 自爆结局改实时 3D 时加的）。2026-09-10 老板结局又加两条：`audio/ending/police_arrive.wav`（警车开到楼下刹停）、`audio/ending/car_door.wav`（警察下车关门）。2026-09-11 agent 牛来 boss 战开场加一条：`audio/ending/thunder.wav`（近雷：撕裂 + 主爆 + 一阵一阵的滚雷，7 秒）。2026-09-12 烟花加三条：`audio/sfx/firework_1..3.wav`（炸裂 + 闷响 + 一串火星噼啪 + 回声，`art/script/gen_firework_sfx.py`，**这三条压到 -13 dBFS 那条线上**）。**不压到 -13 dBFS 那条线上** —— `quiet_sfx.py` 的 SKIP_DIRS 里有 `ending/` |

CC0 1.0 可商用、免署名。这里登记是为了自查来源，不是许可要求。

「自制」那两行是**脚本合成的**，不是任何素材包里的：`art/lib/audio/` 五个包
里一条汽车声都没有，而首页只要"由远及近再远去"这一件事，拿 numpy 二十行
（宽带噪 + 发动机基频 + 多普勒 + 距离衰减 + 等功率声像）就够，
比再下一个包、再核一次许可省事。改参数重跑那个脚本即可。

> ## ⚠️ `user` 这一包的许可**还没核**（2026-09-04）
>
> `art/lib/audio/user/` 里这几个文件是用户从 `~/Downloads/` 给过来的，
> 不是脚本抓的，**来源页和许可条款没有留痕**：
>
> | 原件 | 成品 |
> |---|---|
> | `hisound-power-outage-451574.mp3` | `audio/sfx/lights_off.mp3` |
> | `emilianodleon-button-ui-sound-effect-395762.mp3` | `audio/ui/wire_link.mp3` |
> | `freesound_community-door-lock-98655.mp3` | `audio/sfx/lock_click.mp3` |
> | `freesound_community-echo-105584.mp3` | `audio/sfx/echo_ping.mp3` |
> | `dragon-studio-electric-discharge-386160.mp3` | `audio/sfx/shock_zap.mp3` |
> | `pantoman-flashlight-click-1-487810.mp3` | `audio/sfx/flash_click.mp3` |
> | `b8d62def-346c-4e1e-9a04-7301b9b814e6.wav`（2026-09-10，人声 "ai can replace human, human cannot replace ai"） | `audio/ending/agent_voice.wav`（原件直接拷） |
> | `data_pion-sfx17-break-338375.mp3`（2026-09-10，碎裂声） | `audio/ending/agent_break.mp3`（原件直接拷） |
> | `freesound_community-goodresult-82807.mp3`（2026-09-12，一小段「干得好」的号角） | `audio/ui/freesound_community-goodresult-82807.mp3`（**用户自己拷进来的，文件名没动**） |
>
> `good_result` 那条是**四屏结算页**的成功音（`code/result_sfx.gd`：值班撑到 06:00 / 兼职干成了）。
> 文件名带 `freesound_community-`，看着像 Pixabay 上那个搬运账号，**但来源页没留痕**，
> 跟这一包里其余几条一样待核。
>
> 中间两条是 B2 那只 agent 牛来的黑屏演出用的（`code/floor_b2/agent_void.gd`）。
> 人声那条是一个 uuid 文件名，**看不出是录的、合成的还是下的**；碎裂声同上面那批
> 一样是 Pixabay 的命名格式，同样没核页面。
>
> 文件名都是 `<作者>-<标题>-<数字ID>` 这个形式，跟 Pixabay 的下载命名对得上
> （`freesound_community` / `dragon-studio` 在 Pixabay 上确实都有这么一个号），
> 但**没有核过页面就不能当结论写**。
>
> 上架前必须补：来源 URL + 许可原文，填进上表那一行。核不过就换素材 ——
> 别让来路不明的文件跟着 CC0 那批一起分发。

**Kenney 之外为什么又加了 BigSoundBank**：Kenney 音频类一共 13 个包
（casino-audio / digital-audio / impact-sounds / interface-sounds / music-jingles /
rpg-audio / sci-fi-sounds / ui-audio / voiceover-pack 等），**一个电话/对讲机类的都没有**。
BigSoundBank 逐条标 CC0、免注册、有直链，抓取脚本是 `art/script/fetch_bigsoundbank.py`
（它会**逐条回页面核许可**再下载，核不过就跳过）。
原件元数据（页面 URL + 许可原文 + 标题）留在 `art/lib/audio/bigsoundbank/_meta.json`。

## 还缺的（免 key 的 CC0 源里没有对口素材）

| 需要 | 用在哪 | 时长要求 |
|---|---|---|
| 卷帘门金属滚动 + 到位闷响 | 左右门开关 | 9 帧，60Hz 下约 150ms |
| 平板举起/放下的伺服声 | 监控平板 | 0.38s / 0.30s，见 cam.gd |
| CCTV 雪花底噪（可循环） | 监控画面常驻 | 循环 |
| 日光灯嗡鸣 + 地下室房间底噪 | 办公室常驻 | 循环 |
| 跳杀尖啸 | toy1.jumpscares() | 0.667s + 0.4s 定格 |
| 整点报时 / 6 点收工钟 | Global.hour_changed | 一次性 |
| 低电量警告 | 电量见底 | 一次性/循环 |

## 成品对照表

`audio/` 里每个文件是从 `art/lib/audio/` 的哪个原件来的。全部 CC0 1.0。
时长是解析 Ogg granule 量出来的，不是估的。

| 成品 | 时长 | 原件 | 用途 |
|---|---|---|---|
| `audio/ui/tab_switch.ogg` | 43 ms | interface-sounds/select_001 | 左屏页签 ALL DATA / HOW TO PLAY 切换 |
| `audio/ui/btn_hover.ogg` | 23 ms | interface-sounds/tick_001 | 按钮悬停，极短的一下 |
| `audio/ui/btn_press.ogg` | 100 ms | interface-sounds/click_001 | 通用按钮按下 |
| `audio/ui/btn_confirm.ogg` | 290 ms | interface-sounds/confirmation_001 | 结算屏 RETRY NIGHT |
| `audio/ui/btn_back.ogg` | 64 ms | interface-sounds/back_001 | 返回 / 取消 |
| `audio/ui/btn_error.ogg` | 165 ms | interface-sounds/error_001 | 点了没用的东西 |
| `audio/ui/type_1.ogg` | 60 ms | ui-audio/click2（压到 -13 dBFS，增益 -11.9 dB） | 进值班室前那一页的**打字声**（`code/night_card.gd`，用户令 2026-09-13「并且有打字的声音」）。三颗轮着随机挑、音高抖 ±7%；退格那几下音高压到 0.84 |
| `audio/ui/type_2.ogg` | 40 ms | ui-audio/click4（压到 -13 dBFS，增益 -12.7 dB） | 同上 |
| `audio/ui/type_3.ogg` | 40 ms | ui-audio/click5（压到 -13 dBFS，增益 -11.1 dB） | 同上 |
| `audio/sfx/door_close.ogg` | 532 ms | sci-fi-sounds/doorClose_000 | 卷帘门放下（动画 9 帧，声音可以更长，尾音继续） |
| `audio/sfx/door_open.ogg` | 532 ms | sci-fi-sounds/doorOpen_000 | 卷帘门升起 |
| `audio/sfx/door_thud.ogg` | 168 ms | impact-sounds/impactMetal_heavy_000 | 门到位的金属闷响，168ms ≈ 9 帧动画时长 |
| `audio/sfx/cam_up.ogg` | 380 ms | interface-sounds/maximize_006 | 备用：只给上翻用的 380ms 版，当前没接 |
| `audio/sfx/cam_up_down.ogg` | 297 ms | ui-audio/switch11 | 平板翻转，上下共用这一个（cam.gd 的 S_FLIP） |
| `audio/sfx/cam_switch.ogg` | 20 ms | interface-sounds/glitch_001 | 切摄像头的瞬间干扰，20ms |
| `audio/sfx/cam_switch_alt.ogg` | 139 ms | interface-sounds/scratch_001 | 切摄像头备选，更粗糙 |
| `audio/sfx/step_concrete_1.ogg` | 106 ms | impact-sounds/footstep_concrete_000 | 玩偶脚步（混凝土） |
| `audio/sfx/step_concrete_2.ogg` | 108 ms | impact-sounds/footstep_concrete_001 | 同上，轮换用 |
| `audio/sfx/step_concrete_3.ogg` | 113 ms | impact-sounds/footstep_concrete_002 | 同上，轮换用 |
| `audio/sfx/torch_on.ogg` | 37 ms | ui-audio/click4 | 手电筒按下（按住才亮，见 look_back.gd） |
| `audio/sfx/torch_off.ogg` | 94 ms | ui-audio/click1 | 手电筒松开，回弹那一下，比按下轻 |
| `audio/sfx/power_warn.ogg` | 123 ms | interface-sounds/bong_001 | 低电量提示 |
| `audio/sfx/power_out.ogg` | 784 ms | digital-audio/lowDown | 电量见底、系统掉电 |
| `audio/ambience/room_tone.ogg` | 5000 ms | sci-fi-sounds/spaceEngineLow_000 | 值班室底噪，5 秒可循环 |
| `audio/ambience/monitor_hum.ogg` | 5000 ms | sci-fi-sounds/computerNoise_002 | 显示器/机柜嗡鸣，5 秒可循环 |
| `audio/ambience/cam_static.ogg` | 5000 ms | sci-fi-sounds/computerNoise_000 | 监控画面雪花底噪，5 秒可循环 |
| `audio/jumpscare/niulai.ogg` | 4290 ms | **用户自备**（`niulai.m4a` 转的，来源待用户补） | 牛来的跳杀声。`toy1.gd` / `power_out.gd` 传 key `niulai`。也是 `JUMPSCARE_FALLBACK`，不过 2026-09-08 起十处跳杀全都传了自己的 key，兜底路走不到 |
| `audio/jumpscare/mama_niulai.ogg` | 1990 ms | **用户自备**（`mama_niulai.m4a` 转的，来源待用户补） | 牛来妈的跳杀声。`mama_caw.gd` 和 `dream/dream_floor.gd` 传 key `mama`。**2026-09-08 从 `mama_miulai` 改名过来**（原文件名把 niulai 拼成了 miulai，用户令里写的是 `mama_niulai.ogg`） |
| `audio/jumpscare/niulai_father.mp3` | 1320 ms | **用户自备**（直接给的 mp3，来源待用户补） | 牛来爸的跳杀声。`cow_father.gd` 传 key `father`。**留 mp3 不转 ogg** —— Godot 4 读得了，转一道只会掉质量 |
| `audio/jumpscare/cat.mp3` | 1880 ms | **用户自备**（直接给的 mp3，来源待用户补） | 豹拉的跳杀声。`cats.gd` 传 key `cat`。**文件被提过一倍**（用户令「源头上大小提升一倍」）：原件峰值 -15.9 dBFS 是六条里最闷的，+6 dB 之后 -10.2；原件留在 `art/lib/audio/user/cat_jumpscare_original.mp3`，要回退直接拷回来 |
| `audio/jumpscare/wolf.mp3` | 2270 ms | **用户自备**（直接给的 mp3，来源待用户补） | 狼的跳杀声，三处共用：`wolf.gd`（值班室）/ `floor3/f3_wolf.gd`（巡逻）/ `floor3/wolf_fix.gd`（机体里），都传 key `wolf`。**2026-09-09 用户换过一版**（3.19s -> 2.27s）。峰值 -18.7 dBFS，仍然是六条里最闷的一条（比提过之后的豹拉还小 8.5 dB），要不要也提一倍等用户定 |
| `audio/jumpscare/snake.mp3` | 1910 ms | **用户自备**（直接给的 mp3，来源待用户补） | 蛇的跳杀声。`floor2/snack.gd` 传 key `snake`。峰值 0.0 dBFS，已经顶格，别再加 |
| ~~`audio/jumpscare/_placeholder_screech.ogg`~~ | — | digital-audio/zap1 | **2026-09-08 用户删了**，换成上面两条真录音。原先是全作八处跳杀共用的占位音 |
| `audio/sfx/intercom_ring.ogg` | 2400 ms | bigsoundbank/intercom_ringtone_3 | 便条来电铃，**可循环**：响 660ms + 静音补到 2.4s 一轮。间隔烤进音频而不是用 Timer，见 `art/script/make_intercom.py` |
| `audio/sfx/intercom_answer.ogg` | 220 ms | bigsoundbank/wt_keypad_tones（低音 + 高音） | 便条接听音，657Hz -> 1950Hz **上行**两声 = 接通。跟挂断音同源反向 |
| `audio/sfx/intercom_hangup.ogg` | 220 ms | bigsoundbank/wt_keypad_tones（第 13 段 + 第 1 段） | 便条挂断音，1950Hz -> 657Hz **下行**两声 = 结束。同一台对讲机自己的按键音，不跟铃声串设备 |
| `audio/sfx/lights_off.mp3` | 1848 ms | user/hisound-power-outage-451574（**原件直接拷，没处理**） | 2F 维修室**关灯**那一下（fix_room_light.gd 的 S_OFF）。跳闸式的下坠嗡鸣，**只在开->关 响，开灯不响**（用户令） |
| `audio/ui/wire_link.mp3` | 96 ms | user/emilianodleon-button-ui-sound-effect-395762（**原件直接拷**） | 维修六关里**五关的通用操作音**（`fix_tasks/_base.gd` 的 `S_TAP`，用户令 2026-09-04）：总电线接上一根 / 通风机转 90 度 / 水循环转 90 度 / 网络加减一格 / 监控线路每涨 1%。门禁锁不用它，见下一行。2026-09-12 起 agent boss 战里**指挥玩偶那五颗键**也用它（`boss/boss_monitor.gd` 的 `S_CLICK`，用户令）；同日起 **4F 充电**也用它（`floor4/f4_fill.gd` 的 `S_PW`，用户令「充电添加wire_link.mp3」——每 0.25 秒响一记，不按格响，理由见 FLOOR4.md「六之五」）。三处都是 0 dB |
| `audio/sfx/seal_crack.mp3` | 220 ms | **从 `audio/ending/agent_break.mp3` 截的**（`art/script/gen_seal_sfx.py`，2.60~2.82 秒那一记独立爆响 + 首尾淡入淡出 + 压到 -13 dBFS） | agent boss 战：玩家每按一下空格砸代码封印（数码屏蔽）响一声（用户令 2026-09-12「agent_break截出一段用来当玩家突破代码封印的音效」）。版权跟原件同一条 |
| `audio/ambience/code_flow.ogg` | 24 s | （自制）`art/script/gen_codeflow_bgm.py` 合成，自有、无第三方素材 | agent boss 战那一屏的背景音（用户令 2026-09-12「boss战背景音效使用代码流」）：底噪 + 数据流 + 一格格的字粒 + 换行的啾，**无缝循环**；在 `Global.CODE_FLOW_SCENES` 白名单里。当天试过一条用户给的现成素材，用户说「改回之前的」，用回这一条 |
| `audio/sfx/echo_ping.mp3` | 1056 ms | user/freesound_community-echo-105584（**原件直接拷**） | **三个场景的回声探测共用**（用户令 2026-09-04）：值班室风管探测（yunque_detect.gd）、2F 维修室音波探测键（floor2/snack.gd）、3F 空格回声（floor3/f3_echo.gd）；2026-09-11 起 agent boss 战的云雀回声（boss/boss_fight.gd）也用它。只在真的放出去那一下响；没买 / 冷却中 / 被手机挡下都不响 |
| `audio/sfx/flash_click.mp3` | 12.2 KB | user/pantoman-flashlight-click-1-487810（**原件直接拷，没处理**） | 4F 的**闪光灯**（floor4/f4_flash.gd 的 `S_CLICK`，用户令 2026-09-04）。按空格爆闪那一下的机械咔哒 —— **只在真闪出去时响**：充电中、没电都不响，不然玩家分不出"没充好"和"没电了" |
| `audio/sfx/lock_click.mp3` | 816 ms | user/freesound_community-door-lock-98655（**原件直接拷**） | 门禁锁那关**开一颗锁**（locks.gd 的 S_LOCK）。**六关里唯一不用 `S_TAP` 的** —— 它的动作是"开锁"不是"计一次数"。30 颗一颗一声；点快了会互相截断，正好是"哗啦一排开过去" |
| `audio/sfx/virus_pop_1..3.wav` | 460 ms | （自制）`art/script/gen_virus_pop_sfx.py` 合成，自有、无第三方素材 | 3F 狼的维修室里**打爆病毒**那一声像素爆破（用户令 2026-09-12「第3夜里面狼修理室打爆病毒会有像素爆破的声音」，`floor3/wolf_pov.gd` 的 `POP_SFX`，复音播放器随机挑一条 + 变调 0.94~1.08）。照红白机 2A03 的做法：下行方波「啵」+ 15 位 LFSR 噪声按帧降时钟 + 短周期 LFSR 碎块，音量 4 位按 1/60 秒一档。包里没有像素味儿的爆炸（sci-fi 的 explosionCrunch 是录的科幻爆炸）。**文件峰值 -13 dBFS**，代码里不加减 |

| `audio/sfx/cell_door_open.mp3` | 5.12 s | **user/jail_open.mp3**（用户 2026-09-12 给的，**原件一个字节没动**；来源 / 许可**待用户补**） | 牢房**贿赂出狱**那一下开门（`ending/prison.gd` 的 `S_DOOR`，用户令「牢房开门使用这个音效」）。立体声 44.1k，峰值 -9.2 dBFS，代码里给 `volume_db = -3.8` 补到天花板 -13 —— **不重编码**（mp3 有损，而 quiet_sfx 自己的规矩是不到 3 dB 不值得重编码，这条正好差 3.8 压在边界上）。动作集中在前 1.3 秒（对上 1.6 秒的开门动画），后面是混响尾：淡黑开始时 -21 dBFS、换场景时 -53 dBFS，切掉的时候已经听不见了。**换掉的那一条**是我拼的（`art/script/gen_cell_door_sfx.py`：lock_click 当锁栓 + 合成的金属呻吟 + door_close 的瞬态当撞限位），脚本留着当备份，要用回去跑 `python art/script/gen_cell_door_sfx.py --force` |

带 `_placeholder_` 前缀的是占位，等真素材到位要换掉。

## 2026-09-08：全部音效**统一压过一次音量**

用户令「将全部音效声音过大的声音文件直接变小声」。做法和判据写在
`art/script/quiet_sfx.py` 的文件头，要点：

* 压的判据是「**在游戏里**多响」= 文件峰值 + 代码里那个 `volume_db`，
  不是「文件本身多响」。脚步文件峰值 -0.9 但播的时候是 -7，实际只有 -7.9。
* 天花板 **-13 dBFS**，这个数取自**界面悬停音** —— 那颗是用户自己按耳朵
  调过的（很轻的素材 +10 dB），实际峰值 -12.9。等于"全部音效对齐到那颗
  已经调好的按钮音"。
* 29 个文件重新编码（ogg 走 `-q:a 7`，mp3 保码率，wav 无损），
  压幅 3.1 ~ 13.0 dB。低于 3 dB 的不动 —— 为一两个 dB 换一次有损代际损失不划算。
* **没动**：底噪 room_tone（衬底，播的时候 -18，本来就在线下）、
  主菜单音乐 gate.mp3（音乐不按音效的尺子量）、跳杀（设计上就是最响的一下）、
  以及本来就够小的车流 / echo_ping / lights_off / wire_link / 电梯那几条。
* 顺带修掉一处**削顶**：`toy1.gd` 的成年牛来提示音拿脚步 +4 dB 播，
  配 -0.9 的峰值本来会顶到 +3.1 dBFS。文件压下来之后它自然落回 -2.9，
  那个常量不用动。
* 原件全量备份在项目外（本次会话的 scratchpad `audio_bak/`）。
  重跑 `python art/script/quiet_sfx.py`（不带 `--write`）是**幂等**的：
  已经压过的会全部报"已经够小"。

## 2026-09-11：制作引擎的「默认素材」（每个新作品自带一份）

用户令「生成一些默认素材 每个项目创建都自带这些素材」。声音那 14 条在
`engine_web/starter/sounds/`，由 `art/script/gen_engine_starter.py` 生成，
**会跟着玩家做的网页游戏一起分发**，所以只收两种来源：

* **CC0 的**（上表 Kenney / BigSoundBank 那几包）：关门 = sci-fi-sounds/doorClose_000，
  开关灯 = ui-audio/switch3，撞门 = impact-sounds/impactMetal_heavy_000（这三条从
  `art/lib/audio/` 原件压到 -13 dBFS）；举放监控 / 切机位 / 断电 / 点击 = 上面成品表里
  那几条原样拷；电话铃 = intercom_ring 只留响的 0.72 秒；雪花 = cam_static 切 0.4 秒；
  底噪 / 嗡嗡声 = room_tone / monitor_hum 压到 -18 dBFS（网页运行时按 0.6 倍播，照原件放比关门还吵）。
* **脚本合成的**：跳杀尖叫、6 点钟声、主菜单底音（上表「自制」那一行）。

**本作的跳杀人声（`audio/jumpscare/*`）故意没放进去**：它们来源还没核（上面那条 ⚠️），
不能让来路不明的文件跟着别人的作品走。图那一半用的是本作自己的渲染图 + 项目自带的
Fusion Pixel 字体（OFL 1.1，`art/lib/font/`）画的字图。
