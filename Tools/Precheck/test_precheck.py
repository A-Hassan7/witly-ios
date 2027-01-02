"""python3 Tools/Precheck/test_precheck.py"""

import argparse
import contextlib
import datetime
import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import kinds  # noqa: E402
import mac  # noqa: E402
import numbers_of_runs as numbers  # noqa: E402
import rules  # noqa: E402
import style  # noqa: E402
from change import Change, Fault, without_comments  # noqa: E402

PROJECT = "ElementX.xcodeproj/project.xcproj"
UI = "UITests/Sources/WitlyThingUITests.swift"
UNIT = "UnitTests/Sources/WitlyThingTests.swift"
APP = "ElementX/Sources/Witly/Ask/WitlyThing.swift"
WORDS = "ElementX/Resources/Localizations/en.lproj/UntranslatedAsk.strings"


class Case(unittest.TestCase):
    def change(self, before, after, message="Change"):
        """A repo with `before` on its base and `after` on a branch. None deletes a file."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        
        def git(*arguments):
            subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false", *arguments], cwd=root, check=True, capture_output=True)
        
        def write(files):
            for path, text in files.items():
                file = root / path
                if text is None:
                    file.unlink()
                    continue
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_text(text)
            git("add", "-A")
        
        git("init", "-q", "-b", "base")
        write({"README.md": "x\n", **before})
        git("commit", "-q", "-m", "Base")
        git("checkout", "-q", "-b", "branch")
        write(after)
        git("commit", "-q", "--allow-empty", "-m", message)
        return Change(root, "base")
    
    def found(self, rule, before, after, message="Change"):
        return [(finding.path, finding.line) for finding in rules.check(self.change(before, after, message), only=[rule])]


class RuleTests(Case):
    def test_ui_test_time(self):
        def test(first_line):
            return ("final class A: XCTestCase {\n    func testAll() {\n" + first_line +
                    "        for name in [\"a\", \"b\", \"c\", \"d\"] {\n            for isDark in [true, false] {\n                check(name)\n            }\n        }\n    }\n"
                    "    private func check(_ name: String) {\n        let app = XCUIApplication()\n        app.launch()\n        Thread.sleep(forTimeInterval: 4)\n    }\n}\n")
        self.assertEqual(self.found("ui-test-time", {}, {UI: test("")}), [(UI, 2)])
        self.assertEqual(self.found("ui-test-time", {}, {UI: test("        executionTimeAllowance = 300\n")}), [])
        self.assertEqual(self.found("ui-test-time", {}, {UI: test("").replace('"a", "b", "c", "d"', '"a"')}), [])
        # One that was there before isn't this change's.
        self.assertEqual(self.found("ui-test-time", {UI: test("")}, {UI: test("") + "// End\n"}), [])
    
    def test_frame_slack(self):
        self.assertEqual(self.found("frame-slack", {}, {UI: "XCTAssertLessThanOrEqual(a.frame.maxY,\n    b.frame.minY)\n"}), [(UI, 1)])
        self.assertEqual(self.found("frame-slack", {}, {UI: "XCTAssertLessThanOrEqual(a.frame.maxY, b.frame.minY + 0.5)\nXCTAssertEqual(a.frame.minX, b, accuracy: 1)\n"
                                                             "XCTAssertEqual(a.label, b.label)\n"}), [])
    
    def test_ui_test_appearance(self):
        self.assertEqual(self.found("ui-test-appearance", {}, {UI: "// Not XCUIDevice.shared.appearance\nXCUIDevice.shared.appearance = .dark\n"}), [(UI, 2)])
    
    def test_snapshot_toolbar(self):
        wrong = "func words() {\n    let all = try app.snapshot().children.map(\\.label)\n}\n"
        self.assertEqual(self.found("snapshot-toolbar", {}, {UI: wrong}), [(UI, 1)])
        self.assertEqual(self.found("snapshot-toolbar", {}, {UI: wrong.replace("children", "children.filter { $0.elementType != .toolbar }")}), [])
    
    def test_cgfloat_expect(self):
        wrong = "func place(offset: Double) {\n    let moved = max(0, offset)\n    #expect(view.contentOffset.y == moved)\n}\n"
        self.assertEqual(self.found("cgfloat-expect", {}, {UNIT: wrong}), [(UNIT, 3)])
        self.assertEqual(self.found("cgfloat-expect", {}, {UNIT: wrong.replace("== moved", "== CGFloat(moved)")}), [])
        self.assertEqual(self.found("cgfloat-expect", {}, {UNIT: wrong.replace("Double", "CGFloat")}), [])
    
    def test_steady_buttons(self):
        def sheet(content, after="", more=""):
            return ("struct WitlyThing: View {\n    @Environment(\\.dismiss) private var dismiss\n    var body: some View {\n        ScrollView {\n            VStack { rows }" + after +
                    "\n        }\n        .presentationDetents([.large])\n    }\n    private var rows: some View {\n        " + content + "\n    }\n}\n" + more)
        
        def found(text, before=None):
            return self.found("steady-buttons", {APP: before} if before else {}, {APP: text})
        
        steady = "\n                .witlySteadyButtons()"
        plain, shared = "Button(action: open) { Text(name) }", "WitlyMainButton(title: name, action: open)"
        self.assertEqual(found(sheet(plain)), [(APP, 10)])
        self.assertEqual(found(sheet(plain, steady)), [(APP, 11)])
        self.assertEqual(found(sheet(shared)), [(APP, 10)])
        self.assertEqual(found(sheet(shared, steady)), [])
        self.assertEqual(found(sheet(shared, "\n                .environment(\\.witlyFinger, finger)")), [])
        self.assertEqual(found(sheet("Button(action: finger.pressing(open)) { Text(name) }")), [])
        self.assertEqual(found(sheet("// precheck:ignore steady-buttons: opens a page, and nothing scrolls\n        " + plain)), [])
        # In another view of the sheet too, but not in a toolbar, on a page that is no sheet, or where a type is only named.
        row = "struct WitlyThingRow: View {\n    var body: some View {\n        " + plain + "\n    }\n}\n"
        self.assertEqual(found(sheet("WitlyThingRow()", more=row)), [(APP, 15)])
        self.assertEqual(found(sheet("Text(WitlyThingRow.name)", more=row)), [])
        self.assertEqual(found(sheet("Text(name).toolbar { " + plain + " }")), [])
        self.assertEqual(found(sheet("Menu { " + plain + " } label: { Text(name) }")), [])
        self.assertEqual(found(sheet(plain).replace(".presentationDetents([.large])", ".padding()")), [])
        # What was there before isn't this change's.
        self.assertEqual(found(sheet(plain) + "// End\n", sheet(plain)), [])
    
    def test_red_button_rest(self):
        def sheet(role, after="", more=""):
            return ("struct WitlyThing: View {\n    var body: some View {\n        WitlySteadyButton(" + role + ") {\n            context.send(viewAction: .delete)\n        } label: {\n"
                    "            Text(name)\n        }\n        .buttonStyle(WitlyMainButtonStyle(isDestructive: true))" + after + "\n    }\n}\n" + more)
        
        def found(text, before=None, path=APP):
            return self.found("red-button-rest", {path: before} if before else {}, {path: text})
        
        red, rests = "role: .destructive", "\n        .witlyWaitsUnderFirstTap()"
        self.assertEqual(found(sheet(red)), [(APP, 3)])
        self.assertEqual(found(sheet("title(of: thing), role: deletes ? .destructive : nil")), [(APP, 3)])
        self.assertEqual(found(sheet(red), path="ElementX/Sources/Screens/Thing.swift"), [("ElementX/Sources/Screens/Thing.swift", 3)])
        self.assertEqual(found(sheet(red, rests)), [])
        self.assertEqual(found(sheet(red, "\n        .environment(\\.witlyTapRest, rest)")), [])
        self.assertEqual(found(sheet(red, more="let shown = buttons.environment(\\.witlyTapRest, rest)\n")), [])
        self.assertEqual(found(sheet(red, more="let open = { WitlyLateTaps.shared.stop(for: time) }\n")), [])
        self.assertEqual(found(sheet(red, more="let page = buttons.modifier(WitlyThingRest(context: context))\n")), [])
        # Another one that waits says nothing about this one.
        self.assertEqual(found(sheet(red, more=sheet(red, rests))), [(APP, 3)])
        self.assertEqual(found(sheet("title")), [])
        self.assertEqual(found(sheet("role: nil").replace("Text(name)", "Button(role: .destructive) { }")), [])
        self.assertEqual(found(sheet(red).replace("        WitlySteady", "        // precheck:ignore red-button-rest: it only asks first\n        WitlySteady")), [])
        # What was there before isn't this change's, unless it has lost its rest.
        self.assertEqual(found(sheet(red) + "// End\n", sheet(red)), [])
        self.assertEqual(found(sheet(red), sheet(red, rests)), [(APP, 3)])
    
    def test_own_tap_rest(self):
        def found(code, path=APP):
            return self.found("own-tap-rest", {}, {path: code})
        
        self.assertEqual(found("view\n    .onTapGesture { }\n"), [(APP, 2)])
        self.assertEqual(found("view\n    .onTapGesture { open() }\n"), [])
        self.assertEqual(found("guard openedAt.duration(to: now) >= rest else { return }\n"), [(APP, 1)])
        self.assertEqual(found("guard .now - lastTappedAt > rest else { return }\n"), [(APP, 1)])
        self.assertEqual(found("let age = loadedAt.duration(to: now)\n"), [])
        waits = "view\n    .allowsHitTesting(takesTaps)\n    .task {\n        try? await Task.sleep(for: .seconds(1))\n        %s = true\n    }\n"
        self.assertEqual(found(waits % "takesTaps"), [(APP, 4)])
        self.assertEqual(found(waits % "isLoaded"), [])
        self.assertEqual(found("view.onTapGesture { }\n", "ElementX/Sources/Witly/Common/WitlyLateTaps.swift"), [])
        self.assertEqual(found("view.onTapGesture { } // precheck:ignore own-tap-rest: it closes the keyboard\n"), [])
    
    def test_unmarked_foot(self):
        page = "list\n    .safeAreaInset(edge: .bottom, spacing: 0) {\n        if isOpen {\n            button\n        }\n    }\n    .padding()\n"
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page}), [(APP, 2)])
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page.replace("safeAreaInset", "safeAreaBar")}), [(APP, 2)])
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page.replace("button\n", "button.witlyIsFoot()\n")}), [])
        # Elsewhere on the page it says nothing about this one.
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page + "button.witlyIsFoot()\n"}), [(APP, 2)])
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page.replace(".bottom", ".top")}), [])
        self.assertEqual(self.found("unmarked-foot", {}, {APP: page.replace("    .safe", "    // precheck:ignore unmarked-foot: the field in it is marked\n    .safe")}), [])
        # What was there before isn't this change's.
        self.assertEqual(self.found("unmarked-foot", {APP: page}, {APP: page + "// End\n"}), [])
    
    def test_function_by_name(self):
        def found(code, before="", path=APP):
            text = "final class WitlyThing {\n    static let shared: WitlyThing = {\n        let thing = WitlyThing()\n        " + code + "\n        return thing\n    }()\n    " + before + "func watch(_ window: UIWindow) { }\n}\n"
            return self.found("function-by-name", {}, {path: text})
        
        self.assertEqual(found("windows.forEach(thing.watch)"), [(APP, 4)])
        self.assertEqual(found("work = { windows.filter(\\.isKey).forEach(watch) }"), [(APP, 4)])
        self.assertEqual(found("windows.forEach { thing.watch($0) }"), [])
        self.assertEqual(found("windows.forEach(thing.watch)", before="nonisolated "), [])
        # Key paths, initialisers, values, and functions that this file doesn't have.
        for code in ["windows.map(\\.screen)", "windows.map(Thing.init)", "windows.contains(window)", "names.filter(known.contains)"]:
            self.assertEqual(found(code), [], code)
        self.assertEqual(found("windows.forEach(thing.watch)", path="ElementX/Sources/Other/Thing.swift"), [])
        # It compiles in a function, and in a static property that is asked each time.
        for start in ["func look() {", "static var all: Int {"]:
            code = "struct WitlyThing {\n    " + start + "\n        windows.forEach(watch)\n    }\n    func watch(_ window: UIWindow) { }\n}\n"
            self.assertEqual(self.found("function-by-name", {}, {APP: code}), [], start)
    
    def test_steady_buttons_in_a_frame(self):
        frame = ("struct WitlyFrame<Content: View>: View {{\n    @ViewBuilder let content: Content\n    var body: some View {{\n        ScrollView {{\n"
                 "            VStack {{ content }}{}\n        }}\n    }}\n}}\n")
        
        def found(button, after="", more=""):
            sheet = ("struct WitlyThing: View {\n    var body: some View {\n        WitlyFrame {\n            " + button +
                     "\n        }\n        .presentationDetents([.large])\n    }\n}\n")
            return self.found("steady-buttons", {}, {APP: sheet + frame.format(after) + more})
        
        steady = "\n                .witlySteadyButtons()"
        plain, shared = "Button(action: open) { Text(name) }", "WitlyPillButton(title: name, action: open)"
        self.assertEqual(found(plain), [(APP, 4)])
        self.assertEqual(found(plain, steady), [(APP, 4)])
        self.assertEqual(found(shared), [(APP, 4)])
        self.assertEqual(found(shared, steady), [])
        self.assertEqual(found("WitlySteadyButton(action: open) { Text(name) }", steady), [])
        # Another sheet that is steady around the same frame says nothing about this one.
        other = ("struct WitlyOther: View {\n    var body: some View {\n        ScrollView {\n            WitlyFrame { rows }" + steady +
                 "\n        }\n    }\n}\n")
        self.assertEqual(found(shared, more=other), [(APP, 4)])
    
    def test_steady_buttons_that_send(self):
        def page(button, after=""):
            return "struct WitlyThing: View {\n    var body: some View {\n        VStack {\n            " + button + "\n        }" + after + "\n    }\n}\n"
        
        def found(text, before=None):
            return self.found("steady-buttons", {APP: before} if before else {}, {APP: text})
        
        send = "WitlyMainButton(title: name, action: confirm)"
        self.assertEqual(found(page(send)), [(APP, 4)])
        self.assertEqual(found(page("WitlyThingButton(title: name) { viewModel.make(kind) }")), [(APP, 4)])
        self.assertEqual(found(page(send, "\n        .witlySteadyButtons()")), [])
        self.assertEqual(found(page(send, "\n        .witlySteadyButtons(hasSwitch: true)")), [])
        self.assertEqual(found(page("WitlyMainButton(title: name) { context.send(viewAction: .close) }")), [])
        # A button of ours is steady only if it is made of one that is.
        steady, own = "\n        .witlySteadyButtons()", "WitlyThingButton { viewModel.make(kind) }"
        made = "struct WitlyThingButton: View {{\n    let action: () -> Void\n    var body: some View {{\n        {}(action: action) {{ Text(name) }}\n    }}\n}}\n"
        self.assertEqual(found(page(own, steady) + made.format("Button")), [(APP, 4)])
        self.assertEqual(found(page(own, steady) + made.format("WitlySteadyButton")), [])
        # The button is the same, but nothing around it is steady any more.
        self.assertEqual(found(page(send), page(send, "\n        .witlySteadyButtons()") ), [(APP, 4)])
    
    def test_takes_pulls(self):
        def sheet(above, content="ScrollView { rows }", after=".presentationDetents([.large])", more=""):
            return ("struct WitlyThing: View {\n    var body: some View {\n        VStack(spacing: 0) {\n            " + above + "\n            " + content +
                    "\n        }\n        " + after + "\n    }\n" + more + "}\n")
        
        def found(text, before=None):
            return self.found("takes-pulls", {APP: before} if before else {}, {APP: text})
        
        header = "WitlySheetHeader(title: name) { dismiss() }"
        self.assertEqual(found(sheet(header)), [(APP, 4)])
        self.assertEqual(found(sheet(header + "\n                .witlyTakesPulls()")), [])
        self.assertEqual(found(sheet(header + ".witlyTakesPulls(isFull)")), [])
        self.assertEqual(found(sheet("if isNew {\n                " + header + "\n            }")), [(APP, 5)])
        self.assertEqual(found(sheet("// precheck:ignore takes-pulls: never higher than half the screen\n            " + header)), [])
        # What scrolls can have a name, and be a list.
        rows = "    private var rows: some View {\n        List(names) { Text($0) }\n    }\n"
        self.assertEqual(found(sheet(header, "rows", more=rows)), [(APP, 4)])
        self.assertEqual(found(sheet(header, "rows")), [])
        # Not on a page, beside what goes sideways, or where all of it scrolls.
        self.assertEqual(found(sheet(header, after=".padding()")), [])
        self.assertEqual(found(sheet(header, "ScrollView(.horizontal) { rows }")), [])
        self.assertEqual(found(sheet(header).replace("VStack(spacing: 0) {", "ScrollView { VStack(spacing: 0) {").replace("\n        }\n", "\n        } }\n")), [])
        self.assertEqual(found(sheet("Spacer()")), [])
        # Buttons at the lower edge.
        self.assertEqual(found(sheet("Spacer()", after=".safeAreaInset(edge: .bottom) { buttons }\n        .presentationDetents([.large])")), [(APP, 7)])
        self.assertEqual(found(sheet("Spacer()", after=".safeAreaInset(edge: .bottom) { buttons.witlyTakesPulls() }\n        .presentationDetents([.large])")), [])
        # What was there before isn't this change's, unless it took pulls or what scrolls is new.
        self.assertEqual(found(sheet(header) + "// End\n", sheet(header)), [])
        self.assertEqual(found(sheet(header), sheet(header + ".witlyTakesPulls()")), [(APP, 4)])
        self.assertEqual(found(sheet(header), sheet(header, "rows")), [(APP, 4)])
    
    def test_a_rule_that_only_warns(self):
        self.assertEqual(rules.ONLY_WARN, {"takes-pulls"})
        rules.ONLY_WARN.add("steady-buttons")
        self.addCleanup(rules.ONLY_WARN.discard, "steady-buttons")
        levels = {rule: level for level, (_, _, rule, _) in rules.with_levels([rules.Finding(APP, 1, "steady-buttons", ""), rules.Finding(APP, 1, "seam", "")])}
        self.assertEqual(levels, {"steady-buttons": "warning", "seam": "error"})
    
    def test_ignored_is_shown_and_covers_one_line(self):
        rule, line = "ui-test-appearance", "XCUIDevice.shared.appearance = .dark"
        comment = "// precheck:ignore ui-test-appearance: only on an iPad"
        
        def looked(text):
            found, ignored = rules.look(self.change({}, {UI: text}), only=[rule])
            return [finding.line for finding in found], [(one.line, one.reason) for one in ignored]
        
        self.assertEqual(looked("{} {}\n{}\n".format(line, comment, line)), ([2], [(1, "only on an iPad")]))
        self.assertEqual(looked("{}\n{}\n{}\n".format(comment, line, line)), ([3], [(2, "only on an iPad")]))
        self.assertEqual(looked("// precheck:ignore ui-test-appearance:\n{}\n".format(line)), ([2], []))
        self.assertEqual(looked("{} {}\n".format(line, comment.replace("appearance", "time"))), ([1], []))
        for on_github, start in ((False, "  {}:1: only on an iPad [{}]".format(UI, rule)), (True, "::notice file={},line=1,".format(UI))):
            told = io.StringIO()
            with contextlib.redirect_stdout(told):
                rules.show_ignored([rules.Ignored(UI, 1, rule, "only on an iPad")], on_github)
            self.assertTrue(told.getvalue().splitlines()[1].startswith(start), told.getvalue())
        self.assertEqual(rules.count_of([1, 2]), ", 2 ignored")
        change = self.change({}, {APP: "a()\n" * 50}, "Change\n\nDocs: none, nothing to see")
        self.assertEqual([one.reason for one in rules.look(change, only=["docs"])[1]], ["nothing to see"])
    
    def test_imports(self):
        self.assertEqual(self.found("test-imports", {}, {UNIT: "import Testing\nlet room = RoomSDKMock()\n"}), [(UNIT, 2)])
        self.assertEqual(self.found("test-imports", {}, {UNIT: "import MatrixRustSDKMocks\nlet room = RoomSDKMock()\n"}), [])
        self.assertEqual(self.found("test-imports", {}, {UNIT: "import SDKMocks\n"}), [(UNIT, 1)])
        self.assertEqual(self.found("test-imports", {}, {UNIT: "import SwiftUI\nlet size: CGFloat = 1\nlet all = Set<AnyCancellable>()\n"}), [])
    
    def test_arguments_actor(self):
        test = "struct A {\n    %senum Sheet: CaseIterable { case one, two }\n    @Test(arguments: %s)\n    func shows() { }\n}\n"
        self.assertEqual(self.found("test-arguments-actor", {}, {UNIT: test % ("", "Sheet.allCases.filter { $0 != .one }")}), [(UNIT, 3)])
        self.assertEqual(self.found("test-arguments-actor", {}, {UNIT: test % ("nonisolated ", "Sheet.allCases.filter { $0 != .one }")}), [])
        self.assertEqual(self.found("test-arguments-actor", {}, {UNIT: test % ("", "Sheet.allCases")}), [])
        self.assertEqual(self.found("test-arguments-actor", {}, {UNIT: test % ("", "[Sheet.one, .two]")}), [])
        words = "enum Words {\n    %sstatic let codes = [1]\n}\n"
        self.assertEqual(self.found("test-arguments-actor", {APP: words % ""}, {UNIT: test % ("", "Words.codes")}), [(UNIT, 3)])
        self.assertEqual(self.found("test-arguments-actor", {APP: words % "nonisolated "}, {UNIT: test % ("", "Words.codes")}), [])
    
    def test_arguments_actor_of_another_test_file(self):
        # As in #398.
        other = "UnitTests/Sources/WitlyOtherTests.swift"
        test = "struct A {\n    @Test(\"Empty\", arguments: [nil, WitlyChat.source])\n    func empty(number: Int?) { }\n}\n"
        chat = "final class WitlyChat {\n    static let source = 20\n}\n"
        
        def found(text):
            return self.found("test-arguments-actor", {other: text}, {UNIT: test})
        
        self.assertEqual(found(chat), [(UNIT, 2)])
        self.assertEqual(found(chat.replace("static", "nonisolated static")), [])
        self.assertEqual(found("nonisolated " + chat), [])
        self.assertEqual(found("final class WitlyChat { }\nnonisolated extension WitlyChat {\n    static let source = 20\n}\n"), [])
        self.assertEqual(found(chat.replace("final class", "actor")), [])
    
    def test_member_twice(self):
        def found(text, before=None):
            return self.found("member-twice", {UNIT: before} if before else {}, {UNIT: text})
        
        # As in #393 and #395.
        one = "    private static func scrollView(in view: UIView) -> UIScrollView? {\n        nil\n    }\n"
        suite = "struct A {\n%s    func other() { }\n%s}\n"
        self.assertEqual(found(suite % (one, one)), [(UNIT, 6)])
        self.assertEqual(found(suite % (one, one.replace("in view: UIView", "in other:UIView"))), [(UNIT, 6)])
        self.assertEqual(found(suite % (one, "") + "extension A {\n" + one + "}\n"), [(UNIT, 8)])
        self.assertEqual(found(suite % ("    let a = 1\n", "    var a: Int { 2 }\n")), [(UNIT, 4)])
        self.assertEqual(found(suite % ("    init(a: Int = 1) { }\n", "    init(a: Int) { }\n")), [(UNIT, 4)])
        # Overloads, and what is in another type, a function or another build.
        for before, after in [("in view: UIView", "of view: UIView"), ("in view: UIView", "in view: UIWindow"), ("in view: UIView", "in view: UIView, at: Int"), ("UIScrollView?", "UITableView?"),
                              ("static ", ""), ("in view: UIView) ->", "in view: UIView) async ->"), ("scrollView(in", "scrollView<T: UIView>(in"), ("    private", "    @available(iOS 27, *) private")]:
            self.assertEqual(found(suite % (one, one.replace(before, after))), [], after)
        self.assertEqual(found(suite % (one, "") + (suite % (one, "")).replace("struct A", "struct B")), [])
        self.assertEqual(found(suite % ("    func a() {\n        let x = 1\n    }\n", "    func b() {\n        let x = 1\n        func a() { }\n    }\n")), [])
        self.assertEqual(found(suite % (one, "#if DEBUG\n" + one + "#endif\n")), [])
        self.assertEqual(found("import struct Some.Thing\n" + suite % ("    func a() {\n        let x = 1\n    }\n", "    func b() {\n        let x = 1\n    }\n")), [])
        self.assertEqual(found("protocol P {\n    func a()\n}\nextension P {\n    func a() { }\n}\n"), [])
        self.assertEqual(found("extension A where T == Int {\n    func a() { }\n}\nextension A where T == String {\n    func a() { }\n}\n"), [])
        # What was there before isn't this change's.
        self.assertEqual(found(suite % (one, one) + "// End\n", suite % (one, one)), [])
        self.assertEqual(found(suite % (one, one), suite % (one, "")), [(UNIT, 6)])
    
    def test_code_in_strings(self):
        # As in WitlyCreationTests and WitlyFirstDeviceServer: strings inside of strings, with braces.
        for text in [r'#"{"a":[\#(b),\#(c(d: "2", e: #","f":null"#))]}"#', r'#"{"a":{\#($0.b ? #","x":"}"# : "")}"#', r'"a \(b ? "{" : "(") c"', r'"\\"', r'#"\("#', r'"""' + '\n{ "a" \\(b("}"))\n' + '"""', r'##"{"#"##', '""']:
            left = without_comments("a = " + text + " + { }", keep_strings=False)
            self.assertEqual("".join(left.split()), "a=+{}", text)
            self.assertEqual(len(left), len("a = " + text + " + { }"))
            self.assertEqual(without_comments("a = " + text + " // b"), "a = " + text + "     ")
        self.assertEqual(without_comments("let a = \"b\nlet c = 1 // d", keep_strings=False).split("\n")[1].strip(), "let c = 1")
    
    def test_member_twice_says_what_it_leaves_out(self):
        change = self.change({}, {UNIT: "struct A {\n    func a() { }\n    func a() { }\n"})
        self.assertEqual(rules.check(change, ["member-twice"]), [])
        self.assertEqual([path for path, _ in change.unread], [UNIT])
    
    def test_swipe_on_its_side(self):
        turn, back, swipe = "XCUIDevice.shared.orientation = .landscapeLeft", "XCUIDevice.shared.orientation = .portrait", "app.swipeUp()"
        
        def found(*lines, more="", before=None):
            text = "final class A: XCTestCase {\n    func testA() {\n" + "".join(line + "\n" for line in lines) + "    }\n" + more + "}\n"
            return [line for _, line in self.found("swipe-on-its-side", {UI: before} if before else {}, {UI: text})]
        
        helper = "    private func %s() {\n        %s\n    }\n"
        self.assertEqual(found(turn, swipe), [4])
        self.assertEqual(found(turn, "for _ in 0..<4 where !field.isHittable {", swipe, "}"), [5])
        self.assertEqual(found(swipe, turn, back, swipe), [])
        self.assertEqual(found(turn, "app.swipe(.up)", "list.swipeUp()"), [])
        # In a helper, or turned by one, as in #386.
        self.assertEqual(found(turn, "scroll()", more=helper % ("scroll", swipe)), [7])
        self.assertEqual(found("turn()", swipe, more=helper % ("turn", turn)), [4])
        self.assertEqual(found("scroll()", more=helper % ("scroll", swipe) + helper % ("testB", turn)), [])
        # The second round begins as the first one ended.
        self.assertEqual(found("for name in names {", swipe, turn, "}"), [4])
        self.assertEqual(found("for name in names {", "defer { " + back + " }", swipe, turn, "}"), [])
        # What may not happen isn't sure. What each branch does is.
        self.assertEqual(found(turn, "if let opener {", swipe, "}"), [])
        self.assertEqual(found(turn, "if swipe < 4 {", swipe, "} else {", "app.swipeDown()", "}"), [5, 7])
        self.assertEqual(found("if isOnSide {", turn, "}", swipe), [])
        self.assertEqual(found("XCUIDevice.shared.orientation = orientation // .landscapeLeft", swipe), [])
        self.assertEqual(found(turn, "swipe()", more=helper % ("swipe", "guard window.width > window.height else { return app.swipeUp() }")), [])
        self.assertEqual(found(swipe, more=helper % ("setUp", turn)), [3])
        # Who only waits for the turn doesn't know it for the swipes. Who asks for it does.
        wide = "app.frame.width > app.frame.height"
        for wait in ["let isTurned = expectation(for: NSPredicate { _, _ in " + wide + " }, evaluatedWith: nil)", "assertBecomesTrue { " + wide + " && self.count > 3 }", "XCTAssertTrue(" + wide + ")"]:
            self.assertEqual(found(turn, wait, swipe), [5], wait)
        for lines in [("if " + wide + " {", "return drag()", "}"), ("let isWide = " + wide, "if isWide { return drag() }"), ("guard app.exists,", wide + " else { return }"), (wide + " ? drag() : rest()",)]:
            self.assertEqual(found(turn, *lines, swipe), [], lines)
    
    def test_hittable_loop(self):
        def found(*lines, before=None):
            text = "final class A: XCTestCase {\n    func testA() {\n" + "".join(line + "\n" for line in lines) + "    }\n}\n"
            return [line for _, line in self.found("hittable-loop", {UI: before} if before else {}, {UI: text})]
        
        claim = 'XCTAssertTrue(keep.isHittable, "Keep")'
        # As in #409.
        self.assertEqual(found("for _ in 0..<15 where !keep.isHittable {", "app.swipe(.up, velocity: .slow)", "}", claim), [3])
        self.assertEqual(found("for _ in 0..<5 where !(keep.exists && keep.isHittable) {", "drag(app, from: 0.4, to: 0.12)", "}", claim), [3])
        self.assertEqual(found("while !keep.isHittable, attempts < 5 {", "app.swipeUp()", "}", claim), [3])
        # It looks at the place too, only taps, scrolls nothing, or is about something else.
        self.assertEqual(found("for _ in 0..<4 where !keep.isHittable || keep.frame.maxY > app.frame.maxY {", "app.swipeUp()", "}", claim), [])
        self.assertEqual(found("for _ in 0..<4 where !keep.isHittable {", "app.swipeUp()", "}", "keep.tap()"), [])
        self.assertEqual(found("for _ in 0..<4 where !keep.isHittable {", "Thread.sleep(forTimeInterval: 1)", "}", claim), [])
        self.assertEqual(found("for _ in 0..<4 where !row.isHittable {", "app.swipeUp()", "}", "row.tap()", claim), [])
        self.assertEqual(found("XCTAssertTrue(app.scroll(toAllOf: keep))", claim), [])
        # What was there before isn't this author's.
        old = "final class A: XCTestCase {\n    func testA() {\nfor _ in 0..<4 where !keep.isHittable {\napp.swipeUp()\n}\n" + claim + "\n    }\n}\n"
        self.assertEqual(self.found("hittable-loop", {UI: old}, {UI: old + "// More\n"}), [])
    
    def test_private_type_as_parameter(self):
        def found(text, before=None):
            return self.found("private-type", {UNIT: before} if before else {}, {UNIT: text})
        
        # As in #336.
        wrong = ("private nonisolated enum Nothing: CaseIterable {\n    case ranOut\n}\n\n@MainActor\nstruct LoginTests {\n"
                 "    @Test(\"Nothing is left (at all)\", arguments: Nothing.allCases)\n    func nothingLeft(after nothing: Nothing) async throws {\n    }\n}\n")
        self.assertEqual(found(wrong), [(UNIT, 1)])
        self.assertEqual(found(wrong.replace("private ", "")), [])
        self.assertEqual(found(wrong.replace("    func", "    private func")), [])
        self.assertEqual(found(wrong.replace("struct Login", "private struct Login")), [])
        self.assertEqual(found(wrong.replace("after nothing: Nothing", "after nothing: [Nothing?], _ two: Int")), [(UNIT, 1)])
        self.assertEqual(found(wrong.replace("(after nothing: Nothing) async throws", "() async throws -> Nothing")), [(UNIT, 1)])
        # Inside of the suite too, and in what makes one.
        inside = "struct A {\n    private enum Way { case one }\n    %s { }\n}\n"
        self.assertEqual(found(inside % "@Test(arguments: [Way.one])\n    func goes(_ way: Way)"), [(UNIT, 2)])
        self.assertEqual(found(inside % "init(way: Way)"), [(UNIT, 2)])
        # What only uses it is fine: a default, a local function, a call, another type of that name, and a name that is the label.
        for fine in ("func goes(_ way: Int = Way.one.number)", "func goes() { func inner(_ way: Way) { } }", "func goes(_ way: Other.Way)", "func goes<Way: Equatable>(_ way: Way)",
                     "func goes(Way: Int)", "private func goes(_ way: Way)", "fileprivate init(way: Way)",
                     "static let all: [Line] = [\n        .init(line: Way.one), .init(lines: [Way.one])\n    ]\n    func none()"):
            self.assertEqual(found(inside % fine), [], fine)
        self.assertEqual(found(inside % "" + "struct B {\n    func goes(_ way: Way) { }\n}\n"), [])
        self.assertEqual(found("private struct A { }\nextension A {\n    func same(as other: A) -> Bool { true }\n}\n"), [])
        # What was there before isn't this change's. One that becomes private is.
        self.assertEqual(found(wrong + "// End\n", wrong), [])
        self.assertEqual(found(wrong, wrong.replace("private ", "")), [(UNIT, 1)])
    
    def test_private_type_with_a_macro(self):
        def found(text):
            return self.found("private-type", {}, {UNIT: text})
        
        # As in #356.
        wrong = "struct ButtonTests {\n    @Observable\n    private final class Making {\n        var isCovered = false\n    }\n}\n"
        self.assertEqual(found(wrong), [(UNIT, 3)])
        self.assertEqual(found(wrong.replace("@Observable\n    private", "@MainActor @Observable private")), [(UNIT, 2)])
        self.assertEqual(found(wrong.replace("private ", "")), [])
        self.assertEqual(found(wrong.replace("private ", "fileprivate ")), [])
        self.assertEqual(found(wrong.replace("@Observable", "@MainActor")), [])
        self.assertEqual(found(wrong.replace("var is", "private(set) var is").replace("private final", "final")), [])
        # At the top of the file it may be private, also what it is in. In something private that is itself inside, it can't be seen either.
        self.assertEqual(found("@Observable\nprivate final class Making {\n    var isCovered = false\n}\n"), [])
        self.assertEqual(found(wrong.replace("private ", "").replace("struct", "private struct")), [])
        self.assertEqual(found("enum All {\n    private " + wrong.replace("private ", "") + "}\n"), [(UNIT, 2)])
        self.assertEqual(found(wrong.replace("    @Observable", "    // precheck:ignore private-type: a macro of our own\n    @Observable private").replace("\n    private final", " final")), [])
    
    def test_name_twice(self):
        other = "ElementX/Sources/Witly/Ask/WitlyOther.swift"
        before = {other: "enum WitlyNote { }\n"}
        self.assertEqual(self.found("name-twice", before, {APP: "struct WitlyNote: View { }\n"}), [(APP, 1)])
        self.assertEqual(self.found("name-twice", {}, {APP: "struct WitlyNote { }\n", other: "enum WitlyNote { }\n"}), [(other, 1), (APP, 1)])
        self.assertEqual(self.found("name-twice", before, {APP: "private struct WitlyNote { }\nstruct A {\n    struct WitlyNote { }\n}\nextension WitlyNote { }\n"}), [])
        self.assertEqual(self.found("name-twice", before, {APP: "#if DEBUG\nstruct WitlyNote { }\n#endif\n"}), [])
        # It moves, and a test may have a name of the app's.
        self.assertEqual(self.found("name-twice", before, {other: None, APP: "enum WitlyNote { }\n"}), [])
        self.assertEqual(self.found("name-twice", before, {UNIT: "enum WitlyNote { }\n"}), [])
    
    def test_project_file(self):
        line = '            { "path": "%s", "target-membership": [ "UnitTests/compile-sources" ] },\n'
        project = {PROJECT: line % "Other.swift"}
        self.assertEqual(self.found("project-file", project, {UNIT: "x\n"}), [(UNIT, 1)])
        self.assertEqual(self.found("project-file", project, {UNIT: "x\n", PROJECT: line % "WitlyThingTests.swift"}), [])
        self.assertEqual(self.found("project-file", {UNIT: "x\n", PROJECT: line % "WitlyThingTests.swift"}, {UNIT: None}), [(PROJECT, 1)])
    
    def test_debug_only(self):
        made_up = {"ElementX/Sources/Witly/MadeUp/WitlyMadeUp.swift": "#if DEBUG\nenum WitlyMadeUp { }\n#endif\n"}
        self.assertEqual(self.found("debug-only", made_up, {APP: "let a = WitlyMadeUp.self\n"}), [(APP, 1)])
        self.assertEqual(self.found("debug-only", made_up, {APP: "#if DEBUG\nlet a = WitlyMadeUp.self\n#endif\n// WitlyMadeUp\n"}), [])
        self.assertEqual(self.found("debug-only", made_up, {APP: "#if DEBUG\n#else\nlet a = WitlyMadeUp.self\n#endif\n"}), [(APP, 3)])
    
    def test_straight_apostrophe(self):
        self.assertEqual(self.found("straight-apostrophe", {}, {WORDS: '"a" = "You\'re out";\n"b" = "You’re out";\n'}), [(WORDS, 1)])
    
    def test_words_in_code(self):
        self.assertEqual(self.found("words-in-code", {}, {APP: 'Text("Getting \\(name) ready…")\n'}), [(APP, 1)])
        self.assertEqual(self.found("words-in-code", {}, {APP: 'Text(UntranslatedL10n.ready)\nText("\\(count)")\nImage("Dub")\n// Text("Old words")\n'}), [])
        self.assertEqual(self.found("words-in-code", {}, {APP: 'struct A_Previews: PreviewProvider {\n    Text("Some words")\n}\n'}), [])
        self.assertEqual(self.found("words-in-code", {}, {APP: '// precheck:ignore words-in-code: the name of a company\nText("Powered by KLIPY")\n'}), [])
        self.assertEqual(self.found("words-in-code", {}, {APP: '// precheck:ignore words-in-code:\nText("Powered by KLIPY")\n'}), [(APP, 2)])
    
    def test_old_words(self):
        before = {WORDS: '"a" = "Image";\n"b" = "Reply";\n', UI: 'app.buttons["Image"].tap()\napp.buttons["Reply"].tap()\n'}
        self.assertEqual(self.found("test-old-words", before, {WORDS: '"a" = "Photo";\n"b" = "Reply";\n'}), [(UI, 1)])
        self.assertEqual(self.found("test-old-words", before, {WORDS: '"a" = "Photo";\n"b" = "Reply";\n"c" = "Image";\n'}), [])
    
    def test_seam(self):
        core = "ElementX/Sources/Screens/Room.swift"
        row = "| 7 (bar) | `Room.swift` | x |\n"
        self.assertEqual(self.found("seam", {"PATCHES.md": row}, {core: "a() // WITLY SEAM (tabs)\n"}), [(core, 1)])
        self.assertEqual(self.found("seam", {"PATCHES.md": row}, {core: "a() // WITLY SEAM (bar)\n"}), [])
        self.assertEqual(self.found("seam", {"PATCHES.md": row}, {"PATCHES.md": row + "| 7 (tabs) | `Room.swift` | x |\n"}), [("PATCHES.md", 2)])
        self.assertEqual(self.found("seam", {"PATCHES.md": row}, {"PATCHES.md": row + "| 8 (tabs) | `Room.swift` | x |\n"}), [])
        self.assertEqual(self.found("seam", {"PATCHES.md": row}, {"PATCHES.md": "| 7 (bar) | `Room.swift` | more |\n"}), [])
        # A row that has no name yet may get one. A second row of its number may not, wherever it is.
        nameless = "| 7 | `Room.swift` | x |\n"
        self.assertEqual(self.found("seam", {"PATCHES.md": nameless}, {"PATCHES.md": row}), [])
        self.assertEqual(self.found("seam", {"PATCHES.md": nameless}, {"PATCHES.md": nameless + row}), [("PATCHES.md", 2)])
        self.assertEqual(self.found("seam", {"PATCHES.md": nameless}, {"PATCHES.md": row + nameless}), [("PATCHES.md", 1)])
        # The base got the row without a name only after the branch began, so it is another one.
        change = self.change({"PATCHES.md": "x\n"}, {"PATCHES.md": "x\n" + row})
        for command in (["checkout", "-q", "base"], ["commit", "-q", "-am", "Row"], ["checkout", "-q", "branch"]):
            if command[0] == "commit":
                (change.root / "PATCHES.md").write_text("x\n" + nameless)
            subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false", *command], cwd=change.root, check=True)
        found = rules.check(Change(change.root, "base"), only=["seam"])
        self.assertEqual([finding.line for finding in found], [2])
        self.assertIn("a row without a name", found[0].message)
    
    def test_docs(self):
        long = {APP: "a()\n" * 50}
        self.assertEqual(self.found("docs", {}, long), [(APP, 1)])
        self.assertEqual(self.found("docs", {}, {APP: "a()\n" * 5}), [])
        self.assertEqual(self.found("docs", {}, {**long, "PATCHES.md": "x\n"}), [])
        self.assertEqual(self.found("docs", {}, long, "Move it\n\nDocs: none, only moved"), [])
    
    def test_every_rule_has_a_test_and_evidence(self):
        text = Path(__file__).read_text()
        for name, evidence, _ in rules.RULES:
            self.assertIn('"{}"'.format(name), text)
            self.assertTrue(evidence)


class KindTests(Case):
    def kind(self, before, after):
        return kinds.classify(self.change(before, after))[0]
    
    def test_kinds(self):
        self.assertEqual(self.kind({}, {"docs/a.md": "x\n", "ElementX/Sources/Witly/AGENTS.md": "x\n"}), kinds.DOCS_ONLY)
        self.assertEqual(self.kind({APP: "a()\n"}, {APP: "b()\n"}), kinds.SMALL)
        self.assertEqual(self.kind({}, {APP: "b()\n"}), kinds.NORMAL)  # A new file.
        self.assertEqual(self.kind({APP: "a()\n"}, {APP: "b()\n" * 80}), kinds.NORMAL)
        for path in ("ElementX/Sources/Witly/Brand/WitlyTokens.swift", "project.yml", "ElementX/SupportingFiles/target.yml", "UITests/Sources/Application.swift",
                     "ElementX/Sources/Screens/AppLock/AppLockScreen.swift", "ElementX/Sources/Witly/Settings/WitlyAccountDeletionScreen.swift"):
            self.assertEqual(self.kind({path: "a\n"}, {path: "b\n"}), kinds.SHARED_OR_RISKY, path)
        self.assertEqual(self.kind({APP: "a()\n"}, {APP: "session.logout()\n"}), kinds.SHARED_OR_RISKY)
        self.assertEqual(self.kind({UNIT: "a()\n"}, {UNIT: "session.logout()\n"}), kinds.SMALL)
    
    def test_changes_of_the_checks_are_no_docs(self):
        for path in (".github/workflows/a.yml", "ci_scripts/lint_linux.sh", ".githooks/pre-push", "Tools/Precheck/rules.py", ".gitattributes"):
            self.assertEqual(self.kind({}, {path: "x\n", "docs/a.md": "x\n"}), kinds.CHECKS_ONLY, path)
        kind, reasons = kinds.classify(self.change({APP: "a()\n"}, {APP: "b()\n", "ci_scripts/lint_linux.sh": "exit 0\n"}))
        self.assertEqual(kind, kinds.SMALL)
        self.assertIn("lint_linux.sh", reasons[-1])
        self.assertIn("careful review", kinds.next_step(kinds.CHECKS_ONLY, []))
    
    # One changed condition in each of these came out as small in the review of #245.
    RISKY = ["Services/" + name for name in (
        "UserSession/UserSessionStore", "UserSession/UserSessionManager", "UserSession/RestorationToken", "UserSession/SessionDirectories", "Client/ClientFactory",
        "Client/ClientProxy", "Timeline/TimelineController/TimelineController", "Room/JoinedRoomProxy", "Keychain/KeychainController")] + [
        "Screens/Timeline/TimelineInteractionHandler", "Screens/BlockedUsersScreen/BlockedUsersScreenViewModel",
        "Screens/DeclineAndBlockScreen/DeclineAndBlockScreenViewModel", "Screens/ManageRoomMemberSheet/ManageRoomMemberSheetViewModel",
        "Screens/KnockRequestsListScreen/KnockRequestsListScreenViewModel", "Screens/Onboarding/IdentityConfirmationScreen/IdentityConfirmationScreenViewModel"] + ["Witly/" + name for name in (
        "Services/SupabaseOAuthPresenter", "Services/AGChatAPIClient", "Services/WitlyInstallationSessionProvisioning", "Element/WitlyMissingIdentityRepair",
        "Element/WitlyInstallationCredentialStore", "Element/WitlyMatrix4SDefaultKeyRemoteProbe", "Ask/WitlyAssistant", "Settings/WitlyAccountManagementScreenViewModel",
        "You/WitlyBlockedPeopleScreen", "Groups/WitlyPersonModel", "Groups/View/WitlyJoinRequestsScreen", "Requests/WitlyRequests", "Create/WitlyCreationService", "Create/WitlyCreationStore")]
    
    def test_risky_by_path(self):
        before = {"ElementX/Sources/{}.swift".format(name): "if a { b() }\n" for name in self.RISKY}
        for path in before:
            change = self.change({path: before[path]}, {path: "if !a { b() }\n"})
            kind, reasons = kinds.classify(change)
            self.assertEqual(kind, kinds.SHARED_OR_RISKY, path)
            self.assertTrue(reasons[0].startswith("risky"), path)
            self.assertIn("Xcode Cloud", kinds.next_step(kind, reasons))
            self.assertFalse(kinds.is_shared(reasons))
    
    def test_risky_by_what_the_file_says(self):
        for word in ("credits.isUsedUp", "delete(id)", "canDeleteAccount", "session.signOut()", "actions.send(file)", "recoveryCode", "appLockService", "accessToken", "banUser(id)", "model.ban(person)", "kickUser(id)", "ignoreUser(id)", "unblock(person)", "declineInvitation()", "onDecline", "isIgnored", "draft.make(in: store)", "sendTitle", "Button(role: .destructive)"):
            before = "func a() {{\n    {}\n}}\nfunc b() {{\n    if a { c() }\n}}\n".replace("{{", "{").replace("}}", "}").replace("{}", word)
            self.assertEqual(self.kind({APP: before}, {APP: before.replace("if a", "if !a")}), kinds.SHARED_OR_RISKY, word)
            # Also when the change takes it away.
            self.assertEqual(self.kind({APP: before}, {APP: before.replace(word, "d()")}), kinds.SHARED_OR_RISKY, word)
        for word in ("banner.show()", "blockquote", "DispatchQueue.main.async(execute: block)", "bandwidth"):
            self.assertEqual(self.kind({APP: word + "\na()\n"}, {APP: word + "\nb()\n"}), kinds.SMALL, word)
        self.assertEqual(self.kind({APP: "// About credits\na()\n"}, {APP: "// About credits\nb()\n"}), kinds.SMALL)
        change = self.change({"ElementX/Sources/Witly/Brand/A.swift": "a()\n"}, {"ElementX/Sources/Witly/Brand/A.swift": "b()\n"})
        self.assertNotIn("Xcode Cloud", kinds.next_step(*kinds.classify(change)))
        self.assertTrue(kinds.is_shared(kinds.classify(change)[1]))
        # What it doesn't know isn't small.
        self.assertEqual(self.kind({}, {"ElementX/Sources/Witly/Ask/Look.metal": "x\n"}), kinds.SHARED_OR_RISKY)
    
    def test_git_settings_change_nothing(self):
        files = {APP: "a()\nb()\n\n\nc()\n"}, {APP: "x()\nb()\n\n\ny()\n", "docs/a b/c.md": "x\n"}
        usual = self.change(*files)
        for setting, value in (("diff.noprefix", "true"), ("diff.mnemonicPrefix", "true"), ("diff.srcPrefix", "x/"), ("diff.dstPrefix", "y/"), ("diff.interHunkContext", "9"),
                               ("diff.context", "5"), ("diff.renames", "copies"), ("diff.relative", "true"), ("color.ui", "always"), ("diff.external", "true")):
            root = self.change(*files).root
            subprocess.run(["git", "config", setting, value], cwd=root, check=True)
            change = Change(root, "base")
            self.assertEqual({path: (file.added, file.removed) for path, file in change.files.items()}, {path: (file.added, file.removed) for path, file in usual.files.items()}, setting)
        with self.assertRaises(Fault):
            usual._parse("diff --git A.swift A.swift\n")
    
    def test_words_and_the_project(self):
        self.assertEqual(self.kind({WORDS: '"a" = "One";\n'}, {WORDS: '"a" = "One";\n"b" = "Two";\n'}), kinds.SMALL)
        self.assertEqual(self.kind({WORDS: '"a" = "One";\n'}, {WORDS: '"a" = "Two";\n'}), kinds.SHARED_OR_RISKY)
        line = '            { "path": "%s.swift", "target-membership": [ "UnitTests/compile-sources" ] },\n'
        self.assertEqual(self.kind({PROJECT: line % "A"}, {PROJECT: line % "A" + line % "B", UNIT: "x\n"}), kinds.NORMAL)
        self.assertEqual(self.kind({PROJECT: line % "A"}, {PROJECT: line % "A" + '"SWIFT_VERSION": "7",\n'}), kinds.SHARED_OR_RISKY)


class ChoiceTests(Case):
    def test_changed_and_related(self):
        suite = "import Testing\nstruct %s {\n    @Test func a() { WitlyThing() }\n}\n"
        ui = "final class WitlyThingUITests: XCTestCase {\n    func testOne() {\n        one()\n    }\n    \n    func testTwo() {\n        two()\n    }\n}\n"
        before = {APP: "struct WitlyThing { }\n", UNIT: suite % "WitlyThingTests", "UnitTests/Sources/OtherTests.swift": "struct OtherTests {\n    @Test func a() { }\n}\n", UI: ui}
        chosen, left = mac.choose(self.change(before, {APP: "struct WitlyThing { let a = 1 }\n"}))
        self.assertEqual(sorted(chosen), ["UITests/WitlyThingUITests", "UnitTests/WitlyThingTests"])
        self.assertEqual(left, [])
        chosen, _ = mac.choose(self.change(before, {UI: ui.replace("two()", "three()")}))
        self.assertEqual(sorted(chosen), ["UITests/WitlyThingUITests/testTwo"])
        # A helper can change every test.
        chosen, _ = mac.choose(self.change(before, {UI: ui.replace("\n}\n", "\n    func help() { }\n}\n")}))
        self.assertEqual(sorted(chosen), ["UITests/WitlyThingUITests"])
    
    def test_first_errors(self):
        twice = "/repo/Ask/Models.swift:70:18: error: invalid redeclaration of 'Note'"
        follows = "/repo/Ask/Models.swift:15:15: error: 'Note' is ambiguous for type lookup in this context"
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "log"
            told = set()
            for lines in ([twice, follows], [follows, twice, twice]):
                log.write_text("CompileSwift normal\n" + "\n".join(lines) + "\n")
                told.add(mac.first_errors(log, "/repo"))
            self.assertEqual(told, {"Ask/Models.swift:70: invalid redeclaration of 'Note' | Ask/Models.swift:15: 'Note' is ambiguous for type lookup in this context"})
            log.write_text("".join("/repo/A.swift:{}:1: error: no\n".format(number) for number in (10, 9, 2, 30)))
            self.assertEqual(mac.first_errors(log, "/repo"), "A.swift:2: no | A.swift:9: no | A.swift:10: no (and 1 more)")
            log.write_text("a\nxcodebuild: error: no such scheme\n")
            self.assertEqual(mac.first_errors(log, "/repo"), "xcodebuild: error: no such scheme")
    
    def test_each_run_has_its_own_folder(self):
        change = self.change({}, {})
        with tempfile.TemporaryDirectory() as folder:
            place = Path(folder)
            for number in range(8):
                (place / "runs" / "20260101-00000{}-a".format(number)).mkdir(parents=True)
            new = mac.folder_for_run(place, change)
            kept = sorted(path.name for path in (place / "runs").iterdir())
            self.assertEqual(len(kept), mac.KEPT_RUNS)
            self.assertEqual(kept[-1], new.name)


class StyleTests(Case):
    CONFIG = ('disabled_rules:\n  - todo\n\ncustom_rules:\n  spacing:\n    regex: "(?-s)VStack((?!spacing:).)*\\\\s*\\\\{"\n    match_kinds: identifier\n    message: "Spacing."\n    severity: warning\n\n'
              '  stack: # A note\n    regex: "\\\\b(NavigationStack)\\\\b"\n    message: "Use ours."\n    excluded: "Ours.swift"\n    severity: error\n')
    
    def test_own_rules_of_swiftlint(self):
        change = self.change({".swiftlint.yml": self.CONFIG}, {})
        
        def names(text, path=APP):
            return [(finding.rule, finding.line) for finding in style.own_lint_rules(change.root, path, text)]
        
        self.assertEqual(names("VStack {\nVStack(spacing: 0) {\nNavigationStack\n// NavigationStack\nElementNavigationStack\n"), [("spacing", 1), ("stack", 3)])
        self.assertEqual(names("NavigationStack\n", "ElementX/Sources/Ours.swift"), [])
        self.assertEqual(names("// swiftlint:disable:next stack\nNavigationStack\nNavigationStack\n"), [("stack", 3)])
    
    def test_hidden_is_no_element(self):
        root = Path(__file__).resolve().parents[2]
        
        def lines(text, path=APP):
            return [finding.line for finding in style.own_lint_rules(root, path, text) if finding.rule == "witly_hidden_is_no_element"]
        
        self.assertEqual(lines("title\n    .opacity(isBusy ? 0 : 1)\n    .accessibilityHidden(isBusy)\n"), [2])
        self.assertEqual(lines("title\n    .opacity(isThere ? 1 : 0)\n    // A note\n    .allowsHitTesting(isThere)\n    .accessibilityHidden(!isThere)\n"), [2])
        self.assertEqual(lines("title\n    .opacity(isBusy ? 0 : 1)\n    .accessibilityElement(children: isBusy ? .ignore : .contain)\n    .accessibilityHidden(isBusy)\n"), [2])
        self.assertEqual(lines("title\n    .opacity(isPressed ? 0.6 : 1)\n    .accessibilityHidden(isBusy)\n"), [])
        self.assertEqual(lines("title\n    .witlyKeepsPlace(when: isBusy)\npicture\n    .opacity(0)\n    .accessibilityHidden(true)\n"), [])
        self.assertEqual(lines("title\n    .opacity(isBusy ? 0 : 1)\n    .accessibilityHidden(isBusy)\n", "ElementX/Sources/Other/SwiftUI/CollapsedInPlaceModifier.swift"), [])


class NumberTests(unittest.TestCase):
    def test_table(self):
        def comment(number, *lines, who="OWNER"):
            return {"author_association": who, "issue_url": "https://api.github.com/repos/a/b/issues/{}".format(number), "body": numbers.TITLE + "\n" + "\n".join(lines)}
        
        start = datetime.datetime(2026, 12, 28, 10, 0, tzinfo=datetime.timezone.utc).timestamp()
        
        def line(kind, at, length, result="passed"):
            return numbers.line("1a2b3c4d5e6f", kind, start + at * 60, start + (at + length) * 60, result)
        
        runs = list(numbers.runs_in([comment(1, line("asked", 0, 0, "-"), line("stage1", 20, 10), line("asked", 40, 0, "-"), line("full", 50, 60, "failed"), line("full", 120, 50)),
                                     comment(2, line("full", 0, 500)),
                                     comment(1, line("full", 0, 999), who="NONE")]))
        self.assertEqual(len(runs), 6)
        table = numbers.table(runs, {1: datetime.datetime(2026, 12, 29, tzinfo=datetime.timezone.utc)})
        self.assertEqual(table.splitlines()[-1], "| 2026-W53 | 1 | 2.0 | 1.0 | 120.0 | 15.0 (20.0) |")
    
    def test_joined_run_counts_once(self):
        def comment(number, *lines):
            return {"author_association": "OWNER", "issue_url": "https://api.github.com/repos/a/b/issues/{}".format(number), "body": numbers.TITLE + "\n" + "\n".join(lines)}
        
        start = datetime.datetime(2026, 12, 28, 10, 0, tzinfo=datetime.timezone.utc).timestamp()
        joined = numbers.line("1a2b3c4d5e6f", "full", start, start + 80 * 60, "passed")
        alone = numbers.line("1a2b3c4d5e6f", "full", start + 6000, start + 6000 + 40 * 60, "passed")
        runs = list(numbers.runs_in([comment(1, joined), comment(2, joined, alone), comment(3, joined), comment(4, joined)]))
        day = datetime.datetime(2026, 12, 29, tzinfo=datetime.timezone.utc)
        # One run of 80 minutes for four, and one of 40 for one of them: 2 runs and 120 minutes over 4.
        self.assertEqual(numbers.table(runs, {1: day, 2: day, 3: day, 4: day}).splitlines()[-1], "| 2026-W53 | 4 | 0.5 | 0.0 | 30.0 | - (-) |")
        # The ones that are still open keep their share.
        self.assertEqual(numbers.table(runs, {1: day}).splitlines()[-1], "| 2026-W53 | 1 | 0.2 | 0.0 | 20.0 | - (-) |")
    
    def test_record_leaves_the_same_line_in_each(self):
        left = []
        with mock.patch.object(numbers, "leave_line", lambda number, text: left.append((number, text))):
            numbers.record(argparse.Namespace(pr=[243, 248, 243], kind="full", head="1a2b3c4d5e6f", start="2026-12-31T14:05Z", end="2026-12-31T15:10Z", result="passed"))
        self.assertEqual([number for number, _ in left], [243, 248])
        self.assertEqual(len({text for _, text in left}), 1)


if __name__ == "__main__":
    unittest.main()
