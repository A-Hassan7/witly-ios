"""Rules for mistakes that came back. Each one says what to do about the cause.

A rule is a function with `@rule(name, evidence)` that gets a `Change` and yields `Finding`s. `evidence` names the pull requests it comes from.
Add a test with the wrong and the right code to test_precheck.py. How to choose one: docs/testing.md, "Adding a rule".

Where a rule is wrong for one place, say why there: `// precheck:ignore <rule>: <reason>`, behind the code for that line, or on a line of its own for the
next one. Every run shows what is ignored, and why.
"""

import bisect
import re
from collections import namedtuple

import steady
from change import body, git, strings, without_comments

Finding = namedtuple("Finding", "path line rule message")
Ignored = namedtuple("Ignored", "path line rule reason")
RULES = []
ONLY_WARN = set()  # Rules that are being tried out: they are shown, and nothing fails.


def rule(name, evidence, only_warns=False):
    def add(function):
        RULES.append((name, evidence, function))
        if only_warns:
            ONLY_WARN.add(name)
        return function
    return add


def reason_to_ignore(change, finding):
    """What the author says about why this one is fine, or None."""
    if finding.rule == "docs":
        match = re.search(r"^Docs: none, (\S.*)", change.messages, re.M)
        return match and match[1].strip()
    comment = re.compile(r"//.*\bprecheck:ignore {}: (\S.*)".format(re.escape(finding.rule)))
    lines = change.text(finding.path).split("\n")
    here = lines[finding.line - 1] if finding.line <= len(lines) else ""
    above = lines[finding.line - 2] if finding.line > 1 else ""
    # Behind other code it is about that code only.
    match = comment.search(here) or above.strip().startswith("//") and comment.search(above)
    return match[1].strip() if match else None


def look(change, only=None):
    """What the rules find, and what of it the author says is fine."""
    found, ignored = set(), set()
    for name, _, function in RULES:
        if only and name not in only:
            continue
        for path, line, message in function(change):
            finding = Finding(path, line, name, message)
            reason = reason_to_ignore(change, finding)
            if reason:
                ignored.add(Ignored(path, line, name, reason))
            else:
                found.add(finding)
    return sorted(found), sorted(ignored)


def check(change, only=None):
    return look(change, only)[0]


def count_of(ignored):
    return ", {} ignored".format(len(ignored)) if ignored else ""


def show_ignored(ignored, on_github=False):
    """Every one, so that nobody has to look for them in the code."""
    if ignored:
        print("Ignored, with the author's reason ({}):".format(len(ignored)))
    for one in ignored:
        if on_github:
            print("::notice file={},line={},title=ignored: {}::{}".format(one.path, one.line, one.rule, one.reason.replace("%", "%25")))
        else:
            print("  {}:{}: {} [{}]".format(one.path, one.line, one.reason, one.rule))


def with_levels(findings):
    return [("warning" if finding.rule in ONLY_WARN else "error", finding) for finding in findings]


def line_at(text, position):
    return text.count("\n", 0, position) + 1


def functions(code):
    """Name, start, and the body of each function in code without comments and strings."""
    for match in re.finditer(r"\bfunc\s+(\w+)", code):
        start, end = body(code, match.end())
        yield match[1], match.start(), start, end


# MARK: - UI tests

START, GESTURE = 8, 1.5  # Seconds, as measured on the Macs: a start of the app with its first wait, and a tap or a swipe.
PLAN_LIMIT = 120  # defaultTestExecutionTimeAllowance in UITests.xctestplan
CLOSE_TO_LIMIT = 90


def loop_count(header, code):
    """How often a `for` runs, as far as it can be read. 2 if it can't."""
    match = re.search(r"\b(\d+)\s*\.\.([.<])\s*(\d+)", header)
    if match:
        return max(1, int(match[3]) - int(match[1]) + (match[2] == "."))
    match = re.search(r"\bin\s+\[", header)
    if match:
        depth, items = 0, 1
        for character in header[match.end() - 1:].rstrip().rstrip("]").rstrip():
            depth += character in "[("
            depth -= character in "])"
            items += character == "," and depth == 1
        return items
    match = re.search(r"\b(\w+)\.allCases", header)
    if match:
        cases = re.search(r"\benum\s+{}\b".format(match[1]), code)
        if cases:
            start, end = body(code, cases.end())
            return max(1, sum(line.count(",") + 1 for line in re.findall(r"^\s*case\s+([^\n]+)", code[start:end], re.M)))
    return 2


def seconds(text, code, costs, allowed=()):
    """A low estimate of how long this takes. Waits for something are not counted, as they end when it is there."""
    total = 0
    position = 0
    pattern = re.compile(r"\bfor\s+[^{\n]*\{|\bfor\s+[^{]*?\bin\b[^{]*\{|\bsleep\(forTimeInterval:\s*([\d.]+)|\bforDuration:\s*([\d.]+)|\.launch\(\)"
                         r"|\.(?:tap|swipe\w+|doubleTap|typeText|typeKey)\(|(?<![.\w])(?:self\.)?(\w+)\(")
    while True:
        match = pattern.search(text, position)
        if not match:
            return total
        position = match.end()
        found = match[0]
        if found.startswith("for"):
            start, end = body(text, match.end() - 1)
            # A loop that ends once something is there usually takes one round.
            is_search = re.search(r"\bwhere\b", found) or re.search(r"\bbreak\b", text[start:end])
            total += (1 if is_search else loop_count(found[:-1], code)) * seconds(text[start + 1:end - 1], code, costs)
            position = max(end, position)
        elif match[1] or match[2]:
            total += float(match[1] or match[2])
        elif found == ".launch()":
            total += START
        elif match[3]:
            total += costs.get(match[3], 0)
        else:
            total += GESTURE


def ui_test_seconds(code):
    """The name, the place and the estimate of each test in a file of UI tests."""
    parts = [(name, at, code[start + 1:end - 1]) for name, at, start, end in functions(code)]
    costs = {}
    # A helper can call another one.
    for _ in range(3):
        costs = {name: seconds(text, code, costs) for name, _, text in parts}
    for name, at, text in parts:
        if name.startswith("test"):
            yield name, at, text, costs[name]


@rule("ui-test-time", "181, 194, 227, 228, 229")
def ui_test_time(change):
    for file in change.present("Tests.swift"):
        if not file.path.startswith("UITests/Sources/"):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        if re.search(r"func setUp\w*\([^{]*\{[^}]*executionTimeAllowance", code):
            continue
        for name, at, text, estimate in ui_test_seconds(code):
            first = line_at(code, at)
            last = first + text.count("\n") + 1
            if estimate > CLOSE_TO_LIMIT and "executionTimeAllowance" not in text and any(first <= line <= last for line in file.added):
                yield file.path, first, (
                    "{} takes about {:.0f} seconds or more, and UITests.xctestplan stops a test after {}. Split it into tests that start the app once "
                    "or twice. If it is one way that has to be gone in one piece, set `executionTimeAllowance` (a multiple of 60) in its first line "
                    "and say why.".format(name, estimate, PLAN_LIMIT))


