"""Which kind of change it is, and so which checks it needs before its one full run."""

import re

from change import strings

DOCS_ONLY = "DOCS ONLY"
SMALL = "SMALL"
NORMAL = "NORMAL"
SHARED_OR_RISKY = "SHARED OR RISKY"

NEXT = {
    DOCS_ONLY: "no Mac needed, only the review",
    SMALL: "review, then the one full run on the final head (no stage 1)",
    NORMAL: "stage 1 on a Mac (Tools/Precheck/precheck mac), then review, then the one full run on the final head",
    SHARED_OR_RISKY: "stage 1 on a Mac, which only builds and lints here, then review, then the one full run on the final head",
}

# What a small change may have at most, with its tests and without its docs. The size of a fix that can be read in one go.
SMALL_LINES = 60
SMALL_FILES = 4

# Neither the app nor its tests nor a build reads these.
NO_MAC = re.compile(r"""
    .*\.md$ | docs/ | \.github/ | \.claude/ | \.agents/ | \.githooks/ | Tools/Precheck/ | ci_scripts/lint_linux\.sh$
    | \.gitignore$ | \.gitattributes$ | \.editorconfig$ | LICENSE | codecov\.yml$ | renovate\.json$ | localazy\.json$ | \.periphery\.yml$
""", re.X)

SHARED = [
    ("theme", r"compound-ios/|ElementX/Sources/Witly/Brand/|.*\.xcassets/"),
    ("navigation", r"ElementX/Sources/(FlowCoordinators|Application|AppHooks)/|ElementX/Sources/Witly/Redesign/|ElementX/.*FlowCoordinator\w*\.swift$"),
    ("parts that many pages use", r"ElementX/Sources/Other/|ElementX/Sources/Witly/Common/"),
    ("packages", r"(.*/)?Package\.(swift|resolved)$"),
    ("the project", r"(.*/)?(project|app|target|witly-dev)\.yml$|.*\.(plist|entitlements|xctestplan|xcconfig)$|Components/|ci_scripts/|\.swift(lint\.yml|format)$"
                    r"|Tools/|NSE/|ShareExtension/"),
    ("test helpers", r"ElementX/Sources/(Mocks|UITests|UnitTests|AccessibilityTests)/|UITests/Sources/Application\.swift$"
                     r"|ElementX/Sources/Witly/MadeUp/WitlyMadeUp(Screen|Server)?\.swift$|UnitTests/Sources/(?!.*Tests?\.swift$).*\.swift$"),
]

# By the names of the app's files and by what the changed lines of its code call.
RISKY = [
    ("sign-in", r"Onboarding/Auth|Authentication|Login|SessionRestorer|SupabaseAuth|WitlySession\b", r"\brestoreUserSession\b"),
    ("keys and recovery", r"SecureBackup|Encryption|Recovery|OwnKeys|OwnDevices|SessionVerification|IdentityReset|Crypto|Keychain|FirstDevice",
     r"\b(recoveryKey|resetIdentity|secureBackupController|enableRecovery)\b"),
    ("sending", r"ComposerToolbar|MediaUpload|Send(?!er\b)|WaitingMessages|TimelineProxy|SendQueue",
     r"\b(sendMessage\w*|sendImage|sendVideo|sendAudio|sendFile|sendQueue\w*)\b"),
    ("deleting", r"Delet|Redact|Forget", r"\b(redact|deleteAccount|deactivateAccount|forgetRoom|leaveRoom)\b"),
    ("log-out", r"Log-?[Oo]ut|SignOut", r"\b(logout|logOut|signOut)\b"),
    ("credits", r"Credit", r"\b(requestWasRefused|tokensAllocated|tokensUsed)\b"),
    ("app lock", r"AppLock|Lock(?!up)", r"\b(appLockService|LAContext)\b"),
]


def is_test(path):
    return re.match(r"(Unit|UI|Preview|Accessibility|Integration)Tests/", path) is not None


def project_changes_more_than_files(file):
    """A new file adds one line to the project. Anything else can change how all of it is built."""
    return any(line.strip() and not re.match(r'\s*\{ "path": "[^"]+\.(swift|strings|stringsdict)"', line) for line in [*file.added.values(), *file.removed])


def changes_words_in_use(change, file):
    """New words can't break another page. Words that other pages and tests already use can."""
    if not file.path.endswith(".strings"):
        return True
    now = strings(change.text(file.path))
    return any(now.get(key) != value for key, value in strings(change.base_text(file.path)).items())


def classify(change):
    """The kind, and the reasons for it."""
    files = [file for file in change.files.values() if not NO_MAC.match(file.path)]
    if not files:
        return DOCS_ONLY, ["nothing that the app, its tests or a build reads"]
    
    reasons = []
    for file in files:
        if file.path.startswith("ElementX.xcodeproj/"):
            if project_changes_more_than_files(file):
                reasons.append("shared: the project ({})".format(file.name))
            continue
        if "/Localizations/" in file.path or re.search(r"/Generated/Strings\S*\.swift$", file.path):
            if file.path.endswith((".strings", ".stringsdict")) and changes_words_in_use(change, file):
                reasons.append("shared: words that are in use ({})".format(file.name))
            continue
        for name, pattern in SHARED:
            if re.match(pattern, file.path):
                reasons.append("shared: {} ({})".format(name, file.name))
                break
        if is_test(file.path) or not file.path.endswith(".swift"):
            continue
        code = "\n".join(line for line in [*file.added.values(), *file.removed] if not line.strip().startswith("//"))
        for name, path_pattern, code_pattern in RISKY:
            if re.search(path_pattern, file.path.split("Sources/", 1)[-1]) or re.search(code_pattern, code):
                reasons.append("risky: {} ({})".format(name, file.name))
                break
    if reasons:
        return SHARED_OR_RISKY, sorted(set(reasons))
    
    lines = sum(file.size for file in files)
    new = [file.name for file in files if file.status != "M" and file.path.endswith(".swift")]
    size = "{} lines in {} files".format(lines, len(files))
    if lines <= SMALL_LINES and len(files) <= SMALL_FILES and not new:
        return SMALL, [size + ", nothing shared or risky"]
    return NORMAL, [size + (", with new or removed files" if new else "") + ", nothing shared or risky"]
