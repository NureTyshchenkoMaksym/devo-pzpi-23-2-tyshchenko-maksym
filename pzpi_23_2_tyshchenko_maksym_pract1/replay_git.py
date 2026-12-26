"""Reproduce the lab in a new, isolated local Git remote and two clones."""
from pathlib import Path
import argparse
import json
import os
import shutil
import shlex
import subprocess
import tempfile

SOURCE = Path(__file__).resolve().parent
ENV = dict(os.environ, LC_ALL="C", GIT_TERMINAL_PROMPT="0",
           GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
BASE_MAIN = '''"""Minimal application demonstrating Git collaboration."""
import json
from pathlib import Path

CONFIG_PATH = Path(__file__).with_name("config.json")


def load_config(path=CONFIG_PATH):
    with Path(path).open(encoding="utf-8") as source:
        config = json.load(source)
    if config["env"] not in {"development", "staging", "production"}:
        raise ValueError("Unknown environment")
    return config


def main():
    config = load_config()
    print(f"Application started: {config['app']} ({config['env']})")


if __name__ == "__main__":
    main()
'''


def write_baseline(directory):
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "main.py").write_text(BASE_MAIN, encoding="utf-8")
    config_at(directory, "development")
    shutil.copyfile(SOURCE / ".gitignore", directory / ".gitignore")


def config_at(directory, value):
    source = json.loads((SOURCE / "config.json").read_text(encoding="utf-8"))
    source["env"] = value
    (directory / "config.json").write_text(
        json.dumps(source, indent=2) + "\n", encoding="utf-8"
    )


def logger_feature(directory):
    shutil.copyfile(SOURCE / "main.py", directory / "main.py")
    (directory / "tests").mkdir(exist_ok=True)
    shutil.copyfile(SOURCE / "tests/test_main.py", directory / "tests/test_main.py")


def replay(root):
    evidence = root / "evidence"
    evidence.mkdir()
    logs = []

    def run(directory, *args, expected=0, show=True):
        proc = subprocess.run(args, cwd=directory, env=ENV,
                              text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT)
        entry = "$ " + shlex.join(args) + "\n" + proc.stdout.rstrip() + "\n"
        if show:
            logs.append(entry)
            print(entry, end="")
        if proc.returncode != expected:
            raise RuntimeError(f"Unexpected exit code {proc.returncode}: {entry}")
        return proc.stdout

    def save(name, start):
        (evidence / name).write_text("\n".join(logs[start:]), encoding="utf-8")

    def identity(directory, name, email):
        run(directory, "git", "config", "user.name", name, show=False)
        run(directory, "git", "config", "user.email", email, show=False)
        run(directory, "git", "config", "commit.gpgsign", "false", show=False)

    remote, a, b = root / "origin.git", root / "developer-a", root / "developer-b"
    start = len(logs)
    run(root, "git", "init", "--bare", "--initial-branch=main", "origin.git")
    run(root, "git", "clone", "origin.git", "developer-a")
    identity(a, "Developer A (simulation)", "a@example.invalid")
    write_baseline(a)
    run(a, "git", "add", ".")
    run(a, "git", "commit", "-m", "chore: initialize application")
    run(a, "git", "push", "-u", "origin", "main")
    run(root, "git", "clone", "origin.git", "developer-b")
    identity(b, "Developer B (simulation)", "b@example.invalid")
    save("01-initialization.txt", start)

    start = len(logs)
    run(a, "git", "checkout", "-b", "feature/add-logger")
    logger_feature(a)
    run(a, "git", "add", "main.py", "tests")
    run(a, "git", "commit", "-m", "feat: add console logger")
    run(a, "git", "push", "-u", "origin", "feature/add-logger")
    run(a, "git", "checkout", "main")
    run(a, "git", "merge", "--no-ff", "feature/add-logger", "-m",
        "merge: integrate console logger")
    run(a, "git", "push", "origin", "main")
    run(a, "git", "branch", "-d", "feature/add-logger")
    run(a, "git", "push", "origin", "--delete", "feature/add-logger")
    save("02-feature-logger.txt", start)

    start = len(logs)
    run(b, "git", "pull", "--ff-only", "origin", "main")
    run(b, "git", "checkout", "-b", "feature/config")
    config_at(b, "staging")
    run(b, "git", "add", "config.json")
    run(b, "git", "commit", "-m", "feat: set staging environment")
    run(b, "git", "push", "-u", "origin", "feature/config")
    config_at(a, "production")
    run(a, "git", "add", "config.json")
    run(a, "git", "commit", "-m", "feat: set production environment")
    run(a, "git", "push", "origin", "main")
    run(a, "git", "fetch", "origin")
    run(a, "git", "branch", "feature/config", "origin/feature/config")
    save("03-divergent-branches.txt", start)

    start = len(logs)
    run(a, "git", "merge", "feature/config", expected=1)
    run(a, "git", "status", "--short")
    conflict = (a / "config.json").read_text(encoding="utf-8")
    assert "<<<<<<<" in conflict and "=======" in conflict and ">>>>>>>" in conflict
    entry = "config.json (numbered lines)\n" + "\n".join(
        f"{i:2d}  {line}" for i, line in enumerate(conflict.splitlines(), 1)
    ) + "\n"
    logs.append(entry)
    print(entry, end="")
    save("04-conflict.txt", start)

    start = len(logs)
    config_at(a, "production")
    run(a, "git", "add", "config.json")
    run(a, "git", "commit", "-m", "fix: resolve merge conflict in config")
    run(a, "git", "push", "origin", "main")
    run(a, "git", "status", "--short")
    run(a, "git", "branch", "-d", "feature/config")
    run(a, "git", "push", "origin", "--delete", "feature/config")
    save("05-resolution.txt", start)

    start = len(logs)
    run(a, "git", "log", "--graph", "--oneline", "--all", "--decorate")
    save("06-history.txt", start)

    start = len(logs)
    import sys
    run(a, sys.executable, "main.py")
    run(a, sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v")
    run(a, "git", "status", "--porcelain")
    save("07-tests.txt", start)
    assert (a / "config.json").read_text() == (SOURCE / "config.json").read_text()
    assert subprocess.check_output(["git", "status", "--porcelain"], cwd=a, env=ENV) == b""
    (evidence / "all.txt").write_text("\n".join(logs), encoding="utf-8")
    print(f"Completed. Evidence: {evidence}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="New directory for isolated simulation")
    parser.add_argument("--baseline", type=Path,
                        help="Write initial application files to an empty directory")
    args = parser.parse_args()
    if args.baseline:
        target = args.baseline.resolve()
        if target.exists() and any(target.iterdir()):
            parser.error("--baseline requires an empty or new directory")
        write_baseline(target)
        print(f"Baseline created: {target}")
    else:
        if args.output:
            root = args.output.resolve()
            root.mkdir(parents=True, exist_ok=False)
        else:
            root = Path(tempfile.mkdtemp(prefix="tbd-pract1-"))
        replay(root)


if __name__ == "__main__":
    main()
