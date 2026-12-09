"""
headless.py —— 无界面批量渲染

交互式 Blender 走 MCP 调用会被等待超时卡住（11 个房间要好几分钟），
所以批量渲染统一用这个脚本另起一个 blender -b 进程跑，GUI 那边照常用。

    D:/blender.exe -b --python art/script/headless.py -- cam
    D:/blender.exe -b --python art/script/headless.py -- cam cam06_west_hall cam08_east_hall
    D:/blender.exe -b --python art/script/headless.py -- office
    D:/blender.exe -b --python art/script/headless.py -- char niulai
    D:/blender.exe -b --python art/script/headless.py -- char wolf
    D:/blender.exe -b --python art/script/headless.py -- char cats cam01_stage
    D:/blender.exe -b --python art/script/headless.py -- monitor
    D:/blender.exe -b --python art/script/headless.py -- officechar niulai_adult
    D:/blender.exe -b --python art/script/headless.py -- jumpscare niulai
    D:/blender.exe -b --python art/script/headless.py -- jumpscare wolf
    D:/blender.exe -b --python art/script/headless.py -- jumpscare cats 0 8 15
    D:/blender.exe -b --python art/script/headless.py -- title
    D:/blender.exe -b --python art/script/headless.py -- phone
    D:/blender.exe -b --python art/script/headless.py -- tablet
    D:/blender.exe -b --python art/script/headless.py -- f2
    D:/blender.exe -b --python art/script/headless.py -- f2 mgr corw
    D:/blender.exe -b --python art/script/headless.py -- f4
    D:/blender.exe -b --python art/script/headless.py -- f4 preview
    D:/blender.exe -b --python art/script/headless.py -- f4 rack2 cell3
    D:/blender.exe -b --python art/script/headless.py -- f6
    D:/blender.exe -b --python art/script/headless.py -- f6 preview ceo chief
    D:/blender.exe -b --python art/script/headless.py -- f5
    D:/blender.exe -b --python art/script/headless.py -- f5 dream cine
    D:/blender.exe -b --python art/script/headless.py -- f4char
    D:/blender.exe -b --python art/script/headless.py -- f2eye
    D:/blender.exe -b --python art/script/headless.py -- fixroom
    D:/blender.exe -b --python art/script/headless.py -- fixanim
    D:/blender.exe -b --python art/script/headless.py -- icon
    D:/blender.exe -b --python art/script/headless.py -- flicker
    D:/blender.exe -b --python art/script/headless.py -- lookbackchar
    D:/blender.exe -b --python art/script/headless.py -- lookbackchar cow
    D:/blender.exe -b --python art/script/headless.py -- look_back
    D:/blender.exe -b --python art/script/headless.py -- officeturn
    D:/blender.exe -b --python art/script/headless.py -- officeturn preview
    D:/blender.exe -b --python art/script/headless.py -- b1pano
    D:/blender.exe -b --python art/script/headless.py -- b1pano preview
    D:/blender.exe -b --python art/script/headless.py -- home
    D:/blender.exe -b --python art/script/headless.py -- home preview
    D:/blender.exe -b --python art/script/headless.py -- b2
    D:/blender.exe -b --python art/script/headless.py -- roomfx          # 全景屋里会亮的东西在哪
    D:/blender.exe -b --python art/script/headless.py -- roomfx f5
    D:/blender.exe -b --python art/script/headless.py -- roomfx f6 ceo chief
    D:/blender.exe -b --python art/script/headless.py -- b2 preview
    D:/blender.exe -b --python art/script/headless.py -- ending
    D:/blender.exe -b --python art/script/headless.py -- ending preview
    D:/blender.exe -b --python art/script/headless.py -- ending cell
    D:/blender.exe -b --python art/script/headless.py -- ending anim       # 牢房的动态图层
    D:/blender.exe -b --python art/script/headless.py -- gate
    D:/blender.exe -b --python art/script/headless.py -- gate preview
    D:/blender.exe -b --python art/script/headless.py -- gate win
    D:/blender.exe -b --python art/script/headless.py -- gate sign
    D:/blender.exe -b --python art/script/headless.py -- gatecar
    D:/blender.exe -b --python art/script/headless.py -- gatecar near preview
    D:/blender.exe -b --python art/script/headless.py -- vent
    D:/blender.exe -b --python art/script/headless.py -- vent cam12_vent_nw
    D:/blender.exe -b --python art/script/headless.py -- boss
    D:/blender.exe -b --python art/script/headless.py -- boss preview
    D:/blender.exe -b --python art/script/headless.py -- boss office
    D:/blender.exe -b --python art/script/headless.py -- boss rooms 3 5
    D:/blender.exe -b --python art/script/headless.py -- opinion      # 舆论结局的报纸
    D:/blender.exe -b --python art/script/headless.py -- look_back 32   # 低采样试拍

角色 key 见 build_char.CHARS / build_jumpscare.CHARS：
niulai / cats(豹) / wolf(狼) / cow(牛妈妈，**只有她走风管 cam12..15**)。
回头看那间屋子的角色见 build_look_back_char.CHARS：snack(蛇) / cow(牛妈妈)。
省略角色时按各自模块的默认值（niulai）走，老命令照样能用。
"""

