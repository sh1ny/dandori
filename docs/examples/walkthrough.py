"""Run the guides in disposable projects: python walkthrough.py [path-to-dandori]."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


EXAMPLES = Path(__file__).resolve().parent


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def walkthrough(executable, root):
    def run(*args, expected=0, text=None):
        result = subprocess.run(
            [executable, *args], cwd=root, input=text, capture_output=True,
            encoding="utf-8", check=False,
        )
        require(result.returncode == expected,
                f"{args}: exit {result.returncode}\n{result.stdout}{result.stderr}")
        return result.stdout

    def data(*args, text=None):
        return json.loads(run(*args, "--json", text=text))["data"]

    def create_plan():
        return data("create", "--root", ".", "--kind", "plan", "--person", "alex",
                    "--summary", "Clarify the export button", "--text-file", "label.md")

    def install_workflow(name):
        folder = root / ".dandori"
        folder.mkdir()
        shutil.copyfile(EXAMPLES / name, folder / "workflow.yaml")

    if root.name == "notice":
        install_workflow("bulletin.yaml")
        shutil.copyfile(EXAMPLES / "notice.md", root / "notice.md")
        require("publish" in run("--help"), "Missing notice command")
        draft = data("create", "--kind", "notice", "--summary", "Weekend hours",
                     "--person", "alex", "--text-file", "notice.md")
        item = draft["id"]
        result = data("publish", item, "--person", "alex", "--revision", draft["revision"])
        require(result["status"] == "published", "Notice did not publish")
        require("Saturday" in run("show", item), "Missing notice text")
    elif root.name == "skills":
        args = ("setup", "--root", ".", "--agent", "codex")
        preview = data(*args, "--dry-run")
        files = [root / path for path in preview["destinations"]]
        require(files and not any(p.exists() for p in files), "Unexpected preview")
        data(*args)
        require(all(p.is_file() for p in files), "Missing workflow skill")
        data(*args, "--dry-run")
        return
    else:
        shutil.copyfile(EXAMPLES / "label.md", root / "label.md")
        if root.name == "patch":
            shutil.copyfile(EXAMPLES / "propose.yaml", root / "propose.yaml")
            require("propose" not in run("--root", ".", "--help"), "Unexpected command")
            help_text = run("--root", ".", "--patch", "propose.yaml", "--help")
            require("propose" in help_text, "Patch did not change help")
            install_workflow("propose.yaml")
        draft = create_plan()
        item, rev = draft["id"], draft["revision"]
        require(draft["status"] == "draft", "Expected a draft")
        require(item in run("list", "--match", "export"), "Title search missed the plan")
        require("Export CSV" in run("show", item), "Missing label")
        require("before clicking" in run("show", item + "#decisions"), "Missing decision")
        if root.name == "patch":
            result = data("propose", item, "--person", "alex", "--revision", rev)
            require(result["status"] == "review", "Patched submission failed")
        elif root.name == "edit":
            edit = ("replace", item, "--person", "alex", "--section", "What",
                    "--text-file", "-", "--revision", rev)
            change = "Use Export CSV on the reports page only."
            data(*edit, "--dry-run", text=change)
            saved = data(*edit, text=change)
            refused = json.loads(run(*edit, "--json", text="Old wording.", expected=1))
            require("stale_revision" in str(refused["errors"]), "Wrong refusal")
            current = data("show", item)
            require(current["revision"] == saved["revision"] and change in current["text"],
                    "Stale edit changed the plan")
            review = data("submit", item, "--person", "alex", "--revision", current["revision"])
            require(review["status"] == "review", "Could not submit edited draft")
            data("review", item)
    run("check")


if __name__ == "__main__":
    cli = shutil.which(sys.argv[1] if len(sys.argv) > 1 else "dandori")
    if not cli:
        sys.exit("Pass a path to the Dandori executable or put it on PATH.")
    with TemporaryDirectory() as tmp:
        for case in ("draft", "edit", "patch", "notice", "skills"):
            project = Path(tmp) / case
            project.mkdir()
            walkthrough(Path(cli).resolve(), project)
            print(f"{case}: OK")
