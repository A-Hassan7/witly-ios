"""Stage 1: builds the unit and UI tests, and runs those that belong to the changed files. On a Mac, beside other runs.

It never uses a simulator or a build folder of somebody else: both belong to a place of its own, which one run at a time has.
"""

import datetime
import fcntl
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

import kinds
import numbers_of_runs
import rules
import style
from change import Fault, body, without_comments

HOME = Path(os.environ.get("PRECHECK_FOLDER", Path.home() / "Library/Caches/witly-precheck"))
SIMULATOR = "witly-precheck-{}-ios-{}"  # Not `witly-dev-e2e`, which other runs use.
DEVICE = "com.apple.CoreSimulator.SimDeviceType.iPhone-17"  # As for the UI tests in CI.
IOS = "27.0"  # As the full runs, so that both see the same. `--ios` takes another one.
KEPT_RUNS = 5  # With their logs and results.
PLACES = 2  # More at once make each other slow.
LONGEST = 45 * 60  # Seconds for one step. Something hangs then.
RELATED_UI_SECONDS = 240  # For UI tests that didn't change themselves, by the count of `ui_test_seconds`.
MANY = 6  # A type that more test files than this name is a common part, so only those named after it count.


def add_options(parser):
    parser.add_argument("--tests", action="store_true", help="run the chosen tests also for a shared change")
    parser.add_argument("--no-tests", action="store_true", help="only build and lint")
    parser.add_argument("--app", choices=["normal", "dev"], default="normal",
                        help="`dev` builds WitlyDev.xcodeproj, whose unit tests can't run (its test plan names the other project), so only UI tests do")
    parser.add_argument("--ios", default=IOS, metavar="VERSION", help="the iOS of the simulator (default: {}, as in the full runs)".format(IOS))
    parser.add_argument("--pr", type=int, help="the pull request, to leave a line about this run in its comment")
    parser.add_argument("--dry-run", action="store_true", help="only show which tests it would run. Works anywhere")


class Failed(Exception):
    pass


def say(text):
    print("[{:%H:%M:%S}] {}".format(datetime.datetime.now(), text), flush=True)


# MARK: - Which tests

def test_classes(text):
    """The suites and test cases that a file declares at its top level."""
    code = without_comments(text, keep_strings=False)
    found = []
    for match in re.finditer(r"^(?:(?:@\w+(?:\([^)]*\))?|final|private|nonisolated|public)\s+)*(?:struct|class)\s+(\w+)", code, re.M):
        start, end = body(code, match.end())
        if re.search(r"@Test\b|\bfunc test\w*\(", code[start:end]):
            found.append(match[1])
    return found


def changed_ui_tests(text, added):
    """The tests in which all the changed lines are. Nothing if something else changed too, such as a helper."""
    code = without_comments(text, keep_strings=False)
    spans = {name: (rules.line_at(code, at), rules.line_at(code, end)) for name, at, _, end in rules.functions(code) if name.startswith("test")}
    source = text.splitlines()
    chosen = set()
    for number in added:
        if not source[number - 1].strip() or source[number - 1].strip().startswith("//"):
            continue
        name = next((name for name, (first, last) in spans.items() if first <= number <= last), None)
        if name is None:
            return []
        chosen.add(name)
    return sorted(chosen)


def stem(name):
    """`WitlyAskUITests.swift` and `WitlyAskScreen.swift` are both about `Ask`."""
    name = name.split("/")[-1].split(".")[0]
    return re.sub(r"^Witly|(UI)?Tests?$|(ScreenViewModel|ViewModel|ScreenCoordinator|Coordinator|ScreenModels|Models|Model|Screen|View|Service|Protocol)$", "", re.sub(r"(UI)?Tests?$", "", name))