import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")

argv = sys.argv
args = argv[argv.index("--") + 1:] if "--" in argv else []
job = args[0] if args else "cam"
only = args[1:] or None

if job == "cam":
    import build_cam
    build_cam.build_all(do_render=True, do_save=True, only=only)
elif job == "char":
    # char <who> [房间...]  —— 不点名房间就渲这只角色走得到的那几间
    import build_char
    who = only[0] if only and only[0] in build_char.CHARS else None
    rooms = (only[1:] if who else only) or None
    build_char.build_all(who=who, only=rooms)
elif job == "officechar":
    # officechar <who> [left|right]  —— 角色**站在值班室门口**那两张
    # （2048x960 全景，跟 background_front 同一个画幅），之后跑
    #     python art/script/post_office_char.py <who>
    import build_office_char
    import build_char as _bc
    who = only[0] if only and only[0] in _bc.CHARS else None
    sides = (only[1:] if who else only) or None
    build_office_char.build_all(who=who, only=sides)
elif job == "jumpscare":
    # jumpscare <who> [帧号...]
    import build_jumpscare
    who = only[0] if only and only[0] in build_jumpscare.CHARS else None
    frames = (only[1:] if who else only) or None
    build_jumpscare.build_all(who=who, only=frames)
elif job == "f2eye":
    # f2eye              -> 2F 每间屋一张人眼高度的水平 360 度全景
    # f2eye mgr corw     -> 只渲点名的那几间
    import render_f2_eye
    render_f2_eye.build_all(only=only)
elif job == "fixanim":
    # fixanim          -> 维修室的动态背景：顶灯抽搐 + 门轻轻晃（24 帧）
    # fixanim preview  -> 四分之一大小低采样，只用来验节奏
    # 渲完跑：python art/script/post_fix_anim.py
    import build_fix_anim
    build_fix_anim.main(preview=bool(only and only[0] == "preview"))
elif job == "wolffix":
    # wolffix                 -> 四张全出：房间 / 狼抠图 / 狼抽搐 / 机器人视角
    # wolffix pov twitch      -> 只出点名的（简称见 render_wolf_fix.ALIAS）
    # wolffix preview [...]   -> 四分之一大小低采样，只用来看构图
    import render_wolf_fix
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    render_wolf_fix.main(preview=_pv, only=_only)

elif job == "wfixanim":
    # wfixanim          -> 3F 狼的维修室的动态背景：后墙那排机器的灯变色（16 帧）
    # wfixanim preview  -> 四分之一大小低采样，只用来看颜色
    # 渲完跑：python art/script/post_wolf_fix_anim.py
    import build_wolf_fix_anim
    build_wolf_fix_anim.main(preview=bool(only and only[0] == "preview"))

elif job == "b2":
    # b2          -> B2 顶级研发部那一大间，2560x1600 满屏底图
    # b2 preview  -> 640x400 低采样，只看构图
    # b2 turn     -> 中间那只牛来轻轻转一下的 12 帧（渲完跑 post_b2_turn.py）
    # b2 turn:0-3 -> 只渲其中几帧（一批一批开新进程，别在一个进程里从头渲到尾）
    # 渲完跑：python art/script/post_b2.py
    # b2 rects   -> 只打印热区矩形（录音机 / 中间那只牛来），不渲
    import build_b2
    build_b2.build_all(only=only, preview=bool(only and only[0] == "preview"))
elif job == "roomfx":
    # roomfx              -> 五层全扫（2F / 5F / 6F / 梦境 / B2）
    # roomfx f5           -> 只扫一层
    # roomfx f6 ceo chief -> 只扫某几间
    # **不渲染**，一间屋几秒。消费方是 code/room_anim.gd
    import export_room_fx
    if only and only[0] in export_room_fx.FLOORS:
        export_room_fx.build(only[0], only=(only[1:] or None))
    else:
        export_room_fx.build_all(only=only)
