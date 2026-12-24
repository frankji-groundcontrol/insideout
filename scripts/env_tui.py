#!/usr/bin/env python3
"""Question-and-answer editor for the root .env — `scripts/env.sh edit`.

    env.sh edit            a short menu of groups; pick one, answer its questions
    env.sh edit ai         go straight to a group
    env.sh edit model      go straight to every setting whose name contains that
    env.sh edit --list     every variable and its state, no terminal needed

Each answer is saved as soon as it is given. Which variables exist, what they
mean and what state they are in comes from env_catalog.py; whether a value is
usable comes from `env.sh check`. A secret is decided by variable NAME, is
never printed, and is typed as `*`.
"""

from __future__ import annotations

import os
import re
import secrets
import select
import shutil
import subprocess
import sys
import termios
import textwrap
from pathlib import Path

try:
    import readline  # noqa: F401  arrow keys while typing a visible value
except ImportError:
    pass

sys.path.insert(0, str(Path(__file__).resolve().parent))
import env_catalog as cat  # noqa: E402

MARK = {"missing": "!", "placeholder": "~", "unset": "·", "default": "=", "set": "✓"}

#: Menu groups; a variable joins the first pattern its name matches, so the
#: last one catches everything else.
GROUPS = (
    ("Database", r"^DATABASE_"),
    ("Sign-in secret", r"JWT_SECRET"),
    ("AI coach", r"_(LLM|AI)_"),
    ("Email", r"_MAIL_|PUBLIC_URL"),
    ("GitHub", r"GITHUB|_GH_"),
    ("Docker", r"^POSTGRES_|^(SERVER|CLIENT)_PORT$"),
    ("Server", r""),
)


def grouped(root: Path) -> dict[str, list[cat.Var]]:
    """Every variable by menu group, in the order .env.example lists them."""
    order = [name for name, *_ in cat.parse_skeleton(root / ".env.example")]
    rank = {name: i for i, name in enumerate(order)}
    out: dict[str, list[cat.Var]] = {label: [] for label, _ in GROUPS}
    for v in sorted(cat.build(root), key=lambda v: rank.get(v.name, len(rank))):
        out[next(label for label, rx in GROUPS if re.search(rx, v.name))].append(v)
    return out


def find(root: Path, query: str) -> list[cat.Var]:
    """A menu number, the start of a group's name, or any part of a setting's."""
    groups, q = grouped(root), query.strip().lower()
    labels = list(groups)
    if q.isdigit():
        return groups[labels[int(q) - 1]] if 1 <= int(q) <= len(labels) else []
    for label in labels:
        if label.lower().startswith(q):
            return groups[label]
    every = [v for vs in groups.values() for v in vs]
    return ([v for v in every if v.name.lower() == q]
            or [v for v in every if q in v.name.lower()])


def group_state(vs: list[cat.Var]) -> str:
    todo = [v.name for v in vs if v.status in ("missing", "placeholder")]
    if todo:
        return "! needs " + ", ".join(todo)
    n = sum(v.status == "set" for v in vs)
    return f"✓ {n} set" if n else "· nothing set (optional)"


def now(v: cat.Var) -> str:
    """The current value in words; never a secret's value."""
    if v.placeholder:
        return "still the placeholder, needs a real value"
    if v.value:
        return "set (hidden)" if v.secret else v.value
    return "not set" + (f" (example: {v.example})" if v.example else "")


def help_text(v: cat.Var) -> str:
    """The English half of the bilingual comment above the variable."""
    return re.split(r"[\u3000-\u9fff\uff00-\uffef]", v.comment, maxsplit=1)[0].rstrip(" /")


def read_hidden(prompt: str) -> str:
    """Read one secret, echoing `*`. Esc or a multi-line paste returns "".

    Not getpass: it shows nothing at all, so a paste looks like it failed, and
    macOS cuts a line-mode read at 1024 bytes, shorter than a private key.
    """
    fd = sys.stdin.fileno()
    saved = termios.tcgetattr(fd)
    raw = termios.tcgetattr(fd)
    raw[3] &= ~(termios.ICANON | termios.ECHO | termios.IEXTEN)
    buf, shown = bytearray(), 0
    try:
        termios.tcsetattr(fd, termios.TCSAFLUSH, raw)   # before the prompt shows
        print(prompt, end="", flush=True)
        while True:
            ch = os.read(fd, 1)
            if ch == b"\n":
                break
            if ch in (b"", b"\x04"):
                raise EOFError
            if ch == b"\x1b":                            # Esc, or an arrow key
                termios.tcflush(fd, termios.TCIFLUSH)
                print("\n  cancelled", end="")
                return ""
            if ch in (b"\x7f", b"\b"):
                while buf and buf.pop() & 0xC0 == 0x80:  # a whole UTF-8 character
                    pass
            elif ch >= b" ":
                buf += ch
            stars = min(len(buf.decode(errors="ignore")), 40)   # stay on one line
            if stars != shown:
                print(f"\r\x1b[K{prompt}{'*' * stars}", end="", flush=True)
                shown = stars
        rest = b""
        while select.select([fd], [], [], 0.05)[0]:
            rest += os.read(fd, 4096)
        if rest.strip():     # else the other lines would answer the next questions
            print("\n  that was more than one line, so nothing was saved", end="")
            return ""
        return buf.decode(errors="replace")
    finally:
        print()
        termios.tcsetattr(fd, termios.TCSADRAIN, saved)


