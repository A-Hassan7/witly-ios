"""SwiftFormat and SwiftLint on the changed files, with the versions and rules that the build uses.

SwiftLint for Linux leaves out the repo's own rules (`custom_rules` in .swiftlint.yml) and only says so in a warning. They are errors in a build
on a Mac, so they are read and checked here.
"""

import hashlib
import os
import platform
import re
import shutil
import subprocess
import urllib.request
import zipfile
from pathlib import Path

from change import Fault, without_comments
from rules import Finding, line_at

CACHE = Path(os.environ.get("PRECHECK_CACHE", Path.home() / ".cache" / "witly-precheck"))


def pinned(root, name):
    """The version and checksum in the script that CI uses, so there is one place to change them."""
    text = (Path(root) / "ci_scripts/lint_linux.sh").read_text()
    return tuple(re.search(r'^{}_{}="([^"]+)"'.format(name, part), text, re.M)[1] for part in ("VERSION", "CHECKSUM"))


def download(url, checksum, folder, binary):
    target = folder / binary
    if target.exists():
        return str(target)
    part = folder.with_name(folder.name + ".{}".format(os.getpid()))
    part.mkdir(parents=True, exist_ok=True)
    try:
        archive = part / "download.zip"
        with urllib.request.urlopen(url, timeout=60) as response, open(archive, "wb") as file:
            shutil.copyfileobj(response, file)
        if hashlib.sha256(archive.read_bytes()).hexdigest() != checksum:
            raise Fault("{} isn't the file that ci_scripts/lint_linux.sh expects".format(url))
        with zipfile.ZipFile(archive) as content:
            content.extract(binary, part)
        (part / binary).chmod(0o755)
        folder.mkdir(parents=True, exist_ok=True)
        os.replace(part / binary, target)
    except OSError as error:
        raise Fault("can't fetch {}: {}".format(url, error))
    finally:
        shutil.rmtree(part, ignore_errors=True)
    return str(target)


def tools(root):
    """The paths of SwiftLint and SwiftFormat."""
    lint_version, lint_checksum = pinned(root, "SWIFTLINT")
    format_version, format_checksum = pinned(root, "SWIFTFORMAT")
    if platform.system() == "Linux":
        if platform.machine() != "x86_64":
            raise Fault("SwiftLint and SwiftFormat are pinned for x86_64 Linux only")
        lint = download("https://github.com/realm/SwiftLint/releases/download/{}/swiftlint_linux_amd64.zip".format(lint_version), lint_checksum,
                        CACHE / ("swiftlint-" + lint_version), "swiftlint-static")
        formatter = download("https://github.com/nicklockwood/SwiftFormat/releases/download/{}/swiftformat_linux.zip".format(format_version), format_checksum,
                             CACHE / ("swiftformat-" + format_version), "swiftformat_linux")
        return lint, formatter
    lint = shutil.which("swiftlint", path=os.environ.get("PATH", "") + ":/opt/homebrew/bin")
    if not lint:
        raise Fault("install SwiftLint first: `brew install swiftlint`")
    # Homebrew has only the newest SwiftFormat, and that can want something else.
    common = (Path(root) / "ci_scripts/ci_common.sh").read_text().split("install_pinned_swiftformat()", 1)[1]
    version, checksum = (re.search(r'local {}="([^"]+)"'.format(name), common)[1] for name in ("version", "checksum"))
    formatter = download("https://github.com/nicklockwood/SwiftFormat/releases/download/{}/swiftformat.zip".format(version), checksum, CACHE / ("swiftformat-" + version), "swiftformat")
    return lint, formatter


def custom_rules(root):
    """`custom_rules` of .swiftlint.yml. There is no YAML in Python itself, and these are lines of `key: value`."""
    text = (Path(root) / ".swiftlint.yml").read_text().split("\ncustom_rules:", 1)
    rules, current = {}, None
    for line in text[1].splitlines() if len(text) > 1 else []:
        match = re.match(r"  (\w+):\s*(#.*)?$", line)
        if match:
            current = rules[match[1]] = {}
            continue
        match = re.match(r"    (\w+):\s*(.+?)\s*$", line)
        if match and current is not None:
            value = match[2]
            if value.startswith('"'):
                value = re.match(r'"((?:[^"\\]|\\.)*)"', value)[1].replace("\\\\", "\\").replace('\\"', '"')
            current[match[1]] = value
        elif re.match(r"\S", line):
            break
    return rules


