"""How many rounds and minutes on a Mac a pull request takes, and how long it waits for a slot.

Each run leaves one line in one comment of its pull request. It has the commit, the kind, the times and the result, and nothing else, as the
repo is public. The comment is one that everybody can read, so there is no file or service to keep.
"""

import datetime
import json
import re
import subprocess
import time
from collections import defaultdict

from change import Fault, git

REPO = "A-Hassan7/witly-ios"
MARK = "<!-- witly-runs -->"
TITLE = MARK + "\nRuns on a Mac (`Tools/Precheck/precheck numbers` adds them up):\n"
KINDS = ["asked", "stage1", "full"]
FORMAT = "%Y-%m-%dT%H:%MZ"
LINE = re.compile(r"^- `run` ([0-9a-f]{{7,40}}) ({}) (\S+Z) (\S+Z) (passed|failed|stopped|-)$".format("|".join(KINDS)), re.M)


def gh(*arguments, body=None):
    result = subprocess.run(["gh", *arguments], input=body, capture_output=True, text=True)
    if result.returncode:
        raise Fault("gh {}: {}".format(arguments[0], result.stderr.strip()[-300:]))
    return result.stdout


def stamp(seconds):
    return datetime.datetime.fromtimestamp(seconds, datetime.timezone.utc).strftime(FORMAT)


def moment(text):
    return datetime.datetime.strptime(text, FORMAT).replace(tzinfo=datetime.timezone.utc)


def line(head, kind, start, end, result):
    return "- `run` {} {} {} {} {}".format(head[:9], kind, stamp(start), stamp(end), result)


def leave_line(number, text):
    """Adds the line to the one comment, or makes it. A run isn't lost if that fails: then the line is printed, to be added by hand."""
    try:
        me = json.loads(gh("api", "user"))["login"]
        comments = json.loads(gh("api", "--paginate", "--slurp", "repos/{}/issues/{}/comments?per_page=100".format(REPO, number)))
        ours = next((item for page in comments for item in page if item["user"]["login"] == me and item["body"].startswith(MARK)), None)
        if ours:
            gh("api", "-X", "PATCH", "repos/{}/issues/comments/{}".format(REPO, ours["id"]), "--input", "-", body=json.dumps({"body": ours["body"].rstrip() + "\n" + text}))
        else:
            gh("api", "repos/{}/issues/{}/comments".format(REPO, number), "--input", "-", body=json.dumps({"body": TITLE + "\n" + text}))
    except (Fault, OSError, ValueError) as error:
        print("This line isn't in pull request {} ({}). Add it to its comment by hand:\n{}".format(number, error, text))


def runs_in(comments):
    """The lines of people who may write to the repo, as anybody can comment."""
    for comment in comments:
        if comment["author_association"] in ("OWNER", "MEMBER", "COLLABORATOR") and comment["body"].startswith(MARK):
            number = int(comment["issue_url"].rsplit("/", 1)[-1])
            for head, kind, start, end, result in LINE.findall(comment["body"].replace("\r", "")):
                yield {"pr": number, "head": head, "kind": kind, "start": moment(start), "end": moment(end), "result": result}


def week(when):
    year, number, _ = when.isocalendar()
    return "{}-W{:02d}".format(year, number)


def minutes(run):
    return (run["end"] - run["start"]).total_seconds() / 60


def middle(values):
    values = sorted(values)
    half = len(values) // 2
    return None if not values else values[half] if len(values) % 2 else (values[half - 1] + values[half]) / 2


def waits(runs):
    """From each question for a slot to the next run of the same pull request."""
    result = []
    by_number = defaultdict(list)
    for run in runs:
        by_number[run["pr"]].append(run)
    for lines in by_number.values():
        asked = None
        for run in sorted(lines, key=lambda run: (run["start"], run["kind"] != "asked")):
            if run["kind"] == "asked":
                asked = asked or run["start"]
            elif asked:
                result.append((asked, (run["start"] - asked).total_seconds() / 60))
                asked = None
    return result


def same_run(run):
    """A joined run leaves the same line in each of its pull requests."""
    return run["kind"], run["head"][:7], run["start"], run["end"]