def calls(code, names, lines):
    """Each call of one of these functions on one of these lines, with all it is given, also over several lines."""
    for match in re.finditer(r"\b(?:{})\(".format("|".join(names)), code):
        depth, end = 1, match.end()
        while end < len(code) and depth:
            depth += {"(": 1, ")": -1}.get(code[end], 0)
            end += 1
        first = line_at(code, match.start())
        if any(line in lines for line in range(first, line_at(code, end) + 1)):
            yield first, code[match.end():end - 1]


def arguments(text):
    """The arguments of a call, split at the commas that belong to it."""
    depth, parts = 0, [""]
    for character in text:
        depth += character in "([{"
        depth -= character in ")]}"
        if character == "," and depth == 0:
            parts.append("")
        else:
            parts[-1] += character
    return [part.strip() for part in parts]


@rule("frame-slack", "173 (14 places in 7 files), 189")
def frame_slack(change):
    for file in change.present(".swift"):
        if not file.path.startswith("UITests/Sources/"):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        for line, text in calls(code, ["XCTAssertLessThanOrEqual", "XCTAssertGreaterThanOrEqual", "XCTAssertEqual"], file.added):
            compared = arguments(text)[:2]
            if not any(re.search(r"\.frame\.(min|max|mid|width|height)", part) for part in compared):
                continue
            if "accuracy:" in text or any(re.search(r"[-+]\s*[\w.]+|\.rounded\(|\bInt\(|\d\.5\b", part) for part in compared):
                continue
            yield file.path, line, (
                "Frames that touch differ by a rounding error (52 came back as 51.99999999999997), so this fails on some iPhones. Give the comparison "
                "half a point: `+ 0.5` or `- 0.5` on one side, or `accuracy: 0.5`.")


@rule("ui-test-appearance", "202, 204")
def ui_test_appearance(change):
    for file in change.present(".swift"):
        if file.path.startswith("UITests/"):
            for number, line in file.added.items():
                if "XCUIDevice.shared.appearance" in without_comments(line):
                    yield file.path, number, (
                        "The simulator doesn't switch on every Mac, and the test passes in the wrong look. Start the app with "
                        '`app.launchEnvironment["WITLY_DARK"] = "1"` (or "0") instead.')


@rule("snapshot-toolbar", "228, and named by the Captain")
def snapshot_toolbar(change):
    for file in change.present(".swift"):
        if not file.path.startswith("UITests/"):
            continue
        code = without_comments(change.text(file.path))
        for name, at, start, end in functions(code):
            text = code[start:end]
            first = line_at(code, at)
            if (re.search(r"\.snapshot\(\)", text) and re.search(r"\.label\b", text) and "toolbar" not in text
                    and any(first <= line <= line_at(code, end) for line in file.added)):
                yield file.path, first, (
                    '{} collects every label, and iOS calls the container of a bar "Toolbar", which no page of ours shows. Leave out elements whose '
                    "`elementType` is `.toolbar`, or look for an accessibility identifier.".format(name))


TURN = re.compile(r"XCUIDevice\.shared\.orientation\s*=\s*([^\n;]+)")
STEP = re.compile(r"(?P<skip>\bfunc\s+\w+)|(?P<defer>\bdefer\s*\{)|(?P<loop>\b(?:for|while)\b[^{\n]*\{|\brepeat\s*\{)|(?P<branch>\bif\b[^{]*\{)|(?P<guard>\bguard\b[^{]*?\belse\s*\{)"
                  r"|(?P<turn>" + TURN.pattern + r")|(?P<swipe>\b(?:app|XCUIApplication\(\))\.swipe(?:Up|Down)\()|(?<![.\w])(?:self\.)?(?P<call>[a-z]\w*)\(")
SIDE = r"(?:\bwidth\s*[<>]=?[^\n{}]*\bheight\b|\bheight\s*[<>]=?[^\n{}]*\bwidth\b|\bisLandscape\b)"
# Only where something depends on it: a condition, a value that is kept, or `? :`. A test that waits for the turn, or checks it, knows nothing for its swipes.
KNOWS_THE_SIDE = re.compile(r"\b(?:if|guard|while|switch|return)\b[^{}]*?" + SIDE + r"|\b(?:let|var)\s+\w+[^={}\n]*=[^{}\n]*?" + SIDE + "|" + SIDE + r"[^\n{}]*\s\?\s")


class Turns:
    """Where a UI test swipes while the phone is surely on its side. It follows the helpers of the file. What only happens in an `if` isn't sure, so that finds nothing.

    `side` is the place that turned the phone on its side, None if it is upright, and False if nobody knows. What is found is the place of each
    swipe with that of its turn."""
    
    def __init__(self, code):
        self.code = code
        self.bodies = {}
        for name, _, start, end in functions(code):
            self.bodies.setdefault(name, []).append((start, end))
        self.known = {}
    
    def call(self, name, side, open_calls=()):
        """How the phone is held after this function, and what is found in it."""
        if name not in self.bodies or name in open_calls:
            return side, set()
        if len(self.bodies[name]) != 1:
            return False, set()
        if (name, side) not in self.known:
            start, end = self.bodies[name][0]
            if KNOWS_THE_SIDE.search(self.code, start, end):
                # It asks how the phone is held, so its swipes may be right.
                self.known[name, side] = (False if TURN.search(self.code, start, end) else side), set()
            else:
                self.known[name, side] = self.walk(start + 1, end - 1, side, (*open_calls, name))
        return self.known[name, side]
    
    def block(self, opening, side, open_calls):
        start, end = body(self.code, opening)
        return (end, *self.walk(start + 1, end - 1, side, open_calls))
    
    def branches(self, position, opening, limit, side, open_calls):
        """An `if` with all its `else`. Only what each of them does is sure."""
        ends = []
        has_all = False
        while True:
            position, *result = self.block(opening, side, open_calls)
            ends.append(result)
            other = re.compile(r"\s*else\b[^{]*\{").match(self.code, position, limit)
            if has_all or not other:
                break
            opening = other.end() - 1
            has_all = not re.search(r"\bif\b", other[0])
        if not has_all:
            ends.append((side, set()))
        sides = {one for one, _ in ends}
        found = set().union(*(one for _, one in ends)) if all(one for _, one in ends) else set()
        return position, sides.pop() if len(sides) == 1 else False, found
    
    def walk(self, position, limit, side, open_calls):
        found, at_the_end = set(), []
        while True:
            match = STEP.search(self.code, position, limit)
            if not match:
                break
            position = match.end()
            new = set()
            if match["skip"]:
                position = body(self.code, position)[1]
            elif match["defer"]:
                at_the_end.append(position - 1)
                position = body(self.code, position - 1)[1]
            elif match["loop"]:
                # A second time, as it can begin with how the first one left the phone.
                _, side, new = self.block(position - 1, side, open_calls)
                position, side, more = self.block(position - 1, side, open_calls)
                new = new | more
            elif match["guard"]:
                # That ends the function, so it changes nothing for what comes after it.
                position = body(self.code, position - 1)[1]
            elif match["branch"]:
                position, side, new = self.branches(position, position - 1, limit, side, open_calls)
            elif match["turn"]:
                value = TURN.match(match["turn"])[1].strip()
                side = match.start() if re.match(r"(?:UIDeviceOrientation)?\.landscape\w+$", value) else None if re.match(r"(?:UIDeviceOrientation)?\.portrait\w*$", value) else False
            elif match["swipe"]:
                new = {(match.start(), side)} if side else set()
            else:
                side, new = self.call(match["call"], side, open_calls)
            found |= new
        for opening in reversed(at_the_end):
            _, side, new = self.block(opening, side, open_calls)
            found |= new
        return side, found


