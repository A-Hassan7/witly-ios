"""What a branch changes: the files, the lines it adds and removes, and what the files say now."""

import re
import subprocess
from pathlib import Path


# All that somebody's git settings could change about a diff, such as `diff.noprefix`.
DIFF = ["--no-color", "--no-ext-diff", "--no-textconv", "--no-renames", "--no-relative", "--submodule=short", "--unified=0", "--inter-hunk-context=0",
        "--src-prefix=a/", "--dst-prefix=b/"]


class Fault(Exception):
    """Something that stops the check itself, with what to do about it."""


def git(*arguments, root=None, check=True):
    result = subprocess.run(["git", *arguments], cwd=root, capture_output=True, text=True, errors="replace")
    if check and result.returncode:
        raise Fault("git {} failed: {}".format(" ".join(arguments[:2]), result.stderr.strip()))
    return result.stdout


class File:
    def __init__(self, path, status):
        self.path = path
        self.status = status  # A, M or D
        self.added = {}  # line number now: text
        self.removed = []
    
    @property
    def name(self):
        return self.path.rsplit("/", 1)[-1]
    
    @property
    def size(self):
        """Lines added and removed that aren't empty."""
        return sum(1 for line in [*self.added.values(), *self.removed] if line.strip())


class Change:
    def __init__(self, root, base):
        self.root = Path(root)
        self.base_name = base
        self.head = git("rev-parse", "HEAD", root=root).strip()
        self.base = git("merge-base", base, "HEAD", root=root).strip()
        self.files = {}
        self._texts = {}
        # The files as they are now, also what isn't committed yet.
        self._parse(git("-c", "core.quotePath=false", "diff", *DIFF, self.base, root=root))
        for path in git("-c", "core.quotePath=false", "ls-files", "--others", "--exclude-standard", root=root).splitlines():
            new = self.files[path] = File(path, "A")
            text = self.text(path)
            new.added = dict(enumerate(text.splitlines(), 1))
        # A newer precheck copied into an older branch changes nothing that is built.
        self.is_dirty = bool(git("status", "--porcelain", "--untracked-files=all", "--", ".", ":(exclude)Tools/Precheck", root=root).strip())
        self.messages = git("log", "--format=%B", self.base + "..HEAD", root=root)
    
    def _parse(self, diff):
        file = None
        number = 0
        old = new = 0  # What is left of the hunk: a removed line can look like a header.
        for line in diff.split("\n"):
            if old > 0 and line.startswith("-"):
                file.removed.append(line[1:])
                old -= 1
            elif new > 0 and line.startswith("+"):
                file.added[number] = line[1:]
                number += 1
                new -= 1
            elif line.startswith("diff --git "):
                match = re.match(r"diff --git a/(.+) b/\1$", line)
                if not match:
                    raise Fault("can't read which file this is, so nothing would be checked: {}".format(line))
                path = match[1]
                file = self.files[path] = File(path, "M")
            elif line.startswith("new file"):
                file.status = "A"
            elif line.startswith("deleted file"):
                file.status = "D"
            elif line.startswith("@@"):
                match = re.match(r"@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", line)
                old = int(match[1] or 1)
                number = int(match[2])
                new = int(match[3] or 1)
    
    def text(self, path):
        """What the file says now, or nothing if it isn't there."""
        if path not in self._texts:
            file = self.root / path
            self._texts[path] = file.read_text(encoding="utf-8", errors="replace") if file.is_file() else ""
        return self._texts[path]
    
    def base_text(self, path):
        return git("show", "{}:{}".format(self.base, path), root=self.root, check=False)
    
    def present(self, suffix=""):
        return [file for file in self.files.values() if file.status != "D" and file.path.endswith(suffix)]
    
    def all_files(self, folder, suffix=".swift"):
        return sorted(str(path.relative_to(self.root)) for path in (self.root / folder).rglob("*" + suffix))


def strings(text):
    """The keys and values of a .strings file."""
    return dict(re.findall(r'^"((?:[^"\\]|\\.)+)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', text, re.M))


def without_comments(text, keep_strings=True):
    """The code with its comments, and if asked its strings, as spaces, so every position stays the same."""
    pattern = re.compile(r'//[^\n]*|/\*.*?\*/|"""(?:\\.|.)*?"""|#+"(?:.)*?"#+|"(?:\\.|[^"\\\n])*"', re.S)
    
    def blank(match):
        found = match[0]
        if found.startswith("/") or not keep_strings:
            return re.sub(r"[^\n]", " ", found)
        return found
    
    return pattern.sub(blank, text)


def body(text, start):
    """From the first brace after `start` to the one that closes it. `text` has no comments or strings."""
    opening = text.find("{", start)
    if opening < 0:
        return start, start
    depth = 0
    for position in range(opening, len(text)):
        if text[position] == "{":
            depth += 1
        elif text[position] == "}":
            depth -= 1
            if depth == 0:
                return opening, position + 1
    return opening, len(text)