def ask(root: Path, v: cat.Var, position: str) -> None:
    width = min(shutil.get_terminal_size().columns - 2, 88)
    print(f"\n{v.name}  {position}{'  required' if v.required else ''}")
    for line in textwrap.wrap(help_text(v), width - 2, max_lines=3, placeholder=" …"):
        print(f"  {line}")
    print(f"  now: {now(v)}")
    jwt = v.name == "INSIDEOUT_JWT_SECRET"
    if jwt:
        print("  type g to generate one (everyone signed in will have to sign in again)")
    value = (read_hidden("  new value (hidden): ") if v.secret
             else input("  new value: ")).strip()
    if not value:
        return
    env = cat.env_path(root)
    if not env.exists():                     # keep the skeleton's comments and order
        shutil.copyfile(root / ".env.example", env)
        env.chmod(0o600)
    if value == "-":
        cat.clear_var(root, v.name)
        print("  cleared")
        return
    cat.set_var(root, v.name, secrets.token_hex(32) if jwt and value == "g" else value)
    print("  saved")


def walk(root: Path, vs: list[cat.Var]) -> None:
    """Ask about each variable; Ctrl-D leaves early with earlier answers kept."""
    print("\nEnter keeps the current value, - clears it, Ctrl-D goes back.")
    try:
        for i, v in enumerate(vs, 1):
            ask(root, v, f"({i} of {len(vs)})")
    except EOFError:
        print()


def problems(root: Path) -> list[str]:
    """What `env.sh check` objects to; it is the one judge of valid values."""
    if not cat.env_path(root).exists():
        return []
    got = subprocess.run([str(root / "scripts" / "env.sh"), "check"], cwd=root,
                         capture_output=True, text=True)
    return [ln for ln in got.stdout.splitlines() if ln.startswith(("FAIL:", "warn:"))]


def menu(root: Path) -> None:
    while True:
        print(f"\nInsideOut settings, saved in {cat.env_path(root)}\n")
        groups = grouped(root)
        todo = [v.name for vs in groups.values() for v in vs
                if v.status in ("missing", "placeholder")]
        for i, (label, vs) in enumerate(groups.items(), 1):
            print(f"  {i}  {label:<16} {group_state(vs)}")
        for line in problems(root):
            if not any(name in line for name in todo):   # already marked "needs"
                print(f"\n  {line}")
        try:
            query = input("\nNumber, or part of a setting's name (Enter to finish): ").strip()
        except EOFError:
            print()
            return
        if not query:
            return
        found = find(root, query)
        if found:
            walk(root, found)
        else:
            print(f"\nNo setting matches {query!r}.")


def render_rows(root: Path) -> list[str]:
    """Every variable and its state as plain text, for `--list`."""
    vars_ = cat.build(root)
    rows = [cat.summary(vars_)]
    for v in vars_:
        rows.append(f"{MARK[v.status]} {v.status:<11} {v.name:<29} "
                    f"{v.display()[:26]:<28} "
                    f"{'required' if v.required else 'optional':<9} "
                    f"{','.join(v.components) or 'server'}")
    return rows


def main() -> int:
    # The skeleton always comes from the repo; which .env is read and written is
    # decided by env_catalog.env_path, which honours INSIDEOUT_ENV_FILE.
    root = Path(__file__).resolve().parent.parent
    query = " ".join(sys.argv[1:])
    if query == "--list":
        print("\n".join(render_rows(root)))
        return 0
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print("env.sh edit needs a terminal; use `./scripts/env.sh edit --list` "
              "for a non-interactive view.", file=sys.stderr)
        return 2
    try:
        if query:
            found = find(root, query)
            if not found:
                print(f"No setting matches {query!r}; see `./scripts/env.sh edit --list`.",
                      file=sys.stderr)
                return 2
            walk(root, found)
            for line in problems(root):
                print(f"\n{line}")
        else:
            menu(root)
    except KeyboardInterrupt:
        print("\nStopped. Everything marked saved is kept.")
        return 130
    print("\nDone. Restart the server to use any change.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