@rule("swipe-on-its-side", "386, 395")
def swipe_on_its_side(change):
    for file in change.present(".swift"):
        text = change.text(file.path)
        if not file.path.startswith("UITests/") or ".landscape" not in text:
            continue
        turns = Turns(without_comments(text, keep_strings=False))
        first, _ = turns.call("setUp", None)
        places = {}
        for swipe, turn in {one for name in turns.bodies if name.startswith("test") for one in turns.call(name, first)[1]}:
            places.setdefault(line_at(text, swipe), set()).add(line_at(text, turn))
        for line, turned in sorted(places.items()):
            if line in file.added or any(one in file.added for one in turned):
                yield file.path, line, (
                    "The phone is on its side here (line {}), and then `app.swipeUp()` and `app.swipeDown()` put the finger at the top of the page, where nothing scrolls. "
                    "Use `app.swipe(.up)` or `app.swipe(.down)` of `WitlyFingers.swift`, which goes over the middle of the window.".format(min(turned)))


UNTIL_HITTABLE = re.compile(r"\b(?:for\b[^{\n]*\bwhere\b|while\b)(?P<until>[^{\n]*\.isHittable\b[^{\n]*)\{")
SCROLLS = re.compile(r"\.swipe(?:Up|Down)?\(|thenDragTo:|\b(?:drag|scroll|swipe)\w*\(")


@rule("hittable-loop", "409, with three older places")
def hittable_loop(change):
    for file in change.present(".swift"):
        if not file.path.startswith("UITests/"):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        for _, _, start, end in functions(code):
            for loop in UNTIL_HITTABLE.finditer(code, start, end):
                opening, closing = body(code, loop.end() - 1)
                if ".frame" in loop["until"] or not SCROLLS.search(code, opening, closing):
                    continue
                for element in sorted(set(re.findall(r"!\s*\(?(?:[^|]*&&\s*)?([\w.]+)\.isHittable\b", loop["until"]))):
                    # A tap afterwards is fine: it goes where the element shows.
                    claim = re.compile(r"XCTAssertTrue\(\s*" + re.escape(element) + r"\.isHittable\b").search(code, closing, end)
                    line = line_at(code, loop.start())
                    if claim and (line in file.added or line_at(code, claim.start()) in file.added):
                        yield file.path, line, (
                            "`isHittable` is true as soon as an edge of {} shows, so this stops too early and proves only the edge. Use "
                            "`XCTAssertTrue(app.scroll(toAllOf: {}))` of `WitlyFingers.swift`, which wants all of it inside the window.".format(element, element))


# MARK: - Tests that don't compile

@rule("cgfloat-expect", "226, and named by the Captain")
def cgfloat_expect(change):
    geometry = re.compile(r"\.(contentOffset|contentInset|adjustedContentInset|contentSize|frame|bounds|size|origin|center)(\.\w+)*"
                          r"\.(x|y|width|height|top|bottom|left|right|minX|maxX|midX|minY|maxY|midY)$")
    for file in change.present(".swift"):
        if not file.path.startswith("UnitTests/"):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        for _, at, start, end in functions(code):
            if not any(line_at(code, start) <= line <= line_at(code, end) for line in file.added):
                continue
            # What is a Double here: what the test is given, and what is made of it.
            doubles = set(re.findall(r"\b(\w+):\s*Double\b", code[at:start]))
            for name, value in re.findall(r"\blet\s+(\w+)\s*(?::\s*Double\s*)?=\s*([^\n]+)", code[start:end]):
                if "CGFloat" not in value and doubles & set(re.findall(r"(?<!\.)\b\w+", value)):
                    doubles.add(name)
            if not doubles:
                continue
            offset = line_at(code, start) - 1
            for line, text in calls(code[start:end], ["#expect", "expect"], {number - offset for number in file.added}):
                sides = [side.strip() for side in re.split(r"[=!]=", arguments(text)[0])]
                if len(sides) != 2:
                    continue
                for one, other in (sides, sides[::-1]):
                    if geometry.search(one) and "CGFloat" not in other and doubles & set(re.findall(r"(?<!\.)\b\w+", other)):
                        yield file.path, line + offset, (
                            "#expect doesn't turn a Double into a CGFloat: this doesn't compile, or is never equal. Give the value its type where it "
                            "is made (`CGFloat` as the type of the test's argument), or write `CGFloat({})`.".format(other))


# What a name in a test needs. The app's own mocks need nothing but the app.
IMPORTS = [
    (r"\b[A-Z]\w*SDKMock\b", {"MatrixRustSDKMocks"}, "MatrixRustSDKMocks"),
    (r"\b(AnyCancellable|AnyPublisher|PassthroughSubject|CurrentValueSubject)\b|\bJust\(", {"Combine", "SwiftUI"}, "Combine"),
    (r"\bCG(Float|Rect|Size|Point)\b", {"Foundation", "SwiftUI", "UIKit", "CoreGraphics", "XCTest", "Combine", "CoreText", "MapKit", "PDFKit"}, "Foundation"),
]


@rule("test-imports", "168, 189, 199, 203")
def test_imports(change):
    for file in change.present(".swift"):
        if not re.match(r"(Unit|UI)Tests/Sources/", file.path):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        imported = set(re.findall(r"^\s*(?:@\w+\s+)*import\s+(?:(?:struct|class|enum|protocol|func)\s+)?(\w+)", code, re.M))
        for number, line in file.added.items():
            if re.match(r"\s*import SDKMocks\b", line):
                yield file.path, number, "`SDKMocks` is the name of the target. The module is `import MatrixRustSDKMocks`."
        for pattern, enough, name in IMPORTS:
            if imported & enough:
                continue
            match = re.search(pattern, code)
            # Only what this change did: a use it added, or an import it took away.
            if match and (any(re.search(pattern, line) for line in file.added.values()) or any(re.match(r"\s*import ", line) for line in file.removed)):
                yield file.path, line_at(code, match.start()), "This file uses `{}` without `import {}`, so the tests don't compile. Add the import.".format(match[0].rstrip("("), name)


