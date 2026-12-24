#!/usr/bin/env python3
"""`env.sh edit` in a real terminal — run: python3 scripts/tests/env/test_env_edit.py

Starts the real command on a pty against a throwaway file, answers its
questions, then checks both the file and everything that reached the screen.
"""

from __future__ import annotations

import os
import pty
import re
import select
import sys
import tempfile
import time
from pathlib import Path

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[2])]  # here, scripts/
import env_catalog as cat  # noqa: E402
import env_tui as tui  # noqa: E402
from env_testlib import REPO, check, run  # noqa: E402

HIDDEN, VISIBLE, MENU = "value (hidden): ", "new value: ", "(Enter to finish): "


def drive(env: Path, args: list[str], steps: list[tuple[str, str]]) -> tuple[int, str]:
    """Send each answer once its prompt shows; return (exit code, whole screen)."""
    pid, fd = pty.fork()
    if pid == 0:
        os.environ.update(INSIDEOUT_ENV_FILE=str(env), TERM="xterm")
        os.execv(str(REPO / "scripts" / "env.sh"), ["env.sh", "edit", *args])
    screen, seen, deadline = "", 0, time.time() + 30
    pending, typing = list(steps), b""
    while time.time() < deadline:
        if typing:               # in pieces: a pty's buffers are small, so one
            os.write(fd, typing[:64])       # big write would block both sides
            typing = typing[64:]
        if select.select([fd], [], [], 0 if typing else 0.2)[0]:
            try:
                got = os.read(fd, 65536)
            except OSError:      # Linux raises when the child closes the terminal
                got = b""
            if not got:
                break
            screen += got.decode(errors="replace")
        # A hidden prompt is redrawn as it is typed, so the next prompt only
        # counts on a line after the last answer.
        line = screen.find("\n", seen) if seen else 0
        if pending and not typing and line >= 0 and screen.find(pending[0][0], line) >= 0:
            seen = len(screen)
            typing = pending.pop(0)[1].encode()
    else:
        os.kill(pid, 9)
    check(f"every prompt was reached (left: {[p for p, _ in pending]}, screen: {screen[-300:]!r})", not pending)
    os.close(fd)             # first: macOS holds an exiting child until then
    _, status = os.waitpid(pid, 0)
    return os.waitstatus_to_exitcode(status), screen


def scratch(d: str, text: str = "") -> Path:
    env = Path(d) / "scratch.env"
    if text:
        env.write_text(text)
    return env


def t_menu_sets_the_ai_group_and_never_shows_the_key():
    with tempfile.TemporaryDirectory() as d:
        env = scratch(d)
        key = "sk-test-" + "Z9" * 900     # longer than macOS's 1024-byte line limit
        code, screen = drive(env, [], [
            (MENU, "3\n"), (HIDDEN, key + "\n"),
            (HIDDEN, "https://ai.example.test/v1\n"), (VISIBLE, "some-model\n"),
            (VISIBLE, "\n"), (VISIBLE, "\x04"), (MENU, "\n")])
        vals = cat.parse_env_file(env)
        check("exit 0", code == 0)
        check("long key saved whole", vals.get("INSIDEOUT_LLM_API_KEY") == key)
        check("address saved", vals.get("INSIDEOUT_LLM_BASE_URL") == "https://ai.example.test/v1")
        check("model saved", vals.get("INSIDEOUT_LLM_MODEL") == "some-model")
        check("Enter leaves a setting alone", "INSIDEOUT_LLM_SCHEMA" not in vals)
        check("neither secret reached the screen", "Z9Z9" not in screen and "ai.example" not in screen)
        check("a new file starts from the skeleton", "This file is the SCHEMA" in env.read_text())
        check("file is chmod 600", env.stat().st_mode & 0o777 == 0o600)


def t_direct_name_keeps_clears_and_generates():
    with tempfile.TemporaryDirectory() as d:
        env = scratch(d, "GITHUB_TOKEN=old-token\nINSIDEOUT_LLM_MODEL=m\n")
        drive(env, ["github_token"], [(HIDDEN, "half\x1b")])
        check("Esc keeps the old value", cat.parse_env_file(env)["GITHUB_TOKEN"] == "old-token")
        drive(env, ["github_token"], [(HIDDEN, "line-one\nline-two\nline-three\n")])
        check("a multi-line paste is refused",
              cat.parse_env_file(env)["GITHUB_TOKEN"] == "old-token")
        drive(env, ["github_token"], [(HIDDEN, "abé\x7f\x7fc\n")])
        check("backspace removes whole characters",
              cat.parse_env_file(env)["GITHUB_TOKEN"] == "ac")
        drive(env, ["llm_model"], [(VISIBLE, "-\n")])
        check("- clears", "INSIDEOUT_LLM_MODEL" not in cat.parse_env_file(env))
        _, screen = drive(env, ["jwt"], [(HIDDEN, "g\n")])
        made = cat.parse_env_file(env)["INSIDEOUT_JWT_SECRET"]
        check("g generates 64 hex characters", bool(re.fullmatch(r"[0-9a-f]{64}", made)))
        check("and does not print them", made not in screen)


def t_bad_value_is_reported_and_unknown_name_refused():
    with tempfile.TemporaryDirectory() as d:
        env = scratch(d, "A=1\n")
        _, screen = drive(env, ["schema"], [(VISIBLE, "openai\n")])
        check("a schema the server rejects is named", "FAIL: INSIDEOUT_LLM_SCHEMA" in screen)
        code, screen = drive(env, ["nonsense"], [])
        check("unknown name exits 2", code == 2 and "No setting matches" in screen)


def t_find_and_groups():
    groups = tui.grouped(REPO)
    check("every group has settings", all(groups.values()))
    check("the key is the first AI question", groups["AI coach"][0].name == "INSIDEOUT_LLM_API_KEY")
    check("'ai' is the coach, not every MAIL setting", tui.find(REPO, "ai") == groups["AI coach"])
    check("an exact name beats a partial one",
          [v.name for v in tui.find(REPO, "INSIDEOUT_GH_PRIVATE_KEY")] == ["INSIDEOUT_GH_PRIVATE_KEY"])
    check("numbers outside the menu match nothing", not tui.find(REPO, "0") and not tui.find(REPO, "99"))


raise SystemExit(run(globals()))
