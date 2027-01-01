"""Which buttons a slow drag can press, and what in a sheet takes no pull: follows the views of Witly from what is written in them, as far as text can.

It reads the members of each type (`body`, `private var row`, `private func shelf()`) and goes from one to the next by name: a member of the same type,
or another view, whose `body` comes next. So it knows what is inside a sheet, a `ScrollView` or `.witlySteadyButtons()`, also over several files.
It doesn't know what a coordinator presents, or what is handed in as a closure, except to a frame such as `WitlyKnowsPage`, which puts it in its `ScrollView`.
"""

import re
from collections import namedtuple

from change import body, without_comments

FOLDER = "ElementX/Sources/Witly"
# These ask the finger themselves, once `witlySteadyButtons()` is around them.
SHARED = {"WitlySteadyButton", "WitlyMainButton", "WitlyTextButton", "WitlyQuietButton", "WitlyBoardRow", "WitlyRow", "WitlyPillButton", "WitlyPrimaryButton"}
BUTTON = re.compile(r"(?<![.\w])(Button|Witly\w*Button|WitlyBoardRow|WitlyRow)\s*(?=[({])")
# What reaches a real person or costs credits, by the names in the button's action.
SENDS = re.compile(r"\b(?:\w+\.)*(send|onSend|sendNow|share|confirm|onConfirm|make|order|startMaking|refreshAll\w*|moodTapped|giveHint|generate|regenerate)\b(?!\w*:)(?!\(viewAction)")
# A drag doesn't reach these, or iOS shows them, such as the lines of a `Menu`, or they are a page of their own.
APART = re.compile(r"(?:(?<![.\w])Menu|\.(?:toolbar|safeAreaInset|safeAreaBar|alert|confirmationDialog|sheet|fullScreenCover|popover|contextMenu|swipeActions|accessibilityActions|accessibilityAction))\b\s*(?=[({])")
SHEET = re.compile(r"\.(sheet|popover)\b\s*(?=[({])")
SCROLL = re.compile(r"(?<![.\w])(?:Witly\w*)?ScrollView\b")
STEADY = re.compile(r"\.witlySteadyButtons\((?:hasSwitch: true)?\)|\.environment\(\\\.witlyFinger\b")
IS_SHEET = re.compile(r"\.(presentationDetents|presentationDragIndicator|witlySheetHeight)\b")

Part = namedtuple("Part", "path type name start end whole")
Found = namedtuple("Found", "path position end button why whole")
Stays = namedtuple("Stays", "path position end scrolls")
CLOSES = {")": "(", "}": "{", "]": "["}


def brackets_end(code, position):
    """Behind the bracket that closes the one at `position`."""
    depth = 0
    for end in range(position, len(code)):
        depth += code[end] in "({["
        depth -= code[end] in ")}]"
        if depth == 0:
            break
    return end + 1


def call_end(code, position):
    """The end of a call: its brackets, and the closures behind them with their labels."""
    while True:
        rest = re.compile(r"\s*(?:\w+\s*:\s*(?=\{))?").match(code, position)
        at = rest.end()
        if at >= len(code) or code[at] not in "({":
            return position
        if code[at] == "(" and code[position:at].strip() == "" and code[position:at].count("\n"):
            return position
        position = brackets_end(code, at)


def receiver(code, dot):
    """Where the expression starts that a modifier at `dot` belongs to."""
    position = dot
    while True:
        while position and code[position - 1].isspace():
            position -= 1
        start = position
        while position and code[position - 1] in ")}]":
            depth = 0
            while position:
                position -= 1
                depth += code[position] in ")}]"
                depth -= code[position] in "({["
                if depth == 0:
                    break
            label = re.search(r"\}\s*\w+\s*:\s*$", code[:position][-60:])
            if label:
                position -= len(label[0]) - 1
                continue
            while position and code[position - 1].isspace():
                position -= 1
        word = re.search(r"[\w$]+$", code[max(0, position - 80):position])
        if not word:
            return position if position < start else dot
        position -= len(word[0])
        if position and code[position - 1] == ".":
            position -= 1
            continue
        return position