def declarations(change, name, files):
    """Every line that declares a type of this name, with its file."""
    pattern = re.compile(r"^[^\n/]*\b(?:enum|struct|class|actor)\s+{}\b[^\n]*".format(re.escape(name)), re.M)
    return [(path, match[0]) for path in files if name in change.text(path) for match in pattern.finditer(change.text(path))]


@rule("test-arguments-actor", "211, 228, 398")
def test_arguments_actor(change):
    others = None
    for file in change.present(".swift"):
        if not file.path.startswith("UnitTests/Sources/"):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        for line, text in calls(code, ["Test"], file.added):
            given = text.split("arguments:", 1)[-1] if "arguments:" in text else ""
            for match in re.finditer(r"(?<![.\w])((?:[A-Z]\w*\.)*)([A-Z]\w*)\.([a-z]\w*)(\.(?:filter|map|compactMap|flatMap|sorted)\b)?", given):
                # `allCases` alone is fine, as the compiler takes the cases as they are.
                if match[3] == "allCases" and not match[4]:
                    continue
                # Also what another test file has, such as a made-up chat.
                others = others or change.all_files("ElementX/Sources/Witly") + change.all_files("UnitTests/Sources")
                found = declarations(change, match[2], [file.path]) or declarations(change, match[2], others)
                # More than one type can have the name. Then the compiler has to say it.
                if not found or any(re.search(r"\bnonisolated\b|\bactor\s", declared) for _, declared in found):
                    continue
                if any("nonisolated extension " + match[2] in change.text(path) for path in [file.path, *others]):
                    continue
                # A case is fine too. What isn't is a value or a function of a type, and a closure that looks at the cases.
                member = re.compile(r"\bnonisolated\b[^\n]*\b(let|var|func)\s+{0}\b|(?:^|[{{;])\s*(indirect )?case\b[^\n]*\b{0}\b".format(match[3]), re.M)
                if match[3] != "allCases" and any(member.search(change.text(path)) for path, _ in found):
                    continue
                yield file.path, line, (
                    "The arguments of a test are read outside the main actor, and `{0}` belongs to it, so the tests don't compile. "
                    "Declare what the test reads as `nonisolated`: `nonisolated enum {0}`, or `nonisolated static let {1}`.".format(match[2], match[3]))


TYPE = r"^(?:(?:@\w+(?:\([^)]*\))?|public|open|final|nonisolated|indirect)\s+)*(?:struct|class|enum|actor|protocol|typealias)\s+(\w+)"


def conditional(text):
    """For each line, whether it is inside any `#if`, so that another build can have another one of the same name."""
    depth, result = 0, []
    for line in text.splitlines():
        depth += bool(re.match(r"\s*#if\b", line)) - bool(re.match(r"\s*#endif\b", line))
        result.append(depth > 0)
    return result


@rule("name-twice", "167, 237")
def name_twice(change):
    """Two types with one name in one target. Looks at the base as it is now too, as a merge brings the two together without a conflict."""
    for target in ("ElementX", "UnitTests", "UITests"):
        ours = {}
        for file in change.present(".swift"):
            if not file.path.startswith(target + "/Sources/") or "/Generated/" in file.path:
                continue
            text = change.text(file.path)
            states = conditional(text)
            for number, line in enumerate(without_comments(text, keep_strings=False).splitlines(), 1):
                match = re.match(TYPE, line)
                if match and not states[number - 1]:
                    ours.setdefault(match[1], []).append((file, number))
        if not any(number in file.added for places in ours.values() for file, number in places):
            continue
        others = {}
        # One search in all files, by the word that every declaration has.
        found = git("grep", "-nE", r"^[^ /].*(struct|class|enum|actor|protocol|typealias) +[A-Za-z_]|^(struct|class|enum|actor|protocol|typealias) ",
                    change.base_name, "--", target + "/Sources/*.swift", root=change.root, check=False)
        for line in found.splitlines():
            path, number, text = line[len(change.base_name) + 1:].split(":", 2)
            match = re.match(TYPE, text)
            if match and match[1] in ours and path not in change.files:
                others.setdefault(match[1], []).append((path, int(number)))
        for name, places in ours.items():
            for file, number in places:
                if number not in file.added:
                    continue
                elsewhere = [(other.path, line) for other, line in places if (other.path, line) != (file.path, number)]
                for path, line in others.get(name, []):
                    states = conditional(git("show", "{}:{}".format(change.base_name, path), root=change.root, check=False))
                    if line <= len(states) and not states[line - 1]:
                        elsewhere.append((path, line))
                if elsewhere:
                    yield file.path, number, ("`{}` is already the name of a type in {}:{}, so the app doesn't compile. Give the new one a name that says what it is, "
                                              "or make it `private` if only this file uses it.".format(name, *elsewhere[0]))


# MARK: - Buttons

@rule("steady-buttons", "250, 253, 255")
def steady_buttons(change):
    if not any(file.path.startswith(steady.FOLDER + "/") and "/MadeUp/" not in file.path for file in change.present(".swift")):
        return
    for button in steady.unsteady(change):
        file = change.files.get(button.path)
        if not file:
            continue
        text = change.text(button.path)
        first = line_at(text, button.position)
        # One that sends also becomes a fault by a change around it, such as a page that loses its ScrollView.
        start, end = button.whole if button.why == "sends" else (button.position, button.end)
        lost = button.why == "sends" and any(re.search(r"witlySteadyButtons|witlyFinger|ScrollView", line) for line in file.removed)
        if not lost and not any(line_at(text, start) <= line <= line_at(text, end) for line in file.added):
            continue
        fix = ("Put `.witlySteadyButtons()` on what the button is in (inside the `ScrollView` if there is one), and make it a `WitlySteadyButton` or a shared one "
               "such as `WitlyMainButton`: a plain `Button` doesn't ask the finger. See `Common/WitlySteadyButton.swift` and §13 of Witly's guide.")
        if button.why == "sends":
            yield button.path, first, "A slow drag that starts on this `{}` presses it, and it sends something or costs credits. {}".format(button.button, fix)
        else:
            yield button.path, first, "A slow scroll in this sheet presses the `{}` it starts on. {}".format(button.button, fix)


RED = re.compile(r"\brole:[^,\n]*\.destructive\b")
RED_RESTS = re.compile(r"witlyWaitsUnderFirstTap|witlyTapRest")


