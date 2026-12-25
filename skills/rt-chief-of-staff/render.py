#!/usr/bin/env python3
"""Render a wrap-up's run folder into its report. run-folder.md defines the folder.

Usage: render.py <run folder> [out dir, default /tmp/rt-chief-of-staff]
"""
import datetime
import importlib.util
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("rt_review_render", HERE.parent / "rt-code-review" / "render.py")
review = importlib.util.module_from_spec(spec)
spec.loader.exec_module(review)
RenderError, fields, split, esc, inline, md = (
    review.RenderError, review.fields, review.split, review.esc, review.inline, review.md)

REQUIRED = ("Repo", "Branch", "Stack", "Start", "Head", "Threshold", "Findings", "Fixes", "Comment audit", "Test audit", "Tests")
NEEDED_FIELDS = {"Decided": ("Title", "Did", "Why", "Where", "Commit", "Original"),
                 "Reverted": ("Title", "Did", "Why", "Where", "Commit", "Original", "Reverted"),
                 "Needs you": ("Title", "Ask", "Suggest", "Because"), "Kept": ("Title", "Why")}
RETURNS = (("comment-audit.md", "Comment audit"), ("test-audit.md", "Test audit"))
LEVELS = ("Revert-safe", "Revert with cleanup", "One-way")
FOLD_ABOVE = 5
DEFAULT_THRESHOLDS = {"S": 3}
ASKED = ("Ask", "Suggest", "Because")


def read(path, what):
    try:
        return pathlib.Path(path).read_text()
    except OSError:
        raise RenderError("%s: cannot read %s" % (what, path))


def plural(n, word):
    return "%d %s%s" % (n, word, "" if n == 1 else "s")


def blocks(path):
    """{ID: fields} of a `### <ID>` file, or {} when it does not exist."""
    if not path.exists():
        return {}
    return {m.group(1): fields(body)[1] for m, body in split(path.read_text(), r"### (\S+)\s*$") if m}


# Findings

def load_findings_file(path, place):
    """One findings file: its settings, and its findings, with the fix run that handles them."""
    sections = {m.group(1) if m else "": body
                for m, body in split(read(path, "Findings"), r"## (Findings|Fix context)\s*$")}
    settings = dict(re.findall(r"(?m)^- ([^:*]+):\s*(.*)$", sections.get("", "")))
    earlier = [int(n) for n in re.findall(r"(?m)^\|\s*(\d+)\s*\|", sections.get("Fix context", ""))]
    run, found = 1 + max(earlier or [0]), []
    for m, body in split(sections.get("Findings", ""), r"### ([%s]\d+)\s*$" % review.LETTERS):
        if not m:
            continue
        parts = split(body, r"### (.+?)\s*$")
        head, rest = fields(parts[0][1])[1], "\n".join(text for _, text in parts[1:])
        # The last block wins: a verifier's Fix and scenario replace the reviewer's, a ruling's replace both
        f = fields(re.sub(r"(?m)^\*\*(Ruling|Probe result):\*\*.*$", "", rest))[1]
        title = parts[1][0].group(1) if len(parts) > 1 else m.group(1)
        found.append(dict(id=m.group(1) if place == 1 else "%d.%s" % (place, m.group(1)), lane=m.group(1)[0], key=(run, m.group(1)),
                          run=run, title=re.sub(r"^\[[^\]]*\]\s*", "", title), f=f, status=head.get("Status", ""),
                          origin=head.get("Origin", ""), score=review.score_of(head.get("Score")) or 5,
                          outcome=head.get("Outcome", "")))
    return settings, found