class Views:
    def __init__(self, change):
        self.codes = {path: without_comments(change.text(path), keep_strings=False) for path in change.all_files(FOLDER) if "/MadeUp/" not in path}
        self.parts = {}  # (type, name): parts. Extensions and overloads have more than one.
        self.types = set()
        self.in_path = {}
        for path, code in self.codes.items():
            for match in re.finditer(r"^(?:(?:@\w+(?:\([^)]*\))?|private|fileprivate|final|nonisolated)\s+)*(struct|class|extension)\s+(\w+)", code, re.M):
                start, end = body(code, match.end())
                if match[1] != "extension" and re.search(r":[^{]*\bView\b", code[match.end():start]):
                    self.types.add(match[2])
                for member in re.finditer(r"^    (?:(?:@\w+(?:\([^)]*\))?|private|fileprivate|static|nonisolated)\s+)*(?:var|func)\s+(\w+)", code[start:end], re.M):
                    opening, closing = body(code, start + member.end())
                    # A stored property has no braces of its own, so these belong to what follows it.
                    header = code[start + member.end():opening]
                    if opening == closing or "var" in member[0].split() and re.search(r"[=\n]", header):
                        continue
                    part = Part(path, match[2], member[1], opening, closing, (match.start(), end))
                    self.parts.setdefault((match[2], member[1]), []).append(part)
                    self.in_path.setdefault(path, []).append(part)
    
    def cut(self, code, start, end):
        """The pieces of a span without what is apart from it."""
        pieces, position = [], start
        while True:
            match = APART.search(code, position, end)
            if not match:
                return pieces + [(position, end)]
            pieces.append((position, match.start()))
            position = max(match.end(), min(end, call_end(code, match.end())))
    
    def reach(self, spans):
        """All spans that these show, with the ones that they lead to."""
        seen, result, waiting = set(), [], list(spans)
        while waiting:
            path, kind, start, end = waiting.pop()
            for first, last in self.cut(self.codes[path], start, end):
                result.append((path, first, last))
                for match in re.finditer(r"(?<![\w$])(self\.)?([A-Za-z]\w*)\b(\s*[({])?", self.codes[path][first:last]):
                    before = self.codes[path][first + match.start() - 1:first + match.start()]
                    name = match[2]
                    key = (name, "body") if name in self.types and match[3] else (kind, name) if before != "." or match[1] else None
                    if key in self.parts and key not in seen:
                        seen.add(key)
                        waiting += [(part.path, part.type, part.start, part.end) for part in self.parts[key]]
        return result
    
    def sheets(self):
        """What is shown in a sheet, as far as the text says so."""
        found = list(self.spans(SHEET, lambda code, match: (match.end(), call_end(code, match.end()))))
        for path, parts in self.in_path.items():
            found += [(path, part.type, part.start, part.end) for part in parts if part.name == "body"
                      and any(IS_SHEET.search(self.codes[path], first, last) for first, last in self.cut(self.codes[path], part.start, part.end))]
        return found
    
    def frames(self, pattern, find):
        """The views that show the one closure they get in one of these spans of their own, such as a page whose `content` scrolls."""
        own = {}
        for span in self.spans(pattern, find):
            own.setdefault(span[1], []).append(span)
        found = set()
        for kind, spans in own.items():
            shown = by_path(self.reach(spans))
            for part in self.parts.get((kind, "body"), ()):
                code = self.codes[part.path]
                if (re.findall(r"@ViewBuilder\s+(?:private\s+)?(?:let|var)\s+(\w+)", code[slice(*part.whole)]) == ["content"]
                        and any(inside(shown, part.path, match.start()) for match in re.compile(r"(?<![.\w])content\b").finditer(code, *part.whole))):
                    found.add(kind)
        return found
    
    def handed_to(self, frames):
        """What these get as their closure."""
        if not frames:
            return []
        return list(self.spans(re.compile(r"(?<![.\w])(?:{})\b\s*(?=[({{])".format("|".join(sorted(frames)))), after))
    
    def spans(self, pattern, find):
        for path, parts in self.in_path.items():
            for part in parts:
                for match in pattern.finditer(self.codes[path], part.start, part.end):
                    start, end = find(self.codes[path], match)
                    yield path, part.type, start, end


def after(code, match):
    """The arguments and closures of a call."""
    return match.end(), call_end(code, match.end())


def before(code, match):
    """What a modifier belongs to."""
    return receiver(code, match.start()), match.start()


def inside(spans, path, position):
    return any(start <= position < end for start, end in spans.get(path, ()))


def by_path(spans):
    result = {}
    for path, start, end in spans:
        result.setdefault(path, []).append((start, end))
    return result