def red_buttons(code):
    """Start and end of each red `WitlySteadyButton`, with what is set on it."""
    for match in re.finditer(r"(?<![\w.])WitlySteadyButton\s*\(", code):
        arguments = steady.brackets_end(code, match.end() - 1)
        if not RED.search(code, match.end(), arguments):
            continue
        end = steady.call_end(code, match.end() - 1)
        while True:
            modifier = re.compile(r"\s*\.\w+").match(code, end)
            if not modifier:
                break
            end = steady.call_end(code, modifier.end())
        yield match.start(), end


@rule("red-button-rest", "403, 408, 412")
def red_button_rest(change):
    for file in change.present(".swift"):
        if not file.path.startswith("ElementX/Sources/") or "/MadeUp/" in file.path:
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        # Set around the button, or the whole window rests when it comes up.
        if re.search(r"witlyTapRest|WitlyLateTaps\.shared\.stop|\.modifier\(Witly\w*Rest\(", code):
            continue
        lost = any(RED_RESTS.search(line) for line in file.removed)
        for start, end in red_buttons(code):
            first, last = line_at(code, start), line_at(code, end)
            if RED_RESTS.search(code, start, end) or not lost and not any(first <= line <= last for line in file.added):
                continue
            yield file.path, first, (
                "This red button takes a tap at once, so a quick second tap can sign out or delete before anybody has read what it does. In a sheet that opens with it put "
                "`.witlyWaitsUnderFirstTap()` on it. Where it takes the place of another button, set a `witlyTapRest` on it (`Common/WitlyFinger.swift`). If it only asks "
                "first, or can't be pressed before something was typed, say so with `precheck:ignore`.")


@rule("takes-pulls", "255, 275", only_warns=True)
def takes_pulls(change):
    if not any(file.path.startswith(steady.FOLDER + "/") and "/MadeUp/" not in file.path for file in change.present(".swift")):
        return
    for part in steady.beside_what_scrolls(change):
        file = change.files.get(part.path)
        if not file:
            continue
        text = change.text(part.path)
        lines = [*range(line_at(text, part.position), line_at(text, part.end) + 1), *(line_at(text, at) for at in part.scrolls)]
        if not any(line in file.added for line in lines) and not any("TakesPulls(" in line for line in file.removed):
            continue
        yield part.path, lines[0], (
            "This stays in place in a sheet beside what scrolls, so a finger on it pulls at the sheet itself. At full height one slow pull there can stop the app for good on "
            "an iPhone SE with iOS 27.3. Put `.witlyTakesPulls()` on it, after `.witlySteadyButtons()` if it has buttons (`Common/WitlyTakesPulls.swift`), and add a slow drag "
            "that starts on it to `WitlySheetHeightUITests`. A sheet that never has its full height doesn't need it: then say so with `precheck:ignore`.")


# What a place of its own against late taps looked like so far: a view that takes a tap and does nothing, a time since something was opened or
# pressed, and a switch for taps that a wait turns back.
EMPTY_TAP = re.compile(r"\.onTapGesture\s*\{\s*\}|\.onTapGesture\(perform:\s*\{\s*\}\)")
TIME_SINCE = re.compile(r"\b\w*(?:opened|shown|answered|chosen|tapped|pressed)At\b[^\n]*(?:\.duration\(to:|\.timeIntervalSince)|[-–]\s*\w*(?:opened|shown|answered|chosen|tapped|pressed)At\b", re.I)
TAP_SWITCH = re.compile(r"\.(?:allowsHitTesting|disabled)\(([^\n]*)\)")
LATE_TAPS = "ElementX/Sources/Witly/Common/WitlyLateTaps.swift"


def waits_for_taps(code):
    """Where a name is set after a sleep that decides elsewhere in the file whether taps count."""
    names = set(re.findall(r"\w+", " ".join(TAP_SWITCH.findall(code)))) - {"true", "false", "nil", "self"}
    for _, _, start, end in [*functions(code), *((None, None, *body(code, match.end() - 1)) for match in re.finditer(r"(?:\bTask|\.task(?:\([^)\n]*\))?)\s*\{", code))]:
        sleep = re.search(r"\bsleep\(for:", code[start:end])
        if sleep:
            for match in re.finditer(r"(?<![=!<>.\w])(?:self\??\.)?(\w+)\s*=(?!=)\s*(?:true|false|nil)\b", code[start + sleep.end():end]):
                if match[1] in names:
                    yield start + sleep.start()


@rule("own-tap-rest", "360, 361, 373")
def own_tap_rest(change):
    for file in change.present(".swift"):
        if not file.path.startswith("ElementX/Sources/Witly/") or "/MadeUp/" in file.path or file.path == LATE_TAPS:
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        places = [match.start() for pattern in (EMPTY_TAP, TIME_SINCE) for match in pattern.finditer(code)] + [*waits_for_taps(code)]
        for line in sorted({line_at(code, place) for place in places}):
            if line in file.added:
                yield file.path, line, (
                    "This looks like a wait of its own against late taps. `WitlyLateTaps.shared.stop(at:for:)` does that for every place: it lets a scroll through, starts again "
                    "with each tap, and VoiceOver and a keyboard don't wait. Put the time into `WitlyRestTime` (`Common/WitlyLateTaps.swift`, §13 of Witly's guide). "
                    "If it is for something else, say so with `precheck:ignore`.")


@rule("unmarked-foot", "393")
def unmarked_foot(change):
    for file in change.present(".swift"):
        if not file.path.startswith("ElementX/Sources/") or "/MadeUp/" in file.path:
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        for match in re.finditer(r"\bsafeArea(?:Inset|Bar)\(edge: \.bottom\b[^{\n]*\{", code):
            _, end = body(code, match.end() - 1)
            line = line_at(code, match.start())
            if line in file.added and "witlyIsFoot(" not in code[match.start():end]:
                yield file.path, line, (
                    "What is fixed at the foot of a page needs `.witlyIsFoot()`, around what is seen and without the space above it. Without it a notice that shows above every page "
                    "lies on it (`Common/WitlyFoot.swift`, §13 of Witly's guide). If it is marked elsewhere, say where with `precheck:ignore`.")


# Attributes and modifiers in front of a declaration, also on lines of their own.
BEFORE = (r"(?P<before>(?:(?:@\w+(?:\.\w+)*(?:\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\))?|(?:private|fileprivate|internal|package|public|open)(?:\(set\))?"
          r"|final|indirect|nonisolated(?:\(\w+\))?|static|class|override|mutating|nonmutating|convenience|required|isolated|distributed)\s+)*)")
WHOLE_TYPE = re.compile(BEFORE + r"(?<!import )\b(?P<kind>struct|class|enum|actor|protocol|extension)\s+(?P<name>(?!func\b|var\b|let\b|subscript\b)[A-Z]\w*(?:\.\w+)*)")
FUNCTION = re.compile(BEFORE + r"\b(?:func\s+(?P<name>\w+)|(?<![.\w])init[?!]?(?=\s*[<(]))\s*(?P<generics><[^()]*?>)?\s*\(")

