#!/usr/bin/env python3
"""通过 pty 驱动 `install.sh tools`, 校验 TUI 渲染/回车确认/选择回传。

用法: python3 tests/tui_pty_check.py
失败时退出码非 0 并打印原因; 无 pty 支持时退出码 2 (调用方按跳过处理)。
"""

import fcntl
import os
import pty
import re
import select
import struct
import shutil
import sys
import tempfile
import termios
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def fail(msg):
    print("FAIL: " + msg, file=sys.stderr)
    sys.exit(1)


def wait_for(fd, buf, needle, timeout):
    """等到输出里出现 needle，传 None 时读到 pty 关闭。"""
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if needle is not None and needle.encode() in buf:
            return True
        ready, _, _ = select.select([fd], [], [], 0.2)
        if ready:
            try:
                data = os.read(fd, 65536)
            except OSError:
                return needle is None
            if not data:
                return needle is None
            buf.extend(data)
    return False


def main():
    with tempfile.TemporaryDirectory(prefix="joe-tui-") as tmpdir:
        check_tools(tmpdir)


def check_tools(tmpdir):
    home = os.path.join(tmpdir, "home")
    os.makedirs(home)
    bindir = os.path.join(tmpdir, "bin")
    os.makedirs(bindir)
    for name in ("bash", "dirname", "readlink", "env", "stty", "dd", "mktemp", "rm", "head"):
        os.symlink(shutil.which(name), os.path.join(bindir, name))
    code = os.path.join(bindir, "code")
    with open(code, "w") as fh:
        fh.write('#!/usr/bin/env bash\nprintf "%s\\n" "$*" >> "$HOME/probes"\nprintf "1.2.3\\n"\n')
    os.chmod(code, 0o755)
    stub = os.path.join(tmpdir, "stub_devtools.sh")
    with open(stub, "w") as fh:
        fh.write('#!/usr/bin/env bash\nprintf "STUB_ARGS %s\\n" "$*"\n')
    os.chmod(stub, 0o755)

    env = dict(
        HOME=home,
        PATH=bindir,
        DEVTOOLS_SCRIPT=stub,
        TERM="xterm-256color",
        LC_ALL="C.UTF-8",
    )

    try:
        pid, fd = pty.fork()
    except OSError as exc:  # 无 pty 支持
        print("SKIP: pty 不可用 (%s)" % exc, file=sys.stderr)
        sys.exit(2)

    if pid == 0:
        os.chdir(ROOT)
        os.execvpe("bash", ["bash", "install.sh", "tools"], env)

    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 30, 100, 0, 0))

    buf = bytearray()
    exited = False
    try:
        if not wait_for(fd, buf, "Enter:确认", 5):
            fail("工具菜单未就绪: " + repr(buf[-200:]))
        os.write(fd, b"a")  # 全选
        if not wait_for(fd, buf, "已选:", 5):
            fail("全选未生效: " + repr(buf[-200:]))
        os.write(fd, b"\r")  # 回车确认
        # 读到 pty 关闭，等待最后一次绘制和安装参数完整写出。
        if not wait_for(fd, buf, None, 5):
            fail("按回车后 TUI 未退出: " + repr(buf[-200:]))
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline:
            child, status = os.waitpid(pid, os.WNOHANG)
            if child:
                exited = True
                if status != 0:
                    fail("工具菜单异常退出: " + repr(buf[-200:]))
                break
            time.sleep(0.01)
        out = buf.decode("utf-8", "replace")
    finally:
        os.close(fd)
        if not exited:
            # 子进程可能在上面的检查之后立刻退出; 这时 kill 会抛 ProcessLookupError
            try:
                os.kill(pid, 9)
            except ProcessLookupError:
                pass
            os.waitpid(pid, 0)

    if "开发工具安装器" not in out:
        fail("TUI 界面未渲染到终端 (可能被命令替换捕获)")
    if "Node.js LTS" not in out:
        fail("TUI 组件列表为空 (检查 stty size / 分页计算)")
    if not exited:
        fail("按回车后 TUI 未退出 (Enter 按键未被识别)")
    if "\x1b[?25h" not in out:
        fail("退出后未恢复光标 (输出缺少 ESC[?25h)")
    with open(os.path.join(home, "probes")) as probes:
        if probes.read().splitlines() != ["--version"] or out.count("v1.2.3") < 2:
            fail("重绘菜单时应复用同一次版本探测")

    match = re.search(r"STUB_ARGS (.*)", out)
    if not match:
        fail("选择结果未回传给安装器: " + repr(out[-200:]))
    args = match.group(1).split()
    if any("\x1b" in a for a in args):
        fail("ANSI 控制符泄漏进了安装参数")
    if not all(re.fullmatch(r"--[a-z]+", a) for a in args):
        fail("非法的安装参数: %r" % args)
    if "--node" not in args or "--vscode" in args:
        fail("全选时应包含 node 并跳过已装的 VS Code")

    print("OK: TUI 渲染 %d 字节, 参数=%s" % (len(out), " ".join(args)))


if __name__ == "__main__":
    main()