elif job == "ending":
    # ending                -> 牢房底图 + 炸药 + 笔记本电脑三样全出
    # ending cell           -> 只出牢房
    # ending anim [...]     -> 牢房的动态图层（差分三版 + 走廊过人的逐帧 + 坐标）
    #                          渲完跑 python art/script/post_cell_anim.py
    # ending preview [...]  -> 小尺寸低采样，只看构图
    # 渲完跑：python art/script/post_ending.py
    import build_ending
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    if _only and _only[0].startswith("door"):
        # ending door / ending door:0-5 -> 牢门打开的逐帧（贿赂出狱那一下）
        build_ending.build_cell_door(preview=_pv, only=_only)
    elif _only and _only[0] == "anim":
        # anim 后面还能再挑（notube / noexit / nomoon / pass / meta）
        build_ending.build_cell_anim(preview=_pv, only=(_only[1:] or None))
    else:
        build_ending.build_all(only=_only, preview=_pv)
elif job == "fixroom":
    # fixroom          -> 维修室的两张普通镜头照片（亮 / 停电），不是全景
    # fixroom preview  -> 四分之一大小低采样，只用来看构图
    import render_fix_room
    render_fix_room.main(preview=bool(only and only[0] == "preview"))
elif job == "f4":
    # f4                -> 4F 玩偶总装车间全部 21 间，2880x960 等距柱状全景
    # f4 rack2 cell3    -> 只渲点名的那几间
    # f4 preview [...]  -> 1/4 尺寸低采样，只看结构和门开在哪儿
    # f4 points [...]   -> 不渲，只重算门牌 / 补给按钮的全景坐标（几十秒）
    # 几何来自 floor4f_geom.py，内容在 f4_props.py
    import build_f4
    _pv = bool(only and only[0] == "preview")
    _pt = bool(only and only[0] == "points")
    _only = (only[1:] if (_pv or _pt) else only) or None
    build_f4.build_all(only=_only, preview=_pv, do_render=not _pt)
elif job == "f5":
    # f5                -> 5F 员工宿舍全部 21 间，2880x960 等距柱状全景
    # f5 dream cine     -> 只渲点名的那几间
    # f5 preview [...]  -> 1/4 尺寸低采样，只看结构和门开在哪儿
    # 几何来自 floor5f_geom.py，内容在 f5_props.py
    import build_f5
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    build_f5.build_all(only=_only, preview=_pv)
elif job == "f6":
    # f6                 -> 6F 高层工作室全部 13 间，2880x960 等距柱状全景
    # f6 ceo founder     -> 只渲点名的那几间
    # f6 preview [...]   -> 1/4 尺寸低采样，只看结构和门开在哪儿
    # 几何来自 floor6f_geom.py，内容在 f6_props.py；
    # 建模那台机器是**跟 5F 共用的**（build_f6 只是把数据换掉）
    import build_f6
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    build_f6.build_all(only=_only, preview=_pv)
elif job == "f6qa":
    # f6qa               -> 6F 全部 13 间「建但不渲」，量家具位置导出 JSON
    # f6qa ceo tea       -> 只量点名的那几间
    # 渲染图是从屋子正中往外看的，有一整类错误它天生看不见
    # （站在会议桌里 / 悬空 / 透明桌板只剩四条腿 / 空屋）。
    # 量完跑：python art/script/qa_plan.py   出平面图 + 报告
    import qa_f6
    qa_f6.run(only=(only or None))
elif job == "f4char":
    # f4char                 -> 豹拉的三段动画抠图（idle / walk / shock）
    # f4char idle walk       -> 只出点名的
    # f4char preview [...]   -> 半尺寸低采样
    # 渲完跑：python art/script/post_f4_char.py
    import build_f4_char
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    build_f4_char.build_all(only=_only, preview=_pv)
elif job == "f2":
    # f2                -> 2F 全部房间
    # f2 mgr corw       -> 只渲点名的那几间
    # 规范在 art/plan/2F_BUILD_SPEC.md
    import build_f2
    build_f2.build_all(only=only)
elif job == "phone":
    # phone  -> 牛来手机（2F 上代替监控平板的那台，1480x812）
    import build_phone
    build_phone.main()
elif job == "tablet":
    # tablet -> 横着的工用平板（1480x820，屏幕开口 1280x720）
    # 渲完还要跑一遍后期加丝印：python art/script/post_tablet.py
    import build_tablet
    build_tablet.main()
elif job == "title":
    import build_title
    build_title.main()
