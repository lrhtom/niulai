# -*- coding: utf-8 -*-
"""
gdlock.py —— **同一时刻只让一个 Godot 进程碰这个工程**

    python art/script/gdlock.py -- <随便什么命令行>

    例：
    python art/script/gdlock.py -- D:/destop/Godot_v4.7.1-stable_win64.exe \
        --path D:/godot/project/exp --headless --import
    python art/script/gdlock.py -- python art/script/run_isolated.py \
        res://art/script/promo/_probe_xxx.tscn --headless

## 为什么要这个

`.godot/` 那套导入缓存（`imported/`、`uid_cache.bin`、`global_script_class_cache.cfg`）
是**整个工程一份**的。两个 Godot 同时跑 `--import`、或者一个在导入另一个在跑探针，
轻则探针读到半截的 `.import`，重则缓存写坏 —— 表现是"某张图突然加载不出来"、
"某个 class_name 突然找不到"，而且**下一次单跑又好了**，极难查。

2026-09-12 同时开了好几路干活（动态背景那一轮），必须串起来。

## 怎么串的

`art/script/.godot.lock` 这个文件本身就是锁：用 `O_CREAT|O_EXCL` 原子创建，
创得出来 = 拿到锁。里面写 pid + 时间 + 命令，方便卡住的时候知道是谁占着。

**过期自动抢**：超过 STALE 秒（进程崩了没删锁）就当没人占着，直接抢过来。
Godot 导入几千个资源最久见过一两分钟，探针最长的十几秒，STALE 给 15 分钟够宽。

等锁的时候每 POLL 秒试一次，超过 WAIT_MAX 秒还拿不到就**照样跑**（并打一行警告）——
锁是为了少踩坑，不是为了把活卡死。
"""
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LOCK = os.path.join(HERE, ".godot.lock")

STALE = 15 * 60.0        ## 锁多久算过期（持锁进程崩了）
POLL = 2.0               ## 等锁的重试间隔
WAIT_MAX = 30 * 60.0     ## 最多等多久，超了就硬跑
SAY = 30.0               ## 等锁的时候最多隔多久吭一声（换人了随时吭）


def _stale() -> bool:
    try:
        return (time.time() - os.path.getmtime(LOCK)) > STALE
    except OSError:
        return True


def _grab(cmd) -> bool:
    """原子地试着拿锁。拿到返回 True"""
    try:
        fd = os.open(LOCK, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
    except FileExistsError:
        return False
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write("pid %d\n%s\n%s\n" % (os.getpid(), time.strftime("%Y-%m-%d %H:%M:%S"), " ".join(cmd)))
    return True


def _who() -> str:
    try:
        with open(LOCK, encoding="utf-8") as f:
            return f.read().strip().replace("\n", " | ")
    except OSError:
        return "<读不到>"


def _run(argv) -> int:
    """跑子进程，**自己接管它的输出再原样打出来**。

    不能直接 `subprocess.call`：Windows 上的 Godot 是 GUI 子系统的 exe，
    它靠 `AttachConsole(ATTACH_PARENT_PROCESS)` 找一个控制台来写，
    **绕开继承来的 stdout 句柄**。直接从 bash 跑得到输出，套一层 python
    就一个字都收不到（2026-09-12 踩过：探针明明跑完了，日志是空的）。

    工程里的 `run_isolated.py` 也是这么办的（`capture_output=True` 再转打）。
    这儿用 Popen 边读边打，长任务能看见进度。
    """
    pr = subprocess.Popen(argv, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT)
    with pr.stdout:
        for raw in iter(pr.stdout.readline, b""):
            sys.stdout.write(raw.decode("utf-8", "replace"))
            sys.stdout.flush()
    return pr.wait()


def main() -> int:
    argv = sys.argv[1:]
    if argv and argv[0] == "--":
        argv = argv[1:]
    if not argv:
        print(__doc__)
        return 2

    held = False
    t0 = time.time()
    said = ""
    said_at = 0.0
    while time.time() - t0 < WAIT_MAX:
        if _grab(argv):
            held = True
            break
        if _stale():
            print("[gdlock] 锁过期了（%s），抢过来" % _who(), flush=True)
            try:
                os.remove(LOCK)
            except OSError:
                pass
            continue
        # **换人了或者隔了 SAY 秒才吭一声** —— 每 2 秒打一行的话，
        # 等三分钟就是 90 行刷屏，把真正的输出顶没了
        who = _who()
        now = time.time()
        if who != said or now - said_at > SAY:
            print("[gdlock] 等锁… 占着的是：%s" % who, flush=True)
            said, said_at = who, now
        time.sleep(POLL)
    if not held:
        print("[gdlock] 等了 %.0f 分钟还没拿到锁，不等了，直接跑" % (WAIT_MAX / 60.0), flush=True)

    try:
        return _run(argv)
    finally:
        if held:
            try:
                os.remove(LOCK)
            except OSError:
                pass


if __name__ == "__main__":
    sys.exit(main())