PROPERTY = re.compile(BEFORE + r"(?:(?:lazy|weak|unowned(?:\(\w+\))?)\s+)?\b(?:var|let)\s+(?P<name>\w+)")
Type = namedtuple("Type", "name kind is_private start at opening end")


def types_in(code):
    """Each type and extension in code without comments and strings. `start` is its first attribute, `at` its keyword."""
    result = []
    for match in WHOLE_TYPE.finditer(code):
        opening, end = body(code, match.end())
        if end > opening:
            result.append(Type(match["name"], match["kind"], bool(re.search(r"\bprivate\s", match["before"])), match.start(), match.start("kind"), opening, end))
    return result


def around(types, position):
    """The types that a place is in, from the outside in."""
    return [one for one in types if one.opening < position < one.end]


def is_directly_in(code, types, position):
    """Whether only types are around a place, and no function or closure."""
    return code.count("{", 0, position) - code.count("}", 0, position) == len(around(types, position))


def parameter_types(code, opening):
    """What the parameters of a function are, without their names and defaults, and what it returns. `opening` is right behind its first bracket."""
    depth, end = 1, opening
    while end < len(code) and depth:
        depth += {"(": 1, ")": -1}.get(code[end], 0)
        end += 1
    parts = [re.split(r"(?<![=!<>])=(?!=)", part.split(":", 1)[1], maxsplit=1)[0] for part in arguments(code[opening:end - 1]) if ":" in part]
    returned = re.match(r"\s*(?:async\b\s*)?(?:throws\b\s*)?->\s*([^{\n]*)", code[end:])
    return parts + ([re.split(r"\bwhere\b", returned[1])[0]] if returned else []), end


def scopes_in(code):
    """For a place, the types around it from the outside in, or None if it is in a function or something else. It reads the braces once, as a file of
    mocks has thousands of functions."""
    types = {one.opening: one for one in types_in(code)}
    places, scopes, outer = [-1], [()], []
    for match in re.finditer(r"[{}]", code):
        if match[0] == "{":
            outer.append(scopes[-1])
            one = types.get(match.start())
            scope = (*scopes[-1], one) if one and scopes[-1] is not None else None
        else:
            scope = outer.pop() if outer else None
        places.append(match.start())
        scopes.append(scope)
    return lambda position: scopes[bisect.bisect_left(places, position) - 1]


def signature(code, match):
    """What makes a function another one than those of the same name: its labels, types, effects and what it returns. Names inside and defaults don't."""
    depth, end = 1, match.end()
    while end < len(code) and depth:
        depth += {"(": 1, ")": -1}.get(code[end], 0)
        end += 1
    parts = []
    for part in arguments(code[match.end():end - 1]):
        if part:
            name, _, kind = part.partition(":")
            name = re.sub(r"@\w+(?:\([^)]*\))?", "", name).split()
            parts.append((name[0] if name else "", "".join(re.split(r"(?<![=!<>])=(?!=)", kind, maxsplit=1)[0].split())))
    rest = re.match(r"(?:\s*(?:async|rethrows|throws(?:\([^)]*\))?|->[^{\n]*|where\b[^{]*))*", code[end:end + 2000])
    return tuple(parts), "".join((match["generics"] or "").split()), "".join(rest[0].split()), end


@rule("member-twice", "393, 395")
def member_twice(change):
    """Only in one file, and only what is the same word for word. Two that stand in different `#if`s, or are for different versions of iOS, are fine."""
    for file in change.present(".swift"):
        text = change.text(file.path)
        code = without_comments(text, keep_strings=False)
        if code.count("{") != code.count("}"):
            # Something that `without_comments` can't read, so nobody knows what is in which type.
            change.unread.add((file.path, "its braces don't add up, so `member-twice` can't tell what is in which type"))
            continue
        types_around = scopes_in(code)
        in_condition = conditional(code)
        lines_before = [match.start() for match in re.finditer(r"\n", code)]
        known = {}
        
        def line_of(position):
            return bisect.bisect_left(lines_before, position) + 1
        
        def place(match):
            """The type it is directly in, or None if that is something else, or can't be compared."""
            start = match.end("before")
            outer = types_around(start)
            if outer is None or in_condition[line_of(start) - 1] or "@available" in match["before"]:
                return None
            # An extension for some of its types only can have one of its own, and a protocol has what its extension then does.
            return tuple(one.opening if one.kind == "protocol" or re.search(r"\bwhere\b", code[one.at:one.opening]) else one.name for one in outer), outer
        
        found = []
        for match in FUNCTION.finditer(code):
            where = place(match)
            if where:
                parts, generics, rest, end = signature(code, match)
                found.append(((where[0], bool(re.search(r"\b(?:static|class)\s", match["before"])), match["name"] or "init", parts, generics, rest), match.end("before"), end))
        for match in PROPERTY.finditer(code):
            where = place(match)
            if where:
                # An extension could have one of another type.
                found.append(((where[1][-1].opening if where[1] else None, bool(re.search(r"\b(?:static|class)\s", match["before"])), match["name"]), match.end("before"), match.end()))
        for key, start, end in found:
            lines = range(line_of(start), line_of(end) + 1)
            first = known.setdefault(key, lines)
            if first is not lines and any(line in file.added for line in (*first, *lines)):
                name = key[2] + ("({})".format("".join((label or "_") + ":" for label, _ in key[3])) if len(key) > 3 else "")
                yield file.path, lines[0], (
                    "`{}` is in this type already, in line {}, so this doesn't compile. This often happens when two branches are joined that both added it. "
                    "Keep one of them, or give this one another name if it does something else.".format(name, first[0]))


