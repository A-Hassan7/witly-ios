"""Which kind of change it is, and so which checks it needs before its one full run."""

import re

from change import strings, without_comments

DOCS_ONLY = "DOCS ONLY"
CHECKS_ONLY = "CHECKS ONLY"
SMALL = "SMALL"
NORMAL = "NORMAL"
SHARED_OR_RISKY = "SHARED OR RISKY"
WITHOUT_MAC = (DOCS_ONLY, CHECKS_ONLY)


def is_shared(reasons):
    """No few tests cover it, so stage 1 runs none. What is only risky has tests of its own."""
    return any(reason.startswith("shared") for reason in reasons)


def next_step(kind, reasons):
    if kind == DOCS_ONLY:
        return "no Mac needed, only the review"
    if kind == CHECKS_ONLY:
        return "no Mac needed, but a careful review of what the checks still catch"
    if kind == SMALL:
        return "review, then the one full run on the final head (no stage 1)"
    if kind == NORMAL:
        return "stage 1 on a Mac (Tools/Precheck/precheck mac), then review, then the one full run on the final head"
    step = "stage 1 on a Mac{}, then review, then the one full run on the final head".format(", which only builds and lints here" if is_shared(reasons) else "")
    if any(reason.startswith("risky") for reason in reasons):
        step += ". As it is risky: also Xcode Cloud, started by hand, and QA before the merge (ElementX/Sources/Witly/AGENTS.md, section 11)"
    return step


# What a small change may have at most, with its tests and without its docs. The size of a fix that can be read in one go.
SMALL_LINES = 60
SMALL_FILES = 4

# Neither the app nor its tests nor a build reads these.
DOCS = re.compile(r".*\.md$|docs/|LICENSE|\.editorconfig$|renovate\.json$|localazy\.json$")
# Nor these, but they decide what is checked, or what git sees.
CHECKS = re.compile(r"\.github/|\.githooks/|\.claude/|\.agents/|Tools/Precheck/|ci_scripts/lint_linux\.sh$|\.gitignore$|\.gitattributes$|codecov\.yml$|\.periphery\.yml$")

SHARED = [
    ("theme", r"compound-ios/|ElementX/Sources/Witly/Brand/|.*\.xcassets/"),
    ("navigation", r"ElementX/Sources/(FlowCoordinators|Application|AppHooks)/|ElementX/Sources/Witly/Redesign/|ElementX/.*FlowCoordinator\w*\.swift$"),
    ("parts that many pages use", r"ElementX/Sources/Other/|ElementX/Sources/Witly/(Common|Config)/"),
    ("packages", r"(.*/)?Package\.(swift|resolved)$"),
    ("the project", r"(.*/)?(project|app|target|witly-dev)\.yml$|.*\.(plist|entitlements|xctestplan|xcconfig)$|Components/|ci_scripts/|\.swift(lint\.yml|format)$"
                    r"|Tools/|NSE/|ShareExtension/"),
    ("test helpers", r"ElementX/Sources/(Mocks|UITests|UnitTests|AccessibilityTests)/|UITests/Sources/Application\.swift$"
                     r"|ElementX/Sources/Witly/MadeUp/WitlyMadeUp(Screen|Server)?\.swift$|UnitTests/Sources/(?!.*Tests?\.swift$).*\.swift$"),
]