def choose(change):
    """What to run (`Target/Class` or `Target/Class/test`) with the reason, and what is left for the full run."""
    chosen, left = {}, []
    unit = {path: change.text(path) for path in change.all_files("UnitTests/Sources") if test_classes(change.text(path))}
    ui = {path: change.text(path) for path in change.all_files("UITests/Sources") if test_classes(change.text(path))}
    
    for path, file in change.files.items():
        if file.status == "D":
            continue
        if path in unit:
            for name in test_classes(unit[path]):
                chosen["UnitTests/" + name] = "changed itself"
        elif path in ui:
            some = changed_ui_tests(ui[path], file.added)
            for name in test_classes(ui[path]):
                for test in some or [None]:
                    chosen["UITests/" + name + ("/" + test if test else "")] = "changed itself"
    
    related_ui = {}
    for path, file in change.files.items():
        if file.status == "D" or kinds.is_test(path) or not path.endswith(".swift") or "/Generated/" in path:
            continue
        text = change.text(path)
        code = without_comments(text, keep_strings=False)
        types = re.findall(r"^(?:(?:@\w+|final|private|nonisolated|public|indirect)\s+)*(?:struct|class|enum|actor|protocol)\s+(\w+)", code, re.M)
        types = [name for name in types if not name.endswith("_Previews")]
        about = stem(path)
        for name in types:
            word = re.compile(r"\b{}\b".format(name))
            naming = [test for test, content in unit.items() if word.search(content)]
            if len(naming) > MANY:
                naming = [test for test in naming if about and stem(test) == about]
            for test in naming:
                for suite in test_classes(unit[test]):
                    chosen.setdefault("UnitTests/" + suite, "names {} of {}".format(name, file.name))
        identifiers = set(re.findall(r'"(witly-[\w-]{4,})"', text))
        for test, content in ui.items():
            if any('"' + name + '"' in content for name in identifiers) or about and len(about) > 2 and stem(test) == about:
                for suite in test_classes(content):
                    related_ui.setdefault("UITests/" + suite, (test, file.name))
    
    room = RELATED_UI_SECONDS
    for target, (test, name) in sorted(related_ui.items()):
        if any(key.split("/")[1] == target.split("/")[1] for key in chosen if key.startswith("UITests/")):
            continue
        length = sum(max(rules.START, count) for _, _, _, count in rules.ui_test_seconds(without_comments(ui[test], keep_strings=False)))
        if length <= room:
            room -= length
            chosen[target] = "shows {}".format(name)
        else:
            left.append(target)
    return chosen, left


# MARK: - The Mac

def take_place():
    """A build folder and simulator for this run alone. Waits while all are in use."""
    HOME.mkdir(parents=True, exist_ok=True)
    said = False
    while True:
        for number in range(1, PLACES + 1):
            lock = open(HOME / "place-{}.lock".format(number), "w")
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return number, lock  # The lock goes when the process ends, however that happens.
            except OSError:
                lock.close()
        if not said:
            say("Waiting: {} other prechecks run on this Mac".format(PLACES))
            said = True
        time.sleep(10)


def simulator(number, version):
    """The ID of our own simulator with this iOS. Always used by its ID, as names aren't unique."""
    name = SIMULATOR.format(number, version)
    listed = json.loads(output(["xcrun", "simctl", "list", "--json", "devices", "available"]))["devices"]
    for devices in listed.values():
        for device in devices:
            if device["name"] == name:
                return device["udid"]
    runtimes = [item for item in json.loads(output(["xcrun", "simctl", "list", "--json", "runtimes", "available"]))["runtimes"] if item.get("platform", "iOS") == "iOS"]
    # 27.0.1 is a 27.0 too.
    fitting = [item for item in runtimes if item["version"] == version or item["version"].startswith(version + ".")]
    if not fitting:
        raise Failed("this Mac has no simulator with iOS {}. It has {}: choose one with --ios".format(version, ", ".join(sorted(item["version"] for item in runtimes)) or "none"))
    say("Making the simulator {}".format(name))
    return output(["xcrun", "simctl", "create", name, DEVICE, fitting[-1]["identifier"]]).strip()


def folder_for_run(place, change):
    """A folder for the logs and results of this run alone. The oldest go."""
    runs = place / "runs"
    folder = runs / "{:%Y%m%d-%H%M%S}-{}".format(datetime.datetime.now(), change.head[:9])
    folder.mkdir(parents=True)
    for old in sorted(path for path in runs.iterdir() if path.is_dir())[:-KEPT_RUNS]:
        shutil.rmtree(old, ignore_errors=True)
    return folder