elif job == "icon":
    # icon              -> 软件图标（牛来，1024x1024）
    # icon portrait [who...] -> 自定义夜晚那一屏的头像（512x512）
    import build_icon
    if only and only[0] == "portrait":
        build_icon.portraits(only[1:] or None)
    else:
        build_icon.main()
elif job == "flicker":
    # flicker fan  -> 只重渲扇叶那 6 帧（亮度那 17 张跟它无关）
    import build_office_flicker
    if only and only[0] in ("fan", "powerout"):
        import build_office
        S = build_office.build()
        if only[0] == "fan":
            build_office_flicker.fan_pass(S)
        else:
            build_office_flicker.power_out_pass(S)
    else:
        build_office_flicker.main()
elif job == "look_back":
    # look_back [samples]  —— 回头看那半间屋子，出 room + window 两层
    import build_look_back
    n = int(only[0]) if only and only[0].isdigit() else 96
    build_look_back.render_all(samples=n)
elif job == "officeturn":
    # officeturn [preview]  —— 转身用的 360° 全景条（前半间 + 身后堆物间合成一间屋）
    # 渲完跑：python art/script/post_office_turn.py
    import build_office_turn
    build_office_turn.render_all(preview=bool(only and only[0] == "preview"))
elif job == "lookbackchar":
    # lookbackchar [who]  —— 回头看那间屋子里的角色，每只一张
    # 不给名字就是蛇（snack），跟老命令一致
    import build_look_back_char
    # lookbackchar [who] [帧数]  —— 帧数给 0 = 只渲静帧，用来快速试拍
    who = only[0] if only and not only[0].isdigit() else None
    rest = only[1:] if who else (only or [])
    nf = int(rest[0]) if rest and rest[0].isdigit() else None
    build_look_back_char.main(who=who, frames=nf)
elif job == "b1pano":
    # b1pano                 -> 梦境「你是牛来妈」的 15 张可漫游全景（11 房 + 4 风管）
    # b1pano preview [...]   -> 1/4 尺寸低采样，只看构图和眼高
    # b1pano cam02_dining    -> 只渲点名的
    # 渲完跑：python art/script/post_b1_pano.py
    import build_b1_pano
    _pv = bool(only and only[0] == "preview")
    _only = (only[1:] if _pv else only) or None
    build_b1_pano.build_all(only=_only, preview=_pv)
elif job == "home":
    # home            -> 「回家」那间学生宿舍，2880x960 等距柱状全景（底板）
    # home preview    -> 1/4 尺寸低采样，只看构图 / 摆位 / 曝光
    # home nolamp     -> 同一张，屋里两盏灯全关（灯光呼吸的图层用）
    # home gust       -> 一阵风：只渲窗户 + 窗帘那一块，逐帧（窗帘飘动的图层用）
    # home gust dry   -> 只算那一块的矩形和帧数，不渲 —— **先跑这个**
    # home gust peak  -> 整幅低清「静止 / 最猛」两张，相减看变化都在矩形里没有
    # home gust 0 39  -> 只渲点名的那几帧
    # 渲完跑：python art/script/post_home.py（底板 + 热点）
    #         python art/script/post_home_anim.py（图层 + parts.json）
    import build_home
    _o = only or []
    if "gust" in _o:
        _nums = [int(x) for x in _o if x.isdigit()]
        build_home.main_gust(preview="preview" in _o, dry="dry" in _o,
                             peak="peak" in _o, only=_nums or None)
    else:
        build_home.main(preview="preview" in _o, save="save" in _o,
                        variant=("nolamp" if "nolamp" in _o else "base"))
elif job == "cast":
    # cast            -> 角色表那七张全身立绘（720x1200 透明底），直接写进
    #                    2d/ui/os/cast/；渲完不用 post，脚本自己拷
    # cast sheet      -> 七只并排的小样，**只看朝向对不对**（谁转成了后脑勺）
    # cast <who>      -> 只渲一只（key 见 build_cast.CAST）
    import build_cast
    _sheet = bool(only and only[0] == "sheet")
    _who = only[0] if (only and only[0] in build_cast.CAST) else None
    build_cast.main(sheet=_sheet, only=_who)

elif job == "bossend":
    # bossend preview          -> 1/4 尺寸合成预览：车 + 警戒带 + 红蓝灯全开，只看摆位
    # bossend layout|plates|car|tape|depth [preview] [帧号...]
    #                          -> 老板结局门口那一场的各样图层（见 build_boss_end 文件头）
    # 先跑 python art/script/gen_boss_tex.py；渲完跑 python art/script/post_boss_end.py
    import build_boss_end
    _pv = bool(only and "preview" in only)
    _parts = [x for x in (only or []) if x in build_boss_end.PARTS]
    _fr = [int(x) for x in (only or []) if x.isdigit()] or None
    build_boss_end.main(_parts, preview_only=_pv, only=_fr)
