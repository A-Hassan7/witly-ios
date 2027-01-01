# Testing a change, from the first line to the merge

A slot on a Mac is scarce: a full run takes 40 to 90 minutes. So the cheap checks come first, and a pull request asks for a slot only once they have passed. Every pull request with code is in a full run before it is merged, with exactly the commit that is merged: together with others ([joined runs](#joined-runs)), or alone if it is risky.

## The order

| | What | Where | How long | Who skips it |
|---|---|---|---|---|
| 1 | **Stage 0:** `Tools/Precheck/precheck` | Anywhere, also Linux | Seconds. The first time it fetches SwiftLint and SwiftFormat | Nobody |
| 2 | **Stage 1:** `Tools/Precheck/precheck mac --pr <number>` | A Mac | 10 minutes or less is the aim, with a warm build folder | "Docs only" and "small" |
| 3 | **Review** of code and docs, and its fixes. After each fix stage 0 again, and stage 1 if the fix is not small | | | Nobody |
| 4 | **One full run** with the final commit, usually [joined with others](#joined-runs), and QA where it is needed (`ElementX/Sources/Witly/AGENTS.md` §11) | A Mac or Xcode Cloud | 40 to 90 minutes | Only "docs only" |
| 5 | **Merge** of that commit. A new commit, also a merge of the base, needs step 4 again, except for [a repair in one test file](#joined-runs) | | | |

**Risky areas always have the full run and QA**, however small the change: sign-in, keys and recovery, sending, deleting, blocking, declining or banning people, log-out, credits, app lock.

## Stage 0

```bash
Tools/Precheck/precheck                          # against witly-dev
Tools/Precheck/precheck --base origin/<branch>   # for a pull request on top of another one
Tools/Precheck/precheck --ask 243                # if it passes: notes in pull request 243 that it waits for a slot from now on
```

It looks at the files as they are, also before you commit. It needs Python 3 and nothing else. It says which kind of change this is, checks the format and SwiftLint on the changed files, and looks for mistakes that came back before. The last line is `PRECHECK PASSED` or `PRECHECK FAILED`, with the commit and the seconds.

**It doesn't compile.** Passing it doesn't mean that the app builds.

### The five kinds

`Tools/Precheck/kinds.py` has the exact rules. A change with files of several kinds counts as the strictest one.

| Verdict | When | Stage 1 |
|---|---|---|
| **DOCS ONLY** | Nothing that the app, its tests or a build reads: Markdown and `docs/` | No Mac at all |
| **CHECKS ONLY** | What decides how changes are checked: `.github/`, `.githooks/`, `.agents/`, `ci_scripts/lint_linux.sh`, `Tools/Precheck/` | No Mac either, but a careful review of what the checks still catch |
| **SMALL** | At most 60 changed lines in at most 4 files, tests included and docs not counted. No new or removed Swift file, nothing shared, nothing risky | None: review, then the full run |
| **NORMAL** | Everything else | Builds, and runs the tests that belong to it |
| **SHARED OR RISKY** | It touches a risky area (above), or what many pages share: theme, navigation, words that are in use, packages, the project, test helpers, `Other/`, `Witly/Common/` and `Witly/Config/` | Shared: builds and lints only, as no few tests cover it. The full run does, after the review. Only risky: also runs the tests that belong to it. Risky ones also get Xcode Cloud and QA |

**Risky is judged by the whole file,** by its path and by what it says anywhere, so one changed line in a file that signs in, sends or deletes is enough. All of `Services/`, `Witly/Services/` and `Witly/Element/` is. "No risky name found" isn't a promise: if you know that a change is risky, treat it so. If a risky file comes out as small, add it to `RISKY` with a test.

Two things that nearly every pull request does don't count as shared: a new key in a `.strings` file, and the line that a new file has in `project.xcproj`.

### SwiftLint on Linux leaves out our own rules

SwiftLint for Linux skips `custom_rules` in `.swiftlint.yml`, such as `ElementNavigationStack` in place of `NavigationStack`, and only says so in a warning. On a Mac some of them stop the build. So `Tools/Precheck/style.py` reads them from that file and checks them itself. The "Code style" job on GitHub runs SwiftLint and SwiftFormat as before, and then the rules in the table below (`--rules-only`). It doesn't check `custom_rules`: only `Tools/Precheck/precheck` without that option and a Mac do.

## Stage 1

```bash
Tools/Precheck/precheck mac --pr 243     # and leaves a line about the run in the pull request
Tools/Precheck/precheck mac --dry-run    # which tests it would run. Works anywhere
Tools/Precheck/precheck mac --ios 27.3   # with another iOS than 27.0
Tools/Precheck/precheck mac --tests      # runs the chosen tests for a shared change too
```

It does stage 0, builds the unit tests and the UI tests, and then runs only:

- the unit test classes in changed files, and those that name a type of a changed file. If more than six files name it, only the one named after it
- the changed UI tests. If something else in their file changed too, such as a helper, the whole class
- UI test classes about the changed page (the same name, or the same accessibility identifiers), as long as they take about four minutes together. What is left out is listed

The last line says `PRECHECK PASSED`, or `PRECHECK FAILED` with up to three faults, the likely cause first, and the commit and seconds. The logs and results of the last five runs are in `~/Library/Caches/witly-precheck/place-1/runs`, a folder for each.

**Beside other runs on the same Mac:** it has a build folder and a simulator of its own (`witly-precheck-1-ios-27.0`, `~/Library/Caches/witly-precheck`), and never uses another one. A second run at the same time gets a second place, and a third waits. `PRECHECK_FOLDER` moves the folder. Run it from the same checkout each time, as a build folder is only warm for that.

**It uses iOS 27.0,** as the full runs do, so that both find the same. For a fault that only a newer iOS has, choose that one with `--ios`; each version gets a simulator of its own. If the Mac doesn't have the version, the run stops and says which ones it has.

**It builds the normal app** (`ElementX.xcodeproj`), as the full unit tests do. `--app dev` builds `WitlyDev.xcodeproj` and runs only UI tests, as the test plan of the unit tests names the other project (`ElementX/Sources/Witly/AGENTS.md` §11).

## Joined runs

This is the standing way of working. **Keep pull requests small.** Each one passes stage 0 and one review by itself. Then several go through one full run on a Mac together.

- **The branch:** `batch/<name>`, made of `witly-dev` and the reviewed heads, with one merge commit for each pull request. It is only for the test and is never merged. Once the run is green, each pull request is merged by itself, at the head that was in the run.
- **Always build it.** Two pull requests that git joins without a conflict can still fail to compile together: 246 and 248 both added the same name.
- **These run alone:** signing in or out, encryption, backup and recovery, and deleting. The coordinator decides what goes together, and how many.
- **If something fails,** the runner goes on with the rest. The name of the test and the merge commit show which pull request it was. Only if that isn't clear, run that one test on the single pull request. That pull request is dropped or repaired, and the result holds for the others.
- **A repair after the run** that touches only one test file needs only that test again. Any other repair needs a full run again.

**Not changed:** Xcode Cloud for risky pull requests, QA's checks, and the full run on `witly-dev` before every TestFlight build.

## A mistake that comes back becomes a rule

When a review or a Mac run finds the same mistake a second time, add a rule. Don't add a sentence to a guide: nobody can remember all of them.

### Adding a rule

1. **Is it one?** It was fixed in two pull requests or more, and the text of the files shows it. What only the compiler or a running app can tell belongs to stage 1.
2. Add a function to `Tools/Precheck/rules.py` with `@rule("name", "the pull requests")`. If it is a plain pattern in Swift code, a `custom_rules` entry in `.swiftlint.yml` is simpler.
3. **The message says what to do about the cause,** not only what is wrong. "Declare it `nonisolated`" helps, "doesn't compile" doesn't.
4. Look only at lines that the change adds. What was there before is not this author's.
5. Add the wrong and the right code to `Tools/Precheck/test_precheck.py` and run it: `python3 Tools/Precheck/test_precheck.py`.
6. Run it on a few open pull requests. A rule that is often wrong is worse than none. If you aren't sure yet, `@rule(…, only_warns=True)` shows what it finds without failing.

**Where a rule is wrong for one place,** say why: `// precheck:ignore words-in-code: the name of a company`. Behind code it counts for that line only, and on a line of its own for the next one. For the rule `docs`, write `Docs: none, <reason>` as a line of a commit message. Every run lists what is ignored with its reason, and its last line has the number, so that the review sees them.

### The rules

| Rule | Finds | Seen in |
|---|---|---|
| `ui-test-time` | A UI test that takes longer than the two minutes of the test plan, by a rough count of its starts, waits and gestures | 181, 194, 227, 228, 229 |
| `frame-slack` | Frames compared without half a point to spare | 173, 189 |
| `ui-test-appearance` | Dark set through the simulator, which doesn't work on every Mac | 202, 204 |
| `swipe-on-its-side` | `app.swipeUp()` or `app.swipeDown()` with the phone surely on its side, also in a helper of the same file. There the finger goes down at the top. `app.swipe(.up)` of `WitlyFingers.swift` is right both ways, also with a `velocity`. A function that asks how the phone is held is left out, but not one that only waits for the turn | 386, 395 |
| `hittable-loop` | A UI test that scrolls until something `isHittable` and then takes that as proof that it can be reached. It is so as soon as an edge shows. `app.scroll(toAllOf:)` of `WitlyFingers.swift` wants all of it inside the window. A loop before a tap is fine, and so is one that looks at the `frame` too | 409 |
| `snapshot-toolbar` | A test that collects all labels, with iOS's own "Toolbar" among them | 228 |
| `cgfloat-expect` | A `Double` compared with a `CGFloat` in `#expect` | 226 |
| `test-imports` | A test without the import of the mocks, Combine or Foundation | 168, 189, 199, 203 |
| `test-arguments-actor` | Test arguments that belong to the main actor, also those of a type in another test file | 211, 228, 398 |
| `member-twice` | The same function, `init` or property twice in one type, word for word, in one file. Often from joining two branches. A file whose braces don't add up is left out, and the check says so | 393, 395 |
| `private-type` | A private type that something outside of it has to see: the parameter of a function or test that isn't private, or an `@Observable` class inside another type | 336, 356 |
| `name-twice` | A new type with the name of another one in the same target, also one that the base has got meanwhile | 167, 237 |
| `steady-buttons` | A button in a sheet that a slow scroll presses, or one that sends or costs credits, without `.witlySteadyButtons()` | 250, 253, 255 |
| `red-button-rest` | A red `WitlySteadyButton` that takes a tap at once: without `.witlyWaitsUnderFirstTap()` on it, and without a `witlyTapRest`, a stop of `WitlyLateTaps` or a modifier of ours named `…Rest` anywhere in its file. It doesn't know the other red buttons, and an alert of iOS has its own rest | 403, 408, 412 |
| `takes-pulls` | In a sheet, something that stays in place beside what scrolls, without `.witlyTakesPulls()`. **Only warns:** the text doesn't show whether the sheet gets its full height, and on a small iPhone `WitlySheetPull` holds such a pull back too | 255, 275 |
| `own-tap-rest` | A wait of its own against late taps, in place of `WitlyLateTaps`: a tap that does nothing, a time since something was opened or pressed, or a switch for taps that a `sleep` turns back. It knows only these three ways | 360, 361, 373 |
| `unmarked-foot` | Something fixed at the foot of a page (`safeAreaInset(edge: .bottom)`) without `.witlyIsFoot()`, so that a notice lies on it. It doesn't see a button that stands below the scroll view in a stack | 393 |
| `project-file` | A new file that isn't in the project, or a removed one that still is | 197, 236 |
| `debug-only` | Something from `#if DEBUG` used in a release build | 199, 200 |
| `straight-apostrophe` | `'` and `"` in Witly's words | 199 |
| `words-in-code` | Words in code and not in the `.strings` files | 201, 202, 222, 224 |
| `test-old-words` | A test that looks for words that this change replaces | 190, 204 |
| `seam` | A seam without its row in `PATCHES.md`, or a number that is taken | 166, 187, 201, 204, 212 |
| `docs` | More than 40 lines of the app changed, and no guide | 189, 192, 197, 202, 209 |
| `function-by-name` | A function of the same file handed over by its name, as in `.forEach(watch)`, in the closure that makes a `static` value. That doesn't compile (`MainActor` is lost). Elsewhere it does, so only this place counts | 403 |

## Is it getting better?

```bash
Tools/Precheck/precheck numbers    # for each week: full runs, stage 1 runs and Mac minutes per merged pull request, and the wait for a slot
```

Each run leaves one line in one comment of its pull request, with the commit, the kind, the times and the result. Never put anything else there, as this repo is public. Stage 1 does it itself with `--pr`, and `--ask` notes the start of the wait. Whoever does a **full run** adds its line afterwards, with times in UTC:

```bash
Tools/Precheck/precheck record --pr 243 --kind full --head <commit> --start 2026-12-31T14:05Z --end 2026-12-31T15:10Z --result passed
```

After a [joined run](#joined-runs), name all its pull requests in one command (`--pr 243 248 251`), with the head of the `batch/` branch as `--head`. The run then counts once, and its minutes are shared out over them.

This needs `gh` signed in with an account that may write here. Without it, the command prints the line, to be added by hand. A pull request counts in the week it was merged in. One without any line isn't counted.