def table(runs, merged):
    """One row for each week. A pull request counts in the week it was merged in, with all its runs, and one that is open doesn't count yet.
    
    A joined run is shared out: with four pull requests, each has a quarter of the run and of its minutes."""
    together = defaultdict(set)
    for run in runs:
        together[same_run(run)].add(run["pr"])
    
    def share(run):
        return 1 / len(together[same_run(run)])
    
    rows = defaultdict(lambda: {"merged": 0, "full": [], "stage1": [], "minutes": [], "waits": []})
    for number, when in merged.items():
        own = [run for run in runs if run["pr"] == number and run["kind"] != "asked"]
        if not own:
            continue  # Docs only, or from before the runs were written down.
        row = rows[week(when)]
        row["merged"] += 1
        for kind in ("full", "stage1"):
            row[kind].append(sum(share(run) for run in own if run["kind"] == kind))
        row["minutes"].append(sum(minutes(run) * share(run) for run in own))
    for asked, length in waits(runs):
        rows[week(asked)]["waits"].append(length)
    
    def number(value):
        return "-" if value is None else "{:.1f}".format(value)
    
    def mean(values):
        return sum(values) / len(values) if values else None
    
    lines = ["| Week | Merged, with runs | Full runs each | Stage 1 runs each | Mac minutes each | Wait for a slot, middle (longest), minutes |", "|---|---|---|---|---|---|"]
    for name in sorted(rows):
        row = rows[name]
        lines.append("| {} | {} | {} | {} | {} | {} ({}) |".format(name, row["merged"], number(mean(row["full"])), number(mean(row["stage1"])), number(mean(row["minutes"])),
                                                                 number(middle(row["waits"])), number(max(row["waits"], default=None))))
    return "\n".join(lines)


def show_numbers(options):
    since = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(weeks=options.weeks)
    # Runs from before then belong to pull requests that were merged after.
    pages = json.loads(gh("api", "--paginate", "--slurp", "repos/{}/issues/comments?per_page=100&since={}".format(REPO, (since - datetime.timedelta(weeks=4)).strftime("%Y-%m-%dT%H:%M:%SZ"))))
    runs = list(runs_in(item for page in pages for item in page))
    merged = {item["number"]: datetime.datetime.fromisoformat(item["mergedAt"].replace("Z", "+00:00"))
              for item in json.loads(gh("pr", "list", "-R", REPO, "--state", "merged", "--limit", "1000", "--search", "merged:>=" + since.strftime("%Y-%m-%d"), "--json", "number,mergedAt"))}
    print(table(runs, merged))
    return 0


def record(options):
    head = options.head or git("rev-parse", "HEAD").strip()
    if not re.match(r"[0-9a-f]{7,40}$", head):
        raise Fault("--head is a commit, such as 1a2b3c4d5")
    now = stamp(time.time())
    if options.kind == "asked":
        start = end = options.start or now
        result = "-"
    else:
        if not options.start or not options.result:
            raise Fault("a run needs --start and --result")
        start, end, result = options.start, options.end or now, options.result
    for text in (start, end):
        try:
            moment(text)
        except ValueError:
            raise Fault("times are in UTC, such as {}".format(now))
    for number in dict.fromkeys(options.pr):
        leave_line(number, "- `run` {} {} {} {} {}".format(head[:9], options.kind, start, end, result))
    return 0


def add_commands(commands):
    recording = commands.add_parser("record", help="write down a question for a slot, or a run")
    recording.add_argument("--pr", type=int, nargs="+", required=True, help="all pull requests of a joined run in one command, so that it counts once")
    recording.add_argument("--kind", choices=KINDS, required=True, help="`asked` when a slot is asked for, `full` after a full run. Stage 1 does it itself with --pr")
    recording.add_argument("--head", help="the commit (default: HEAD)")
    recording.add_argument("--start", help="in UTC, such as 2026-12-31T14:05Z")
    recording.add_argument("--end", help="the same (default: now)")
    recording.add_argument("--result", choices=["passed", "failed", "stopped"])
    recording.set_defaults(run=record)
    adding = commands.add_parser("numbers", help="the numbers for each week")
    adding.add_argument("--weeks", type=int, default=4)
    adding.set_defaults(run=show_numbers)