def classify(d, threshold):
    """Set a finding's kind, reason and commits from its Outcome, or as an open finding when no fix run handled it.
    A threshold of None is the default of the finding's lane (ADR 0023)."""
    m = re.match(r"(Fixed|Dismissed|Held|Skipped)\b[\s:]*(.*)", d["outcome"], re.S)
    if d["outcome"] and not m:
        raise RenderError("%s: its Outcome is not Fixed, Dismissed, Held or Skipped: %s" % (d["id"], d["outcome"]))
    if threshold is None:
        threshold = DEFAULT_THRESHOLDS.get(d["lane"], 4)
    gate = (7 if d["lane"] == "Q" else 8) if d["origin"] == "Added by a fix" else 0
    if m:
        kind, reason = m.group(1), m.group(2).strip()
    elif d["status"] in review.DISMISSED or d["origin"] == review.BEFORE:
        kind, reason = "Dismissed", d["status"] if d["status"] in review.DISMISSED else d["origin"]
    elif d["score"] < max(threshold, gate):
        kind, reason = "Skipped", "Score %d below %d" % (d["score"], max(threshold, gate))
    else:
        kind, reason = "Held", "No fix run handled it"
    d.update(kind=kind, reason=reason, commits=re.findall(r"\b[0-9a-f]{7,40}\b", reason) if kind == "Fixed" else [])
    return d


def collect(files, threshold):
    """Every finding once: a fix that failed and was handled again counts as its first finding."""
    out, by_key = [], {}
    for found in files:
        for d in found:
            classify(d, threshold)
            named = re.match(r"Failed fix of (\d+) ([%s]\d+)" % review.LETTERS, d["origin"])
            root = by_key.get((int(named.group(1)), named.group(2))) if named else None
            if root and d["kind"] != "Dismissed":
                root.update(kind=d["kind"], reason=d["reason"], run=d["run"], score=d["score"], commits=root["commits"] + d["commits"])
                if d["kind"] != "Fixed":
                    root.update(title=d["title"], f=d["f"])
                by_key[d["key"]] = root
            else:
                out.append(d)
                by_key[d["key"]] = d
    return out


# Audit items

def load_decisions(path, letter):
    items, problems = [], []
    for m, body in split(read(path, "decisions"), r"### ([CD]\d+)\s*$"):
        if not m:
            continue
        f = fields(body)[1]
        status = f.get("Status", "")
        if status not in NEEDED_FIELDS or m.group(1)[0] != letter:
            problems.append("%s has the status '%s'" % (m.group(1), status))
            continue
        gone = [k for k in NEEDED_FIELDS[status] if not f.get(k)]
        if gone:
            problems.append("%s has no %s" % (m.group(1), ", ".join(gone)))
        items.append(dict(id=m.group(1), status=status, title=f.get("Title", ""), f=f))
    if problems:
        raise RenderError("%s: %s" % (path, "; ".join(problems)))
    return items


# HTML

def tag(text, cls=""):
    return '<span class="tag%s">%s</span>' % (" " + cls if cls else "", esc(text))


def details(label, inner, cls="tech"):
    return '<details class="%s"><summary>%s</summary>%s</details>' % (cls, label, inner) if inner else ""


def rows(pairs):
    shown = "".join("<dt>%s</dt><dd>%s</dd>" % (k, md(v, diagrams=False, block=False)) for k, v in pairs if v)
    return "<dl>%s</dl>" % shown if shown else ""


def link(url):
    return '<a href="%s">%s</a>' % (esc(url), esc(url)) if re.match(r"https?://", url or "") else esc(url or "")


def finding_tech(d):
    f = d["f"]
    return details("Technical details", rows((("Where", f.get("Where")), ("Fix", f.get("Fix")), ("Evidence", f.get("Evidence")),
                                              ("Commits", ", ".join("`%s`" % c for c in d.get("commits", []))))))


def item_tech(item):
    f = item["f"]
    commit = "" if f.get("Commit", "none") == "none" else "`%s`" % f["Commit"]
    return details("Original text and commit", rows((("Where", f.get("Where")), ("Commit", commit),
                                                     ("Undone in", "`%s`" % f["Reverted"] if f.get("Reverted") else ""))) + md(f.get("Original"), diagrams=False))


def answered(answer):
    commit = answer.get("Commit", "none")
    return '<p class="answer"><strong>You answered:</strong> %s<br><strong>Done:</strong> %s%s</p>' % (
        inline(answer.get("Answer")), inline(answer.get("Result")), "" if commit == "none" else " <code>%s</code>" % esc(commit))