def unsteady(change):
    """Every button that a slow drag can press by mistake."""
    views = Views(change)
    in_sheet = by_path(views.reach(views.sheets()))
    scrolls = [span for span in [*views.spans(SCROLL, after), *views.handed_to(views.frames(SCROLL, after))] if inside(in_sheet, span[0], span[2])]
    scrolling = by_path(views.reach(scrolls))
    steady = by_path(views.reach([*views.spans(STEADY, before), *views.handed_to(views.frames(STEADY, before))]))
    
    seen = set()
    # A button of ours asks the finger only if it is made of one that does.
    asks = re.compile(r"\b(?:{})\b|[fF]inger".format("|".join(SHARED)))
    plain = {kind for kind in views.types - SHARED if (kind, "body") in views.parts
             and not any(asks.search(views.codes[part.path], *part.whole) for part in views.parts[kind, "body"])}
    
    for path, parts in views.in_path.items():
        code = views.codes[path]
        for part in parts:
            if part.type in SHARED or part.type not in views.types:
                continue
            for first, last in views.cut(code, part.start, part.end):
                for match in BUTTON.finditer(code, first, last):
                    name, at = match[1], match.start()
                    end = call_end(code, match.end())
                    call = code[at:end]
                    if (path, at) in seen or re.search(r"[fF]inger", call):
                        continue
                    seen.add((path, at))
                    is_steady = name != "Button" and name not in plain
                    if inside(scrolling, path, at) and (name == "Button" or name in SHARED and not inside(steady, path, at)):
                        yield Found(path, at, end, name, "scroll", part.whole)
                    elif SENDS.search(call.split("label:")[0] if name == "Button" else call) and not (is_steady and inside(steady, path, at)):
                        yield Found(path, at, end, name, "sends", part.whole)


STACK = re.compile(r"(?<![.\w])VStack\b\s*(?=[({])")
SCROLLS = re.compile(r"(?:(?:Witly\w*)?ScrollView|List|Form)\b\s*(?!\(\.horizontal)[({]")
TAKES_PULLS = re.compile(r"\.witly(Page)?TakesPulls\(")


def statements(code, start, end):
    """What stands directly in a closure, each with its modifiers. One in an `if` counts too."""
    position = start
    while True:
        found = re.compile(r"[ \n]*(?:(?:\} ?)?(?:if|else)\b[^{\n]*\{|\}|let [^\n]*)?[ \n]*").match(code, position, end)
        if found.end() > position:
            position = found.end()
            continue
        if position >= end:
            return
        first = position
        while position < end:
            position = call_end(code, position) if code[position] in "({" else position + 1
            # The next line belongs to it if it starts with a modifier.
            if position < end and code[position] == "\n" and not re.compile(r"\s*\.").match(code, position, end):
                break
        yield first, min(position, end)


def beside_what_scrolls(change):
    """What stays in place in a sheet above or below something that scrolls, and takes no pull itself."""
    views = Views(change)
    in_sheet = by_path(views.reach(views.sheets()))
    scrolling = by_path(views.reach(views.spans(SCROLL, lambda code, match: (match.end(), call_end(code, match.end())))))
    
    def scrolls(path, kind, start, end, depth=0):
        """Whether it is something that scrolls, or a `private var rows` that is."""
        code = views.codes[path]
        name = re.match(r"(?:self\.)?([a-z]\w*)\b", code[start:end])
        return bool(SCROLLS.match(code, start)) or bool(name) and depth < 3 and any(
            scrolls(path, kind, first, last, depth + 1) for part in views.parts.get((kind, name[1]), ()) if part.path == path for first, last in statements(code, part.start + 1, part.end - 1))
    
    for path, parts in views.in_path.items():
        code = views.codes[path]
        for part in parts:
            for first, last in views.cut(code, part.start, part.end):
                end = call_end(code, last + len(".safeAreaInset"))
                if code.startswith(".safeAreaInset", last) and inside(in_sheet, path, last - 1) and not TAKES_PULLS.search(code, last, end):
                    yield Stays(path, last, end, ())
                for match in STACK.finditer(code, first, last):
                    if not inside(in_sheet, path, match.start()) or inside(scrolling, path, match.start()):
                        continue
                    start, end = body(code, match.end())
                    inside_it = list(statements(code, start + 1, end - 1))
                    moving = tuple(at for at, until in inside_it if scrolls(path, part.type, at, until))
                    for at, until in inside_it if moving else ():
                        if at not in moving and not re.match(r"(Spacer|Divider|switch)\b", code[at:until]) and not TAKES_PULLS.search(code, at, until):
                            yield Stays(path, at, until, moving)
