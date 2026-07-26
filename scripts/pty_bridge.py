#!/usr/bin/env python3
"""
PTY bridge: run Cursor `agent` with normal Terminal scrolling,
accept Esc+SNAP injects via state/pending-inject.txt.

Important: never send Esc then a payload starting with '[' — that becomes
an ANSI CSI sequence (ESC [ …) and the TUI eats it.
"""

from __future__ import annotations

import errno
import fcntl
import os
import pty
import select
import signal
import struct
import sys
import termios
import time
import tty
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STATE = ROOT / "state"
PENDING = STATE / "pending-inject.txt"
METHOD = STATE / "inject.method"
PID_FILE = STATE / "bridge.pid"
TTY_FILE = STATE / "agent.tty"
LOG = STATE / "bridge.log"
BUSY = STATE / "inject.busy"


def log(msg: str) -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{time.strftime('%H:%M:%S')} {msg}\n")


def write_state() -> None:
    STATE.mkdir(parents=True, exist_ok=True)
    METHOD.write_text("pty\n", encoding="utf-8")
    PID_FILE.write_text(str(os.getpid()) + "\n", encoding="utf-8")
    try:
        TTY_FILE.write_text(os.ttyname(sys.stdin.fileno()) + "\n", encoding="utf-8")
    except OSError:
        TTY_FILE.write_text("unknown\n", encoding="utf-8")


def set_winsize(fd: int) -> None:
    try:
        cols, rows = os.get_terminal_size(sys.stdin.fileno())
    except OSError:
        cols, rows = 80, 24
    packed = struct.pack("HHHH", rows, cols, 0, 0)
    try:
        fcntl.ioctl(fd, termios.TIOCSWINSZ, packed)
    except OSError:
        pass


def kill_child(pid: int, sig: signal.Signals) -> None:
    """Signal agent process group (best-effort), then the pid itself."""
    try:
        os.killpg(pid, sig)
    except (ProcessLookupError, PermissionError, OSError):
        try:
            os.kill(pid, sig)
        except ProcessLookupError:
            pass


def main() -> int:
    if not sys.stdin.isatty():
        print("whipunish: run-agent must be in a real Terminal tab", file=sys.stderr)
        return 1

    write_state()
    PENDING.unlink(missing_ok=True)
    BUSY.unlink(missing_ok=True)
    log("bridge start")

    workspace = os.environ.get("WHIPUNISH_WORKSPACE", "").strip()
    if not workspace:
        wp = STATE / "workspace"
        workspace = wp.read_text(encoding="utf-8").strip() if wp.exists() else str(ROOT)
    workspace = str(Path(workspace).resolve())

    print(
        "whipunish: PTY bridge ready\n"
        f"         workspace: {workspace}\n"
        f"         snap: {ROOT}/scripts/snap.sh\n"
        "         Ctrl+C stops generation; Ctrl+C twice exits",
        file=sys.stderr,
    )

    pid, master = pty.fork()
    if pid == 0:
        # Own process group so SIGINT from the bridge reaches the whole agent tree.
        try:
            os.setsid()
        except OSError:
            pass
        os.chdir(workspace)
        os.execvp("agent", ["agent", "--workspace", workspace, *sys.argv[1:]])

    set_winsize(master)

    def on_winch(_sig: int, _frame: object) -> None:
        set_winsize(master)
        try:
            os.kill(pid, signal.SIGWINCH)
        except ProcessLookupError:
            pass

    signal.signal(signal.SIGWINCH, on_winch)
    # Host tty is raw (no ISIG). Still ignore stray SIGINT on the bridge.
    signal.signal(signal.SIGINT, signal.SIG_IGN)

    old = termios.tcgetattr(sys.stdin.fileno())
    try:
        tty.setraw(sys.stdin.fileno())
        return loop(pid, master)
    finally:
        termios.tcsetattr(sys.stdin.fileno(), termios.TCSADRAIN, old)
        try:
            os.close(master)
        except OSError:
            pass
        METHOD.write_text("dead\n", encoding="utf-8")
        BUSY.unlink(missing_ok=True)
        log("bridge exit")