def suggestion(n, why=True):
    """The suggested answer: the choice and its reason, or what only the user knows when there is none."""
    if n["suggest"].strip().lower() == "none":
        return "No suggestion: " + n["because"]
    return "Suggested: %s." % n["suggest"].rstrip(".") + (" " + n["because"] if why else "")


def need_card(n, answer):
    return '<article class="card need%s" id="item-%s"><h3><span class="id">%s</span> %s %s</h3>%s<p class="ask">%s</p><p class="suggest">%s</p>%s%s</article>' % (
        " done" if answer else "", n["id"], n["id"], inline(n["title"]), tag("answered" if answer else n["tag"]), md(n["why"]),
        inline(n["ask"]), inline(suggestion(n)), answered(answer) if answer else "", n["tech"])


def decision_card(item):
    f, undone = item["f"], item["status"] == "Reverted"
    box = '<span class="box"></span>' if undone else '<input class="box" type="checkbox" value="%s" aria-label="Select %s">' % (item["id"], item["id"])
    issue = "<p>Issue: %s</p>" % link(f["Issue"]) if f.get("Issue") else ""
    return '<article class="card pick%s" id="item-%s">%s<div><h3><span class="id">%s</span> %s %s%s</h3>%s%s%s</div></article>' % (
        " done" if undone else "", item["id"], box, item["id"], inline(item["title"]), tag(f["Did"]),
        " " + tag("reverted") if undone else "", md(f["Why"]), issue, item_tech(item))


def decided_html(comments, tests):
    """Comment decisions, the plain deletions last and folded when there are many, then test decisions."""
    plain = [i for i in comments if i["f"]["Did"].startswith("Deleted")]
    other = [i for i in comments if i not in plain]
    out = ""
    if comments:
        cards = "".join(map(decision_card, plain))
        if len(plain) > FOLD_ABOVE:
            cards = details("%s that only went" % plural(len(plain), "comment"), cards, "fold")
        out += "<h3 class=\"group\">Comments</h3>" + "".join(map(decision_card, other)) + cards
    if tests:
        out += "<h3 class=\"group\">Tests</h3>" + "".join(map(decision_card, tests))
    return out


def fixed_card(d):
    f = d["f"]
    story = ""
    if f.get("Scenario"):
        story = ('%s<div class="pair"><div class="side before"><h4>Before</h4>%s</div><div class="side now"><h4>Now</h4>%s</div></div>') % (
            md(f["Scenario"]), md(f.get("Goes wrong")), md(f.get("Once fixed")))
    return '<article class="card" id="item-%s"><h3><span class="id">%s</span> %s %s</h3>%s%s</article>' % (
        d["id"], d["id"], inline(d["title"]), tag("%d/10" % d["score"] + (" · took %d fixes" % len(d["commits"]) if len(d["commits"]) > 1 else "")),
        story or md(f.get("What")), finding_tech(d))


def left_html(groups):
    return "".join(details("%s: %d" % (label, len(items)), "<ul>%s</ul>" % "".join(
        '<li><span class="id">%s</span> %s <span class="muted">%s</span></li>' % (i, inline(title), inline(why)) for i, title, why in items), "fold")
        for label, items in groups if items)


def headline(meta, needs):
    if meta.get("Stopped"):
        return "stopped", "Stopped before the end"
    if meta["Tests"].startswith("failed"):
        return "stopped", "Not ready to push: the tests fail"
    untested = "" if meta["Tests"].startswith("passed") else ", but the tests did not run"
    if needs:
        return "wait", "Ready to push after %s from you%s" % (plural(needs, "answer"), untested)
    return "wait" if untested else "ready", "Ready to push" + untested


def step_card(num, name, big, small):
    return '<li><span class="muted">%d. %s</span><strong>%s</strong><span class="muted">%s</span></li>' % (num, name, esc(big), esc(small))


