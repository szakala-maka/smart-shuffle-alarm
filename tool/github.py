"""Run GitHub CLI using an existing session or Git's credential helper.

No credentials are stored or printed. A portable gh path may be supplied through
SMART_SHUFFLE_GH; otherwise PATH and this task's temporary download are used.
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys

def session():
    gh = os.environ.get("SMART_SHUFFLE_GH") or shutil.which("gh")
    if not gh:
        gh = str(Path(os.environ["TEMP"]) / "smart-shuffle-gh" / "bin" / "gh.exe")
    env = dict(os.environ, GCM_INTERACTIVE="never", GIT_TERMINAL_PROMPT="0")
    existing = subprocess.run([gh, "auth", "status"], env=env, capture_output=True)
    if existing.returncode and not (env.get("GH_TOKEN") or env.get("GITHUB_TOKEN")):
        result = subprocess.run(
            ["git", "credential", "fill"],
            input="protocol=https\nhost=github.com\n\n", text=True,
            capture_output=True, env=env,
        )
        if result.returncode:
            sys.exit("GitHub authentication unavailable: sign in with gh auth login.")
        values = dict(line.split("=", 1) for line in result.stdout.splitlines() if "=" in line)
        if not values.get("password"):
            sys.exit("Git credential helper has no GitHub credential.")
        env["GH_TOKEN"] = values["password"]
    return gh, env


if __name__ == "__main__":
    gh, env = session()
    sys.exit(subprocess.run([gh, *sys.argv[1:]], env=env).returncode)