@rule("private-type", "336 (twice), 356")
def private_type(change):
    """Only what surely doesn't compile. It doesn't look at properties, or at names that the file has twice."""
    for file in change.present(".swift"):
        text = change.text(file.path)
        if not re.search(r"\bprivate\b", text):
            continue
        code = without_comments(text, keep_strings=False)
        types = types_in(code)
        
        def is_new(start, end):
            return any(line_at(code, start) <= line <= line_at(code, end) for line in file.added)
        
        # A macro that adds an extension writes it outside of everything, and there a private type in another one can't be seen.
        for one in types:
            if one.kind != "class" or not re.search(r"@Observable\b", code[one.start:one.at]) or not is_directly_in(code, types, one.start):
                continue
            outer = around(types, one.start)
            hidden = next((each for each in [*outer, one] if each.is_private and each.kind != "extension" and around(types, each.start)), None)
            if hidden and (is_new(one.start, one.opening) or is_new(hidden.start, hidden.opening)):
                yield file.path, line_at(code, hidden.at), (
                    "`@Observable` writes an extension of `{}` outside of `{}`, where the private `{}` can't be seen, so this doesn't compile. Take `private` away from `{}`, "
                    "or move it out of `{}`, where it may stay private.".format(one.name, outer[0].name, hidden.name, hidden.name, outer[0].name))
        
        private = [one for one in types if one.is_private and one.kind != "extension" and is_directly_in(code, types, one.start)]
        # Another meaning of the same name could be the one that is meant.
        private = [one for one in private if len(re.findall(r"\b(?:struct|class|enum|actor|protocol|typealias|associatedtype)\s+{0}\b|[<,]\s*{0}\s*[:,>][^()\n]*[({{]".format(one.name), code)) == 1]
        if not private:
            continue
        found = {}
        for match in FUNCTION.finditer(code):
            outer = around(types, match.start())
            if re.search(r"\b(?:private|fileprivate)\s", match["before"]) or not is_directly_in(code, types, match.start()):
                continue
            # What is in something private is no more visible than that. An extension of something private too.
            names = {name for one in outer for name in one.name.split(".")}
            if any(re.search(r"\b(?:private|fileprivate)\s", code[one.start:one.at]) for one in types if one in outer or one.kind != "extension" and one.name in names):
                continue
            given, end = parameter_types(code, match.end())
            for one in private:
                # One inside of another type is meant only in there.
                if around(types, one.start) and around(types, one.start)[-1] not in outer:
                    continue
                if any(re.search(r"(?<![.\w]){}\b(?!\s*:|\.[a-z])".format(one.name), part) for part in given) and (is_new(match.start(), end) or is_new(one.start, one.opening)):
                    found.setdefault(one, []).append((match["name"] or "init", line_at(code, match.end())))
        for one, users in found.items():
            yield file.path, line_at(code, one.at), (
                "`{}` is private, but what takes or returns it isn't: {}. So this doesn't compile. Take `private` away from `{}`, as for the argument of a test, or make the "
                "function private too.".format(one.name, ", ".join("`{}` in line {}".format(*user) for user in users[:3]), one.name))


# MARK: - The project

@rule("project-file", "197, 236")
def project_file(change):
    project = "ElementX.xcodeproj/project.xcproj"
    text = change.text(project)
    if not text:
        return
    targets = re.compile(r"(ElementX|NSE|ShareExtension|UnitTests|UITests|PreviewTests|AccessibilityTests|IntegrationTests)/Sources/.*\.swift$")
    known = set(re.findall(r'"path": "(?:[^"]*/)?([^"/]+\.swift)"', text))
    for file in change.files.values():
        if not targets.match(file.path):
            continue
        # Its line has the name alone, as the folders are groups. So a file in the wrong group isn't found here.
        if file.status == "A" and file.name not in known:
            yield file.path, 1, ("This file isn't in the project, so nothing builds it, and a test in it never runs. Run `xcodegen`. Without a Mac, copy the line "
                                 "of a file beside it in {} and change the name, in the order of the alphabet.".format(project))
        if file.status == "D" and file.name in known and not any(path.endswith("/" + file.name) for path in change.all_files(file.path.split("/")[0])):
            yield project, 1, "{} is gone, but the project still names it, so nothing builds. Run `xcodegen`, or take its line out.".format(file.name)


def debug_only(text):
    """For each line, whether only a debug build has it."""
    stack, result = [], []
    for line in text.splitlines():
        found = line.strip()
        if found.startswith("#if"):
            stack.append(bool(re.match(r"#if\s+DEBUG\s*(&&.*)?$", found)))
        elif found.startswith(("#else", "#elseif")) and stack:
            stack[-1] = False
        elif found.startswith("#endif") and stack:
            stack.pop()
        result.append(any(stack))
    return result


@rule("debug-only", "199, 200")
def debug_only_names(change):
    """A pull request is tested in Debug only, so a release build that doesn't compile shows on the way to TestFlight."""
    changed = [file for file in change.present(".swift") if re.match(r"(ElementX|NSE|ShareExtension)/Sources/", file.path) and "/Generated/" not in file.path]
    if not changed:
        return
    declared = re.compile(r"^\s*(?:[@\w()]+\s+)*(?:struct|class|enum|actor|protocol)\s+(\w+)|^\s*case\s+(witly\w+)")
    inside, outside = set(), set()
    for path in change.all_files("ElementX/Sources"):
        text = change.text(path)
        if "#if DEBUG" not in text and not re.search(r"\b(struct|class|enum|actor|protocol)\b", text):
            continue
        for line, is_debug in zip(text.splitlines(), debug_only(text)):
            match = declared.match(line)
            if match:
                (inside if is_debug else outside).add(match[1] or match[2])
    names = {name for name in inside - outside if len(name) > 6}
    for file in changed:
        code = without_comments(change.text(file.path), keep_strings=False).splitlines()
        states = debug_only(change.text(file.path))
        for number in file.added:
            if number <= len(code) and not states[number - 1]:
                for name in names & set(re.findall(r"\w+", code[number - 1])):
                    yield file.path, number, ("`{}` exists only in a debug build, so the build for TestFlight stops here. Put this inside `#if DEBUG`, "
                                              "with what a release build does in `#else`.".format(name))


# MARK: - Words

WORDS = re.compile(r"/en\.lproj/(Untranslated\w*|Localizable)\.strings$")


@rule("straight-apostrophe", "199 (7 commits)")
def straight_apostrophe(change):
    for file in change.present(".strings"):
        if re.search(r"/en\.lproj/Untranslated\w*\.strings$", file.path):
            for number, line in file.added.items():
                for value in strings(line).values():
                    if re.search(r"\w'\w|\w'(\s|$)|\\\"", value):
                        yield file.path, number, "Witly's words have curly marks: ’ for an apostrophe, “ and ” for quotes. Change them here, and in tests that look for the text."


SHOWS_WORDS = re.compile(r"\b(?:Text|Button|Label|Toggle|Section|TextField|SecureField|Link|ProgressView)\(\s*\"((?:[^\"\\]|\\.)*)\""
                         r"|\.(?:alert|confirmationDialog|navigationTitle|accessibilityLabel|accessibilityHint|accessibilityValue|help)\(\s*\"((?:[^\"\\]|\\.)*)\""
                         r"|\b(?:title|subtitle|label|placeholder|prompt):\s*\"((?:[^\"\\]|\\.)*)\"")