class Injector:
    """Non-blocking: Esc stop → wipe prompt → type SNAP → Enter.

    Do NOT send Ctrl+C — in Cursor Agent that begins the exit flow.
    """

    def __init__(self) -> None:
        self.payload: str | None = None
        # 0 Esc, 1 wait, 2 wipe, 3 wait, 4 type, 5 wait, 6 Enter, 7 cooloff
        self.phase = 0
        self.due = 0.0

    @property
    def busy(self) -> bool:
        return self.payload is not None

    def arm(self, payload: str) -> None:
        if payload.startswith("["):
            payload = "SNAP " + payload.lstrip("[")
        self.payload = payload
        self.phase = 0
        self.due = 0.0
        BUSY.write_text("1\n", encoding="utf-8")

    def cancel(self) -> None:
        self.payload = None
        self.phase = 0
        self.due = 0.0
        BUSY.unlink(missing_ok=True)

    def tick(self, master: int, now: float) -> None:
        if self.payload is None:
            return

        if self.phase == 0:
            os.write(master, b"\x1b")  # Esc — stop generation only
            self.phase = 1
            self.due = now + 0.55
            log("phase0 Esc (no Ctrl+C)")
            return

        if self.phase == 1 and now >= self.due:
            # Ink prompt honors Backspace; Ctrl+U does not.
            os.write(master, b"\x7f" * 6000)
            self.phase = 2
            self.due = now + 0.25
            log("phase1 wipe")
            return

        if self.phase == 2 and now >= self.due:
            assert self.payload is not None
            os.write(master, self.payload.encode("utf-8"))
            self.phase = 3
            self.due = now + 0.12
            log(f"phase2 typed ({len(self.payload)} chars)")
            return

        if self.phase == 3 and now >= self.due:
            # Separate Enter from text so the TUI commits the submit.
            os.write(master, b"\r")
            log("phase3 Enter")
            # Keep busy long enough for the model to start/finish the SNAP reply.
            # Queued flicks must not Esc mid-answer (looks like eternal Thinking).
            self.phase = 4
            self.due = now + 4.0
            return

        if self.phase == 4 and now >= self.due:
            self.payload = None
            self.phase = 0
            BUSY.unlink(missing_ok=True)
            log("inject idle")
            return


def loop(pid: int, master: int) -> int:
    stdin = sys.stdin.fileno()
    inj = Injector()
    last_ctrl_c = 0.0
    ctrl_c_hits = 0

    while True:
        now = time.monotonic()
        timeout = 0.05
        if inj.busy and inj.phase in (1, 2, 3, 4):
            timeout = max(0.01, min(0.05, inj.due - now))

        try:
            r, _, _ = select.select([stdin, master], [], [], timeout)
        except (InterruptedError, select.error):
            continue

        if PENDING.exists() and not inj.busy:
            try:
                text = PENDING.read_text(encoding="utf-8").strip().splitlines()[0]
            except OSError:
                text = ""
            PENDING.unlink(missing_ok=True)
            if text:
                inj.arm(text)
        elif PENDING.exists() and inj.busy:
            # Drop late snaps instead of stacking Esc→SNAP on top of a reply.
            PENDING.unlink(missing_ok=True)
            log("dropped pending inject (busy)")

        inj.tick(master, time.monotonic())

        if stdin in r:
            data = os.read(stdin, 8192)
            if not data:
                try:
                    os.kill(pid, signal.SIGHUP)
                except ProcessLookupError:
                    pass
                break

            # Ctrl+C: stop generation. Host is raw, so we must deliver SIGINT
            # ourselves — writing \x03 alone is unreliable for Cursor Agent.
            if b"\x03" in data:
                now = time.monotonic()
                if now - last_ctrl_c < 1.6:
                    ctrl_c_hits += 1
                else:
                    ctrl_c_hits = 1
                last_ctrl_c = now

                inj.cancel()
                PENDING.unlink(missing_ok=True)
                os.write(master, b"\x03")
                kill_child(pid, signal.SIGINT)
                log(f"user Ctrl+C (hit={ctrl_c_hits})")

                if ctrl_c_hits >= 2:
                    log("second Ctrl+C — exiting agent")
                    kill_child(pid, signal.SIGTERM)
                    time.sleep(0.2)
                    kill_child(pid, signal.SIGKILL)
                    break

                # Drop other bytes bundled with Ctrl+C this read.
                data = data.replace(b"\x03", b"")
                if not data:
                    continue

            # Esc while injecting: let user cancel the staged SNAP.
            if b"\x1b" in data and inj.busy and inj.phase < 3:
                inj.cancel()
                log("user Esc — cancelled inject")

            os.write(master, data)

        if master in r:
            try:
                data = os.read(master, 8192)
            except OSError as e:
                if e.errno == errno.EIO:
                    break
                raise
            if not data:
                break
            os.write(sys.stdout.fileno(), data)

        wpid, status = os.waitpid(pid, os.WNOHANG)
        if wpid == pid:
            return (
                os.waitstatus_to_exitcode(status)
                if hasattr(os, "waitstatus_to_exitcode")
                else (status >> 8)
            )

    try:
        wpid, status = os.waitpid(pid, 0)
    except ChildProcessError:
        return 130
    return (
        os.waitstatus_to_exitcode(status)
        if hasattr(os, "waitstatus_to_exitcode")
        else (status >> 8)
    )


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except KeyboardInterrupt:
        raise SystemExit(130)
