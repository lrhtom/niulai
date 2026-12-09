"""
render_office.py —— 把 office.blend 渲成一整套变体 + 遮罩通道

输出到 art/render/office/：
    room.png            门开、走廊灯关       ← 底图
    blackout.png        断电，只剩应急灯
    v_left_closed.png   左门关（整幅）
    v_right_closed.png  右门关（整幅）
    v_left_light.png    左走廊灯开（整幅）
    v_right_light.png   右走廊灯开（整幅）
    m_left_door.png     左门板的 alpha 遮罩（房间做 holdout，被墙挡住的部分会被扣掉）
    m_right_door.png    右门板的 alpha 遮罩

整幅图 + 遮罩交给 art/script/post_office.py 合成成 texture/office/ 里的叠加层。
不在 Blender 里直接出叠加层，是因为"门关上"同时会改变走廊的漏光和地面的影子，
拿整幅图去 diff / 套遮罩，比硬渲一个孤立的门板真实得多。

在 Blender 里跑：
    exec(open(r"D:/godot/project/exp/art/script/render_office.py", encoding="utf-8").read())
"""

import importlib
import sys

sys.path.insert(0, r"D:/godot/project/exp/art/script")
import _lib
importlib.reload(_lib)
from _lib import *          # noqa: F403
import build_office
importlib.reload(build_office)


def _alpha(on):
    sc = bpy.context.scene
    sc.render.film_transparent = on
    sc.render.image_settings.color_mode = "RGBA" if on else "RGB"


def _holdout(collection, on):
    for o in collection.all_objects:
        if hasattr(o, "is_holdout"):
            o.is_holdout = on


def run():
    S = build_office.build()
    room, lights, emg = S["room"], S["lights"], S["emergency"]
    D, H = S["doors"], S["halls"]

    def only(doors=(), halls=(), room_lights=True):
        show(room, True)
        show(lights, room_lights)
        show(emg, True)          # 应急灯自带电池，任何情况都亮
        for k, g in D.items():
            show(g, k in doors)
        for k, g in H.items():
            show(g, k in halls)

    # ---- 整幅变体
    _alpha(False)
    only()
    render("office/room")

    only(doors=("left",))
    render("office/v_left_closed")

    only(doors=("right",))
    render("office/v_right_closed")

    only(halls=("left",))
    render("office/v_left_light")

    only(halls=("right",))
    render("office/v_right_light")

    # 断电：房间灯全灭，只剩应急灯那点绿。
    # 台灯灯管是 room 里的 mesh，不跟 room_lights 一起关，得单独按下去 ——
    # 不然这一张里全屋漆黑、桌上杵着一根亮着的灯管。
    only(room_lights=False)
    build_office.lamp_emit(0.0)
    render("office/blackout")
    build_office.lamp_emit(1.0)

    # ---- 门板遮罩：房间设 holdout，门板挡不住的地方自动被扣掉
    only()
    _alpha(True)
    # **除了门板，别的全部 holdout**（2026-08-30 修）。
    #
    # 原来只 holdout 了 room —— 因为 720 那个画幅里除了房间就只有门板。
    # 画幅加高到 960 之后，天花那两条灯带和桌上的风扇叶进了画面，
    # 它们在 lights / emergency / rotor 这几个集合里、没被扣掉，于是遮罩的
    # alpha 横跨整幅；gen_door_anim 按 alpha 包围盒裁出来的卷帘条
    # 从 359 宽炸到 1516 宽。
    for _g in (room, lights, emg, S["rotor"]):
        _holdout(_g, True)
    for _k, _g in H.items():
        _holdout(_g, True)
    for side in ("left", "right"):
        for k, g in D.items():
            show(g, k == side)
        render("office/m_%s_door" % side)
    for _g in (room, lights, emg, S["rotor"]):
        _holdout(_g, False)
    for _k, _g in H.items():
        _holdout(_g, False)
    _alpha(False)
    only()

    print("[render_office] 全部变体完成")
    print("[render_office] door rects:", build_office.door_rects())
    save_blend("office/office")


run()