# By the path of a file of the app, and by what its code says anywhere, not only in the changed lines: a condition that is turned round names nothing.
# Too much here costs a run on Xcode Cloud and QA. Too little lets a change of the sign-in pass as a small one. So if in doubt, add it.
RISKY = [
    ("services that sign in, keep keys, send and delete", r"^Services/|^Witly/(Services|Element)/", None),
    ("sign-in", r"Onboarding/|Authentication|Login|OAuth|Credential|Session|Supabase|Provisioning",
     r"\b(restoreUserSession|userSessionStore|authenticationService|accessToken|refreshToken|signIn\w*)\b"),
    ("keys and recovery", r"SecureBackup|Encryption|Recovery|OwnKeys|OwnDevices|Devices|Verif|Identity|Crypto|Keychain|FirstDevice",
     r"\b(recovery(Key|Code)\w*|resetIdentity|secureBackup\w*|enableRecovery|keychain\w*|sessionVerification\w*)\b"),
    ("sending", r"Composer|MediaUpload|Send(?!er\b)|WaitingMessages|Timeline(Proxy|Controller|Interaction)|RoomProxy|Forward|WitlyAssistant|Share|Voice|LocationSharing",
     r"\b(send[A-Z]\w*|onSend\w*|WitlySendAtOnce|timelineController|toggleReaction|actions\.send)\b|\bsend\((to|file)\b"),
    ("deleting", r"Delet|Redact|Forget|Deactivat|AccountManagement|Leave|WitlyCreation(Service|Store)",
     r"\b(redact\w*|deactivate\w*|forget\w*|leaveRoom\w*|eraseAll\w*)\b|\bdelete(?!d)\w*\b|\b\w+Delete\w*\b|\b(isDestructive|isDanger)\b|\.destructive\b"),
    ("blocking, declining and banning people", r"Block(?!Words)|Declin|Ignored|Moderation|ManageRoomMember|Knock|JoinRequests|JoinRoom|Requests/|WitlyPerson(Screen|Model)|WitlyPeople",
     r"\b((un)?(ban|kick)(s|ned|ning|User\w*|Member\w*)?|(un)?ignore(d)?(User|Person)\w*|isIgnored|(un)?block(User|Person|People|AndDecline)\w*|(is)?[bB]locked\w*"
     r"|(un)?block(?=\()|declin\w*|\w+(Decline|Ban|Kick|Unban)(?![a-z])\w*|reject(Invit|Knock|Request)\w*|removeMember\w*|knock\w*)\b"),
    ("log-out", r"Log-?[Oo]ut|SignOut", r"\b(log[Oo]ut\w*|signOut\w*)\b"),
    ("credits", r"Credit|(Ask|Ideas|Suggestions)Service", r"\b(credits?|(re)?generate\w*|make(?=\()|requestWasRefused|tokensAllocated|tokensUsed)(?!\w)"),
    ("app lock", r"AppLock|Lock(?!up)", r"\b(appLock\w*|LAContext)\b"),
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


def risks(change, file):
    """The risky areas that a file of the app belongs to."""
    path = file.path.split("Sources/", 1)[-1]
    # Also what it said before, as a change can take the risky part away.
    code = without_comments(change.text(file.path) + "\n" + change.base_text(file.path), keep_strings=False)
    return [name for name, in_path, in_code in RISKY if re.search(in_path, path) or in_code and re.search(in_code, code)]


def classify(change):
    """The kind, and the reasons for it."""
    checks = sorted(file.name for file in change.files.values() if CHECKS.match(file.path) and not DOCS.match(file.path))
    about_checks = ["checks: changes what is checked ({})".format(", ".join(checks))] if checks else []
    files = [file for file in change.files.values() if not DOCS.match(file.path) and not CHECKS.match(file.path)]
    if not files and checks:
        return CHECKS_ONLY, about_checks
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
        shared = [name for name, pattern in SHARED if re.match(pattern, file.path)]
        reasons += ["shared: {} ({})".format(name, file.name) for name in shared[:1]]
        if is_test(file.path):
            continue
        if file.path.endswith(".swift"):
            reasons += ["risky: {} ({})".format(name, file.name) for name in risks(change, file)[:1]]
        elif not shared:
            reasons.append("shared: a kind of file that this check doesn't know ({})".format(file.name))
    if reasons:
        return SHARED_OR_RISKY, sorted(set(reasons)) + about_checks
    
    lines = sum(file.size for file in files)
    new = [file.name for file in files if file.status != "M" and file.path.endswith(".swift")]
    size = "{} lines in {} files{}, no shared file and no risky name found".format(lines, len(files), ", with new or removed files" if new else "")
    return SMALL if lines <= SMALL_LINES and len(files) <= SMALL_FILES and not new else NORMAL, [size] + about_checks