def render(run, out_dir):
    meta = dict(re.findall(r"(?m)^- ([^:]+):\s*(.*)$", read(run / "meta.md", "meta.md")))
    gone = [k for k in REQUIRED if not meta.get(k)]
    if gone:
        raise RenderError("meta.md has no line for: " + ", ".join(gone))
    if not re.fullmatch(r"\d+|default", meta["Threshold"]):
        raise RenderError("meta.md: Threshold is not a number or default")
    if not re.match(r"(passed|failed|not run)\b", meta["Tests"]):
        raise RenderError("meta.md: Tests starts with passed, failed or not run")
    for audit, key in (("Comment audit", "Comment decisions"), ("Test audit", "Test decisions")):
        if meta[audit] == "done" and not meta.get(key):
            raise RenderError("meta.md: %s is done, but there is no %s line" % (audit, key))

    loaded = [load_findings_file(p.strip(), n + 1) for n, p in enumerate(meta["Findings"].split(","))]
    findings = collect([found for _, found in loaded], None if meta["Threshold"] == "default" else int(meta["Threshold"]))
    findings.sort(key=lambda d: -d["score"])
    comments = load_decisions(meta["Comment decisions"], "C") if meta.get("Comment decisions") else []
    tests = load_decisions(meta["Test decisions"], "D") if meta.get("Test decisions") else []
    questions, answers = blocks(run / "questions.md"), blocks(run / "answers.md")

    held = [d for d in findings if d["kind"] == "Held"]
    gaps = [(d, [k for k in ASKED if not questions.get(d["id"], {}).get(k)]) for d in held]
    gaps = [(d, gone) for d, gone in gaps if gone]
    if gaps:
        raise RenderError("questions.md lacks a question or suggested answer for:\n" + "\n".join(
            "  %s %s (%s): no %s" % (d["id"], d["title"], d["reason"], ", ".join(gone)) for d, gone in gaps))
    needs = [dict(id=d["id"], title=d["title"], why=d["f"].get("What", ""), tech=finding_tech(d), tag="%d/10" % d["score"],
                  **{k.lower(): questions[d["id"]][k] for k in ASKED}) for d in held]
    needs += [dict(id=i["id"], title=i["title"], why=i["f"].get("Why", ""), tech=item_tech(i),
                   tag="comment" if i["id"][0] == "C" else "test", **{k.lower(): i["f"][k] for k in ASKED})
              for i in comments + tests if i["status"] == "Needs you"]
    known = {n["id"] for n in needs}
    stray = sorted(set(answers) - known)
    if stray:
        raise RenderError("answers.md names items that do not need the user: " + ", ".join(stray))
    waiting = [n for n in needs if n["id"] not in answers]

    fixed = [d for d in findings if d["kind"] == "Fixed"]
    skipped = [d for d in findings if d["kind"] == "Skipped"]
    dismissed = [d for d in findings if d["kind"] == "Dismissed"]
    made = lambda items: [i for i in items if i["status"] in ("Decided", "Reverted")]
    kept = [i for i in comments + tests if i["status"] == "Kept"]
    count = lambda items, status: sum(i["status"] == status for i in items)

    def standing(items, *rest):
        """The small line of a step: what still needs the user, what they answered, then the rest."""
        ids = {i["id"] for i in items}
        done = len(ids & set(answers))
        return " · ".join(["%d need you" % sum(n["id"] in ids for n in waiting)] + ["%d answered" % done] * bool(done) + [r for r in rest if r])

    def audit_small(items):
        issues = {i["f"]["Issue"] for i in items if i["f"].get("Issue") and i["status"] != "Reverted"}
        undone = count(items, "Reverted")
        return standing(items, "%d kept" % count(items, "Kept"), plural(len(issues), "issue") if issues else "", "%d reverted" % undone if undone else "")

    cards = [("Fixes", "%d fixed" % len(fixed) if meta["Fixes"] == "done" or fixed else meta["Fixes"],
              standing(held, "%d skipped" % len(skipped), "%d dismissed" % len(dismissed)))]
    for name, items in (("Comment audit", comments), ("Test audit", tests)):
        cards.append((name, "%d decided" % count(items, "Decided") if meta[name] == "done" or items else meta[name],
                      audit_small(items) if items else ""))

    level = max((s.get("Reversibility", "") for s, _ in loaded), key=lambda v: LEVELS.index(v) if v in LEVELS else -1)
    mood, title = headline(meta, len(waiting))
    alerts = [meta["Stopped"]] if meta.get("Stopped") else []
    alerts += ["The tests fail: " + meta["Tests"]] if meta["Tests"].startswith("failed") else []
    alerts += ["One-way: a revert cannot undo part of this branch. The code review report names what."] if level == "One-way" else []

    returns = [(p.name, "Fix run %d" % (n + 1)) for n, p in enumerate(sorted(run.glob("fix-*.md")))] + [
        r for r in RETURNS if (run / r[0]).exists()]
    reports = [(n + 1, s["Report"]) for n, (s, _) in enumerate(loaded) if s.get("Report")]
    proof = "<p><strong>Tests:</strong> %s</p>" % inline(meta["Tests"])
    proof += "<p><strong>Abandoned work:</strong> %s</p>" % inline(meta["Abandoned"]) if meta.get("Abandoned") else ""
    proof += "<ul>%s</ul>" % "".join('<li><a href="%s">%s</a></li>' % (
        esc(pathlib.Path(p).as_uri() if p.startswith("/") else p), "Code review report" if n == 1 else "Re-review report %d" % (n - 1)) for n, p in reports) if reports else ""
    commits = run / "commits.md"
    proof += details("Commits", "".join("<h4>%s</h4>%s" % (inline(m.group(1)), md(body)) for m, body in split(
        commits.read_text(), r"### (.+?)\s*$") if m), "fold") if commits.exists() else ""
    proof += "".join(details("%s: its full reply" % label, "<pre>%s</pre>" % esc((run / name).read_text().strip()), "fold") for name, label in returns)

    decided = decided_html(made(comments), made(tests))
    left = left_html((("Skipped, below the score to fix", [(d["id"], d["title"], d["reason"]) for d in skipped]),
                      ("Dismissed, not real or not worth a fix", [(d["id"], d["title"], d["reason"]) for d in dismissed]),
                      ("Kept by the audits", [(i["id"], i["title"], i["f"]["Why"]) for i in kept])))
    clean = lambda text: '<p class="clean">%s</p>' % text
    out_dir.mkdir(parents=True, exist_ok=True)
    report = out_dir.absolute() / (run.name + ".html")
    template = review.keep((HERE / "report-template.html").read_text(), {"decided": bool(decided)})
    report.write_text(review.fill(template, {
        "BRANCH": esc(meta["Branch"]), "REPO": esc(meta["Repo"]), "STACK": esc(meta["Stack"]), "START": esc(meta["Start"][:8]), "HEAD": esc(meta["Head"][:8]),
        "DATE": datetime.datetime.now().strftime("%Y-%m-%d %H:%M"), "MOOD": mood, "HEADLINE": esc(title),
        "ALERTS": "".join('<p class="alert">%s</p>' % inline(a) for a in alerts),
        "STEPS": "".join(step_card(n + 1, *c) for n, c in enumerate(cards)),
        "NEEDS": "".join(need_card(n, answers.get(n["id"])) for n in sorted(needs, key=lambda n: n["id"] in answers)) or clean("Nothing."),
        "DECIDED": decided, "FIXED": "".join(map(fixed_card, fixed)) or clean("Nothing."),
        "LEFT": left or clean("Nothing."), "PROOF": proof}))
    return dict(report=report, headline=title, cards=cards, waiting=waiting, findings=findings,
                issues=list(dict.fromkeys((i["f"]["Issue"], i["title"]) for i in comments + tests
                                          if i["f"].get("Issue") and i["status"] != "Reverted")))


def main(argv):
    if len(argv) not in (2, 3):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        r = render(pathlib.Path(argv[1]).absolute(), pathlib.Path(argv[2] if len(argv) == 3 else "/tmp/rt-chief-of-staff"))
    except RenderError as e:
        print("error: %s" % e, file=sys.stderr)
        return 1
    print("report: %s\nheadline: %s" % (r["report"], r["headline"]))
    for name, big, small in r["cards"]:
        print("%s: %s%s" % (name, big, " · " + small if small else ""))
    for n in r["waiting"]:
        print("needs: %s: %s. %s %s" % (n["id"], n["title"], " ".join(n["ask"].split()), " ".join(suggestion(n, why=False).split())))
    for url, title in r["issues"]:
        print("issue: %s: %s" % (url, title))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