def is_disabled(lines, number, name):
    """The comments that switch a rule of SwiftLint off."""
    names = r"(?:[\w ,]*\b)?(?:{}|all|custom_rules)\b".format(name)
    if re.search(r"swiftlint:disable:this " + names, lines[number - 1]):
        return True
    if number > 1 and re.search(r"swiftlint:disable:next " + names, lines[number - 2]):
        return True
    if number < len(lines) and re.search(r"swiftlint:disable:previous " + names, lines[number]):
        return True
    state = False
    for line in lines[:number]:
        if re.search(r"swiftlint:disable " + names, line):
            state = True
        elif re.search(r"swiftlint:enable " + names, line):
            state = False
    return state


def own_lint_rules(root, path, text, lines=None):
    code = without_comments(text, keep_strings=False)
    source = text.splitlines()
    for name, settings in custom_rules(root).items():
        if "included" in settings and not re.search(settings["included"], path) or "excluded" in settings and re.search(settings["excluded"], path):
            continue
        pattern = settings["regex"]
        flags = re.M | re.S
        if pattern.startswith("(?-s)"):
            pattern, flags = pattern[5:], re.M
        for match in re.finditer(pattern, code, flags):
            # `match_kinds: identifier` leaves out a match with anything else in it, such as a number, a string or a keyword.
            if settings.get("match_kinds") == "identifier" and re.search(r"\b\d|\b(nil|true|false|self|let|var|if|as|is)\b", match[0]):
                continue
            number = line_at(code, match.start())
            if (lines is None or number in lines) and not is_disabled(source, number, name):
                yield Finding(path, number, name, settings["message"])


def is_linted(path):
    """`included` and `excluded` of .swiftlint.yml, which count only for a whole folder and not for files given by name."""
    return (re.search(r"(^|/)Sources/|^Tools/Scripts/Templates/", path) is not None
            and not re.search(r"/Sources/Generated/|^Tools/Sources/|^Components/Secrets/|^compound-ios/Inspector/", path))


def check(change):
    files = [file for file in change.present(".swift")]
    if not files:
        return []
    lint, formatter = tools(change.root)
    linted = [file for file in files if is_linted(file.path)]
    # Side by side, as they don't need each other.
    formatting = subprocess.Popen([formatter, "--lint", "--quiet", *[file.path for file in files]], cwd=change.root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    linting = subprocess.Popen([lint, "lint", "--quiet", "--force-exclude", *[file.path for file in linted]], cwd=change.root, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True) if linted else None
    outputs = [("swiftformat", formatting, "Run `swiftformat .` in the root of the repo and commit what it changes. (On Linux: the one in {}.)".format(CACHE))]
    if linting:
        outputs.append(("swiftlint", linting, ""))
    found = []
    for name, process, advice in outputs:
        output, _ = process.communicate()
        count = len(found)
        for path, line, level, message in re.findall(r"^(?:{}/)?(.+?\.swift):(\d+)(?::\d+)?: (error|warning): (.+)$".format(re.escape(str(change.root))), output, re.M):
            # A warning of SwiftLint doesn't stop a build, and old ones aren't this change's.
            if name == "swiftformat" or level == "error" or change.files[path].added.get(int(line)) is not None and "TODO" not in message:
                found.append((level if name == "swiftlint" else "error", Finding(path, int(line), name, message + (" " + advice if advice else ""))))
        if process.returncode and len(found) == count:
            raise Fault("{} failed: {}".format(name, output.strip()[-400:]))
    for file in linted:
        for finding in own_lint_rules(change.root, file.path, change.text(file.path), file.added):
            found.append(("error", finding))
    return found