elif job == "cop":
    # cop            -> 老板结局里踱步的警察：8 个朝向 x (走 16 帧 + 站 1 帧) x 两遍光
    # cop preview    -> 只渲两个姿势，看长什么样
    # 渲完跑：python art/script/post_boss_end.py
    import build_cop
    build_cop.main(preview=bool(only and "preview" in only))
elif job == "boss":
    # boss [preview] [office | rooms [1..6] [new] | variant k v | sheet]  -> agent 牛来 boss 战：扭曲的代码空间（值班室 + 120 间屋）
    # 先跑 python art/script/gen_codespace_tex.py；渲完跑 python art/script/post_boss.py
    import build_boss_room
    build_boss_room.build_all(only=only, preview=bool(only and "preview" in only))
elif job == "opinion":
    # opinion [preview]  -> 舆论结局那张报纸（先跑 python art/script/gen_newspaper_tex.py；渲完跑 python art/script/post_opinion.py）
    import build_newspaper
    build_newspaper.build_all(only=only, preview=bool(only and "preview" in only))
elif job == "promooffice":
    # promooffice [staff|manager] [preview]  -> 升职恭喜页底图：2F 员工办公室 / 经理办公室（灯全开、人眼机位）
    # 渲完跑：python art/script/post_promo_office.py
    import build_promo_office
    _k = [a for a in (only or []) if a in ("staff", "manager")]
    build_promo_office.main(kinds=(_k or None), preview=bool(only and "preview" in only))
elif job == "bossoffice":
    # bossoffice [preview]  -> 老板结局后半：6F CEO 办公室的清晨（灯灭 / 灯亮两张）+ 铭牌四角
    # 渲完跑：python art/script/post_boss_end.py
    import build_boss_office
    build_boss_office.main(preview=bool(only and "preview" in only))
elif job == "gate":
    # gate            -> 牛来科技门口，2880x1800 单张透视图（主菜单的背景）
    # gate win        -> 同一张，只把会亮灭的那几格窗熄掉（动态图层用）
    # gate sign       -> 同一张，只把门头招牌灭掉（招牌闪烁用）
    # gate preview    -> 1/4 尺寸低采样，只看构图 / 摆位 / 曝光（可跟 win/sign 连用）
    # **渲之前先跑** python art/script/gen_gate_sign.py（招牌贴图）
    # 渲完跑：python art/script/post_gate.py（底板）+ post_gate_anim.py（图层）
    # gate dark       -> 同一张，楼断电（自爆结局的图层用）
    # gate fire       -> 同一张，断电 + 整栋楼在烧（同上）
    import build_gate
    _v = "base"
    for _k in ("win", "sign", "dark", "fire"):
        if only and _k in only:
            _v = _k
    build_gate.main(preview=bool(only and "preview" in only),
                    save=bool(only and "save" in only), variant=_v,
                    points_only=bool(only and "points" in only))
elif job == "firefx":
    # firefx [flame|boom|smoke] [preview]  -> Mantaflow 火 / 爆炸 / 烟的序列帧
    # 渲完跑：python art/script/post_fire_fx.py
    import build_fire_fx
    _nm = [x for x in (only or []) if x in build_fire_fx.SIMS] or None
    build_fire_fx.main(_nm, preview=bool(only and "preview" in only))
elif job == "gatecar":
    # gatecar near|far [preview]  -> 那辆开过去的车，逐帧渲画面底下那一条带
    # 不给车道就两条都渲。渲完跑 python art/script/post_gate_anim.py
    import build_gate
    _pv = bool(only and "preview" in only)
    _lanes = [x for x in (only or []) if x in build_gate.CAR_LANES] \
        or list(build_gate.CAR_LANES)
    # 数字参数 = 只渲那几帧（试拍 / 补渲）
    _only = [int(x) for x in (only or []) if x.isdigit()] or None
    for _ln in _lanes:
        build_gate.main_car(_ln, preview=_pv, dry=bool(only and "dry" in only),
                            save=bool(only and "save" in only), only=_only)
elif job == "vent":
    # vent [名字...]  —— 通风管道里的 4 个机位
    import build_vent
    build_vent.build_all(only=only or None)
elif job == "monitor":
    import build_monitor
    build_monitor.main()
elif job == "office":
    exec(open(r"D:/godot/project/exp/art/script/render_office.py",
              encoding="utf-8").read())
else:
    print("未知任务:", job)