def output(command):
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode:
        raise Failed("{}: {}".format(" ".join(command[:3]), result.stderr.strip()[-300:]))
    return result.stdout


def run_step(name, command, log, root):
    """Runs it with all it says in a file, and gives back whether it worked."""
    say("{} (log: {})".format(name, log))
    started = time.time()
    with open(log, "w") as file:
        # A group of its own, so that everything it starts can be stopped with it.
        process = subprocess.Popen(command, cwd=root, stdout=file, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            process.wait(timeout=LONGEST)
        except BaseException as error:
            os.killpg(process.pid, 15)
            if isinstance(error, subprocess.TimeoutExpired):
                raise Failed("{} took longer than {} minutes and was stopped".format(name, LONGEST // 60))
            raise
    say("{}: {} in {:.0f} s".format(name, "done" if process.returncode == 0 else "failed", time.time() - started))
    return process.returncode == 0


# What the compiler says because of another error. The cause goes first.
FOLLOWS = re.compile(r"ambiguous|cannot infer|failed to produce diagnostic|cannot convert|has no member|unable to type-check")
SHOWN = 3


def first_errors(log, root):
    """Up to three errors, in an order that doesn't depend on which file was compiled first."""
    text = Path(log).read_text(errors="replace")
    found = set(re.findall(r"^(\S[^\n]*?\.\w+):(\d+)(?::\d+)?: (?:fatal )?error: ([^\n]*)$", text, re.M))
    if found:
        lines = ["{}:{}: {}".format(path.replace(str(root) + "/", ""), line, message.strip())
                 for path, line, message in sorted(found, key=lambda item: (bool(FOLLOWS.search(item[2])), item[0], int(item[1]), item[2]))]
        return " | ".join(lines[:SHOWN]) + (" (and {} more)".format(len(lines) - SHOWN) if len(lines) > SHOWN else "")
    match = re.search(r"^.*\berror: .*$|^The following build commands failed:\n.*$", text, re.M)
    return match[0].replace(str(root) + "/", "").strip() if match else "no error in the log. Its end: " + " / ".join(text.strip().splitlines()[-3:])


def test_result(bundle, log, root):
    """How many tests ran, and the first that failed."""
    try:
        summary = json.loads(output(["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(bundle)]))
    except (Failed, ValueError):
        return None, first_errors(log, root)
    failures = summary.get("testFailures") or []
    fault = None
    if failures:
        fault = "{}: {}".format(failures[0].get("testIdentifierString") or failures[0].get("testName"), " ".join(failures[0].get("failureText", "").split()))
        if len(failures) > 1:
            fault += " (and {} more)".format(len(failures) - 1)
    return summary.get("totalTestCount"), fault


def build_and_test(change, kind, options, chosen):
    found, ignored = rules.look(change)
    rules.show_ignored(ignored)
    findings = rules.with_levels(found) + style.check(change)
    errors = [finding for level, finding in findings if level == "error"]
    if errors:
        raise Failed("stage 0: {0.path}:{0.line}: {0.message} [{0.rule}]{1}".format(errors[0], " (and {} more)".format(len(errors) - 1) if len(errors) > 1 else ""))
    
    number, lock = take_place()
    folder = HOME / "place-{}".format(number)
    device = simulator(number, options.ios)
    logs = folder_for_run(folder, change)
    project = "ElementX.xcodeproj"
    if options.app == "dev":
        project = "WitlyDev.xcodeproj"
        environment = "env WITLY_TEAM_ID=" + os.environ.get("WITLY_TEAM_ID", "NONE")
        if not run_step("Making WitlyDev.xcodeproj", environment.split() + ["xcodegen", "--spec", "witly-dev.yml"], logs / "xcodegen.log", change.root):
            raise Failed("xcodegen: " + first_errors(logs / "xcodegen.log", change.root))
    
    def xcodebuild(action, scheme, *more):
        return ["xcodebuild", action, "-project", project, "-scheme", scheme, "-destination", "id=" + device, "-derivedDataPath", str(folder / "DerivedData"),
                # As in `swift run tools run-tests`: what another branch has compiled before counts too.
                "COMPILATION_CACHE_ENABLE_CACHING=YES", "COMPILATION_CACHE_CAS_PATH=" + str(folder / "CompilationCache.noindex"), *more]
    
    building = time.time()
    schemes = ["UITests"] if options.app == "dev" else ["UnitTests", "UITests"]
    for scheme in schemes:
        log = logs / "build-{}.log".format(scheme)
        if not run_step("Building " + scheme, xcodebuild("build-for-testing", scheme), log, change.root):
            raise Failed("build of {}: {}".format(scheme, first_errors(log, change.root)))
    
    say("Both built in {:.0f} s".format(time.time() - building) if len(schemes) > 1 else "Built")
    
    booted = False
    faults = []
    for scheme in schemes:
        targets = sorted(target for target in chosen if target.startswith(scheme + "/"))
        if not targets:
            continue
        if not booted:
            subprocess.run(["xcrun", "simctl", "bootstatus", device, "-b"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)
            booted = True
        log, bundle = logs / "test-{}.log".format(scheme), logs / "{}.xcresult".format(scheme)
        # The time limit of the test plan, which WitlyDev.xcodeproj doesn't read.
        limit = ["-test-timeouts-enabled", "YES", "-default-test-execution-time-allowance", str(rules.PLAN_LIMIT)] if options.app == "dev" else []
        worked = run_step("Testing {} ({})".format(scheme, len(targets)),
                          xcodebuild("test-without-building", scheme, "-resultBundlePath", str(bundle), *limit, *["-only-testing:" + target for target in targets]), log, change.root)
        count, fault = test_result(bundle, log, change.root)
        if not worked:
            faults.append("{}: {}".format(scheme, fault or first_errors(log, change.root)))
        elif not count:
            faults.append("{}: none of the chosen tests ran. Is the file in the project, and its class named as here: {}?".format(scheme, ", ".join(targets[:3])))
        else:
            say("{} tests of {} passed".format(count, scheme))
    if booted:
        subprocess.run(["xcrun", "simctl", "shutdown", device], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    lock.close()
    if faults:
        raise Failed(faults[0] + (" (and in the UI tests: {})".format(faults[1]) if len(faults) > 1 else ""))


def run(change, kind, reasons, options):
    started = time.time()
    if kind in kinds.WITHOUT_MAC:
        say("{}: a run builds nothing and starts no test".format(kind))
        print("PRECHECK PASSED: stage 1, {}, no Mac needed, {}, {:.0f} s".format(kind, change.head, time.time() - started))
        return 0
    chosen, left = {}, []
    if not options.no_tests and (not kinds.is_shared(reasons) or options.tests):
        chosen, left = choose(change)
        if options.app == "dev":
            chosen = {target: reason for target, reason in chosen.items() if target.startswith("UITests/")}
    say("{}: building and linting, with {}".format(kind, "{} test classes or tests".format(len(chosen)) if chosen else "no tests"))
    for target, reason in sorted(chosen.items()):
        print("  {} ({})".format(target, reason))
    if left:
        print("  Left for the full run, as they take long: " + ", ".join(left))
    if options.dry_run:
        return 0
    if platform.system() != "Darwin":
        raise Fault("stage 1 needs a Mac. `--dry-run` shows which tests it would run")
    if change.is_dirty:
        say("There are changes that aren't committed. This run says nothing about the commit alone.")
    
    fault = None
    try:
        build_and_test(change, kind, options, chosen)
    except (Failed, Fault, OSError, subprocess.SubprocessError) as error:
        fault = str(error)
    ended = time.time()
    if options.pr and change.is_dirty:
        say("Not written down in #{}, as this wasn't the commit alone.".format(options.pr))
    elif options.pr:
        numbers_of_runs.leave_line(options.pr, numbers_of_runs.line(change.head, "stage1", started, ended, "failed" if fault else "passed"))
    sys.stdout.flush()
    head = change.head + (" with uncommitted changes" if change.is_dirty else "")
    if fault:
        print("PRECHECK FAILED: {} | stage 1, {}, {}, {:.0f} s".format(" ".join(fault.split())[:900], kind, head, ended - started))
        return 1
    print("PRECHECK PASSED: stage 1, {}, {}, {:.0f} s".format(kind, head, ended - started))
    return 0