@rule("words-in-code", "201, 202, 222, 224, and named by the Captain")
def words_in_code(change):
    for file in change.present(".swift"):
        if (not file.path.startswith("ElementX/Sources/") or re.search(r"/(Generated|MadeUp|Mocks|UITests|UnitTests)/|WitlyDevSwitches|WitlyDevOnly|Mock\.swift$", file.path)
                or "/Witly/" not in file.path and "WITLY" not in "".join(file.added.values())):
            continue
        text = change.text(file.path)
        preview = re.search(r"^(?:\w+\s+)*(?:struct|enum) \w+_Previews\b|^#Preview", text, re.M)
        states = debug_only(text)
        code = without_comments(text).splitlines()
        for number in file.added:
            if number > len(code) or states[number - 1] or preview and number >= line_at(text, preview.start()):
                continue
            for match in SHOWS_WORDS.finditer(code[number - 1]):
                words = next(group for group in match.groups() if group is not None)
                # A sentence or a name, not an identifier, a symbol or only a value.
                if re.search(r"[A-Z][a-z’']+|\w+ \w+", re.sub(r"\\\(.*?\)", "", words)):
                    yield file.path, number, (
                        "“{}” is written in code, so nobody approves it, tests can't share it, and it can't be translated. Give it a key in the file of its area, "
                        "`ElementX/Resources/Localizations/en.lproj/Untranslated<Area>.strings`, with the approved words, and use `UntranslatedL10n`.".format(words[:60]))


@rule("test-old-words", "190, 204")
def test_old_words(change):
    old = {}
    for file in change.files.values():
        if not WORDS.search(file.path):
            continue
        now = strings(change.text(file.path))
        for key, value in strings(change.base_text(file.path)).items():
            if now.get(key) != value and len(value) > 3 and "%" not in value:
                old[value] = now.get(key)
    if not old:
        return
    # Somebody else may still show the same words.
    in_use = set()
    for path in change.all_files("ElementX/Resources/Localizations/en.lproj", ".strings"):
        in_use |= set(strings(change.text(path)).values())
    old = {value: new for value, new in old.items() if value not in in_use}
    for path in change.all_files("UITests/Sources") + change.all_files("UnitTests/Sources"):
        text = change.text(path)
        for value, new in old.items():
            position = text.find('"' + value + '"')
            if position >= 0:
                yield path, line_at(text, position), (
                    "This looks for “{}”, which the app no longer says{}. In a UI test look for the accessibility identifier, which stays when words change. "
                    "In a unit test compare with `UntranslatedL10n` or `L10n`.".format(value, ": it is “{}” now".format(new) if new else ""))


# MARK: - Docs

def seams(text):
    """The names in `WITLY SEAM (name, other name)`."""
    for match in re.finditer(r"WITLY SEAMS?\s*\(([^)<]+)\)", text):
        for name in match[1].split(","):
            yield match.start(), name.strip()


@rule("seam", "166, 187, 201, 204, 212")
def seam(change):
    patches = change.text("PATCHES.md")
    if not patches:
        return
    for file in change.present():
        if not re.match(r"(ElementX|NSE|ShareExtension|compound-ios|Components)/|project\.yml|app\.yml", file.path) or "/Sources/Witly/" in file.path:
            continue
        for number, line in file.added.items():
            for _, name in seams(line):
                if name not in patches:
                    yield file.path, number, ("The seam “{}” has no row in PATCHES.md, so the next merge of Element X loses it without a word. Add the row in this pull "
                                              "request: the file, what is different, and why.".format(name))
    changed = change.files.get("PATCHES.md")
    if not changed:
        return
    rows = {}
    row = re.compile(r"\|\s*(\d+[a-z]?)\s*(?:\(([^)|]*)\))?[^|]*\|")
    # Together with what the base has by now, as another pull request may have taken the number.
    tip = git("show", change.base_name + ":PATCHES.md", root=change.root, check=False)
    
    def numbered(text):
        return [(match[1], match[2]) for match in map(row.match, text.splitlines()) if match]
    
    # A row without a name may get one, if it is the row that this branch started with and still the only one of its number.
    ours = [number for number, _ in numbered(patches)]
    nameless = {number for number, name in numbered(change.base_text("PATCHES.md")) if name is None and ours.count(number) == 1}
    for text, is_ours in ((tip, False), (patches, True)):
        for number, line in enumerate(text.splitlines(), 1):
            match = row.match(line)
            if not match:
                continue
            taken = rows.setdefault(match[1], (match[2], number if is_ours else None))
            is_named_now = taken[0] is None and match[1] in nameless
            other = taken[0] != match[2] and not is_named_now or is_ours and taken[1] not in (None, number)
            if is_ours and other and number in changed.added:
                yield "PATCHES.md", number, ("Seam number {} is taken by {}. Take the next free number at the moment of the last merge of the base, and use the name, "
                                             "not the number, everywhere else, so that only this row has to change.".format(match[1], "“{}”".format(taken[0]) if taken[0] else "a row without a name"))
            if is_ours and taken[1] is None:
                rows[match[1]] = (taken[0], number)


STATIC_MADE_BY = re.compile(r"\bstatic\s+(?:let|var)\s+\w+[^\n={]*=\s*(?={)")
HANDED_BY_NAME = re.compile(r"\.(?:forEach|map|flatMap|compactMap|filter|allSatisfy|contains|first|removeAll|sorted|reduce)\((?:(?:where|by):\s*)?(?:\w+\.)*([a-z_]\w*)\)")


@rule("function-by-name", "403")
def function_by_name(change):
    for file in change.present(".swift"):
        if not re.match(r"(?:ElementX/Sources/Witly/|UnitTests/Sources/Witly)", file.path):
            continue
        code = without_comments(change.text(file.path), keep_strings=False)
        # Only functions of the same file, as nothing else says here whether a name is a function of the main actor.
        ours = {match["name"] for match in FUNCTION.finditer(code) if match["name"] and "nonisolated" not in match["before"]}
        places = set()
        for made in STATIC_MADE_BY.finditer(code):
            start, end = body(code, made.end())
            places |= {start + match.start() for match in HANDED_BY_NAME.finditer(code[start:end]) if match[1] in ours}
        for line in sorted({line_at(code, place) for place in places}):
            if line in file.added:
                yield file.path, line, (
                    "A function is handed over by its name in the closure that makes a `static` value. Swift didn't compile that: it \"loses global actor 'MainActor'\". "
                    "Call it in a closure, as in `.forEach { watch($0) }`. Elsewhere the name alone is fine.")


# A change of this many lines in the app says something new about it.
DOCS_LINES = 40


@rule("docs", "189, 192, 197, 202, 209")
def docs(change):
    app = [file for file in change.files.values() if re.match(r"(ElementX|NSE|ShareExtension)/Sources/", file.path) and file.path.endswith(".swift") and "/Generated/" not in file.path]
    size = sum(file.size for file in app)
    if size <= DOCS_LINES or any(path.endswith(".md") for path in change.files):
        return
    largest = max(app, key=lambda file: file.size)
    yield largest.path, 1, (
        "{} lines of the app change and no guide does. Describe what is different now in ElementX/Sources/Witly/AGENTS.md (or PATCHES.md, docs/), in this pull request. "
        "If no guide says anything about it, write `Docs: none, <reason>` as a line of a commit message.".format(size))
