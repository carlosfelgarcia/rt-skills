import contextlib
import importlib.util
import io
import pathlib
import re
import shutil
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("render", HERE.parent / "skills" / "rt-code-review" / "render.py")
render = importlib.util.module_from_spec(spec)
spec.loader.exec_module(render)


class RenderFixture(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.run = self.tmp / "demo-run"
        shutil.copytree(HERE / "fixtures" / "run", self.run)
        self.report, self.findings_md, findings = render.render(self.run, self.tmp / "out")
        self.html = self.report.read_text()
        self.by_id = {d["id"]: d for d in findings}

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_verdict_table(self):
        status = {k: d["status"] for k, d in self.by_id.items()}
        self.assertEqual(status, {"A1": "Confirmed (Proven)", "A2": "Refuted", "T1": "Regraded (Proven)",
                                  "T2": "Unverified", "Q1": "Unproven", "Q2": "Unverified"})
        self.assertTrue(self.by_id["A2"]["dismissed"])
        self.assertEqual(self.by_id["T1"]["score"], 8)
        self.assertEqual(self.by_id["Q2"]["score"], 8)

    def test_report(self):
        ids = re.findall(r'<span class="id">(\w+)</span>', self.html)
        self.assertEqual(sorted(ids), sorted(self.by_id))
        qa = self.html[self.html.index('id="qa"'):]
        self.assertLess(qa.index(">Q2<"), qa.index(">Q1<"))
        self.assertIn("<td>1</td><td>0</td><td>1</td><td>0</td>", self.html)
        self.assertIn('class="rev cleanup"', self.html)
        self.assertIn("Score 2 below threshold 4", self.html)
        self.assertNotRegex(self.html, r"\{\{[A-Z_]+\}\}")

    def test_findings_file(self):
        text = self.findings_md.read_text()
        self.assertIn("- Reversibility: Revert with cleanup", text)
        self.assertIn("- Stack: swift-app\n", text)
        self.assertIn("### T1\n- **Status:** Regraded (Proven)\n- **Score:** 8 (Blocking)", text)
        self.assertIn("## Fix context", text)
        self.assertNotIn("**Origin:**", text)
        self.assertNotIn("Re-review", text)
        self.assertNotIn("Lesson", text)
        self.assertNotIn("Found by", text)
        self.assertNotIn("Panel", text + self.html)

    def test_change_entries(self):
        self.assertIn('<ol class="change-index"><li><a href="#change-1"><span class="num">1</span>'
                      '<span class="title">Closing the message window keeps the text</span>', self.html)
        self.assertIn('<li><a href="#change-2"><span class="num">2</span><span class="title">Drafts are saved in a new format'
                      '</span>', self.html)
        second = self.html[self.html.index('id="change-2"'):]
        self.assertLess(second.index("<h4>Before</h4>"), second.index("<h4>Now</h4>"))
        self.assertIn('<pre class="mermaid">graph LR', second)
        self.assertIn("<code>Sources/Drafts/DraftStore.swift</code>, <code>Tests/DraftStoreTests.swift</code>", second)
        self.assertIn('id="other-changes"', self.html)
        self.assertLess(self.html.index('id="changes"'), self.html.index('id="architecture"'))

    def test_the_index_and_each_entry_show_its_files_and_worst_finding(self):
        index = self.html[self.html.index('<ol class="change-index">'):]
        first = index[:index.index("</li>")]
        self.assertIn('<span class="chip">2 files</span><span class="chip blocking">3 findings</span>', first)
        entry = self.html[self.html.index('id="change-1"'):self.html.index('class="change-body"', self.html.index('id="change-1"'))]
        self.assertIn('<span class="chip blocking">3 findings</span>', entry)
        self.assertEqual(render.chips(dict(files=["a"], finding_ids=["A1"]), {"A1": {"score": 5}}),
                         '<span class="chips"><span class="chip">1 file</span><span class="chip should-fix">1 finding</span></span>')

    def test_the_nav_lists_each_section_change_and_lane(self):
        nav = self.html[self.html.index('<nav class="toc"'):self.html.index("</nav>")]
        self.assertIn('<a href="#reversibility">Reversibility</a>', nav)
        self.assertIn('<li><a href="#change-2"><span class="num">2</span> Drafts are saved in a new format</a></li>'
                      '<li><a href="#other-changes">Other changes</a></li>', nav)
        self.assertIn('<a href="#architecture">Architecture <span class="count">1</span></a>', nav)
        self.assertIn('<a href="#qa">QA <span class="count">2</span></a>', nav)
        self.assertIn('<a href="#simplicity">Simplicity <span class="count">0</span></a>', nav)
        self.assertIn('<div class="toolbar js-only">', self.html)

    def test_findings_link_to_the_entries_that_list_their_file(self):
        first = self.html[self.html.index('id="change-1"'):self.html.index('id="change-2"')]
        self.assertIn('Findings: <a href="#finding-Q2">Q2</a> (8/10) · <a href="#finding-Q1">Q1</a> (7/10) · '
                      '<a href="#finding-A1">A1</a> (5/10)</p>', first)
        self.assertNotIn("A2", first)
        q1 = self.html[self.html.index('id="finding-Q1"'):]
        self.assertIn('<dt>In</dt><dd><a href="#change-1">1. Closing the message window keeps the text</a> · '
                      '<a href="#change-2">2. Drafts are saved in a new format</a></dd>', q1[:q1.index("</article>")])
        a2 = self.html[self.html.index('id="finding-A2"'):]
        self.assertNotIn("<dt>In</dt>", a2[:a2.index("</article>")])

    def test_an_entry_tells_its_scenario_and_keeps_the_code_in_its_technical_part(self):
        first = self.html[self.html.index('id="change-1"'):self.html.index('id="change-2"')]
        self.assertIn('<div class="scenario"><h4>Scenario</h4><p>Sam types a long reply, then closes the message window '
                      'to check a date.</p><div class="pair story"><div class="side before"><h4>Before</h4>'
                      '<p>When Sam opens the window again, the reply is gone.</p></div>', first)
        plain, code = first.split('<details class="tech"><summary>Technical details</summary>')
        self.assertLess(plain.index('<p class="why">'), plain.index('class="scenario"'))
        self.assertNotIn("Sources/", plain)
        self.assertIn('<div class="pair code"><div class="side before"><h4>Before</h4>', code)
        self.assertIn('<h4 class="where">Where in the code</h4><ul><li><code>Sources/Composer/ComposerView.swift:40</code> '
                      '(BASE): <code>onDisappear</code> does nothing</li>', code)
        self.assertNotIn("has no Scenario", "".join(render.warnings))

    def test_the_reversibility_and_other_changes_keep_their_paths_collapsed(self):
        rev = self.html[self.html.index('id="reversibility"'):self.html.index('id="changes"')]
        self.assertIn("<li>Drafts saved in the new format stay on the phone after a revert.", rev)
        self.assertIn('<details class="tech"><summary>Where in the code</summary><ul><li><code>Sources/Drafts/DraftStore.swift:12'
                      '</code>: writes drafts in the <code>version: 2</code> shape</li></ul></details>', rev)
        self.assertIn('<details class="tech" id="other-changes"><summary>Other changes</summary><ul><li><code>README.md</code>',
                      self.html)

    def test_a_finding_tells_its_scenario_and_keeps_the_code_in_its_technical_part(self):
        q1 = self.html[self.html.index('id="finding-Q1"'):]
        q1 = q1[:q1.index("</article>")]
        plain, code = q1.split('<details class="tech"><summary>Technical details</summary>')
        self.assertIn('<h4>Goes wrong</h4><p>The draft is not saved, and the app says nothing.</p>', plain)
        self.assertIn('<h4>Once fixed</h4><p>The app tells Kim that the draft was not saved.</p>', plain)
        self.assertIn("<dt>Verification</dt><dd><strong>Unproven</strong>: The swift-app stack has no Host probes section.</dd>",
                      plain)
        self.assertNotIn("Sources/", plain)
        self.assertIn("<dt>Where</dt><dd><code>Sources/Drafts/DraftStore.swift:12</code></dd>", code)
        self.assertIn("<dt>Evidence</dt><dd><p><code>Sources/Drafts/DraftStore.swift:12</code>", code)
        self.assertIn("<p>Probe:</p>", code)

    def test_a_verifier_scenario_replaces_the_reviewers(self):
        a1 = self.html[self.html.index('id="finding-A1"'):]
        a1 = a1[:a1.index("</article>")]
        self.assertIn("A developer adds a format check to the draft store.", a1)
        self.assertNotIn("A developer changes how drafts are saved.", a1)
        self.assertIn('<span class="tag">scenario revised by verification</span>', a1)
        self.assertIn('<details class="tech"><summary>Technical details</summary><dl><dt>Where</dt>', a1)
        self.assertIn('<pre class="mermaid">graph LR', a1[a1.index('class="tech"'):])
        self.assertIn("- **Scenario:** A developer adds a format check", self.findings_md.read_text())


def finding(fid, origin=None, at_base=None, verdict="Confirmed"):
    proposed = "- **Origin:** %s\n" % origin if origin else ""
    settled = "- **At base:** %s\n" % at_base if at_base else ""
    return ("=== {0} finding\n### Claim {0}\n- **Where:** `Sources/A.swift:{1}`\n- **Score:** 6 (Should-fix)\n"
            "- **What:** x.\n- **Why:** y.\n{2}\n=== {0} verdict\n- **Verdict:** {3}\n- **Proof:** Proven\n"
            "- **Reason:** r.\n- **Evidence:** `Sources/A.swift:1`: `x`\n{4}\n").format(
        fid, fid[1:], proposed, verdict, settled)


CONTEXT = ("| Run | Finding | Origin | Where | What | Outcome | Commit or reason |\n|---|---|---|---|---|---|---|\n"
           "| 1 | Q3 | — | `A.swift:1` | x. | Fixed | abc1234 |\n"
           "| 2 | Q4 | — | `A.swift:2` | x. | Skipped | Score 2 below threshold 4 |\n"
           "| 2 | Q2 | Added by a fix | `B.swift:5` | x. | Fixed | def5678 |\n")


class RenderReReview(unittest.TestCase):
    """A re-review: meta.md says so, so each finding gets an origin."""

    def rerender(self, findings, meta_extra="- Re-review: yes\n", context=CONTEXT):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.run_dir = self.tmp / "re-run"
        self.run_dir.mkdir()
        (self.run_dir / "meta.md").write_text(
            "- Target: feature/x (Ref)\n- Repo: demo-app\n- Branch: feature/x\n- Mode: Ref\n"
            "- Stack: swift-app (argument)\n- Base: 3333333\n- Head: 4444444\n- Uncommitted: no\n" + meta_extra)
        (self.run_dir / "summary.md").write_text("### Overview\nA change.\n\n### Reversibility\nLevel: Revert-safe\n")
        (self.run_dir / "findings.md").write_text("".join(findings))
        if context:
            (self.run_dir / "fix-context.md").write_text(context)
        report, findings_md, out = render.render(self.run_dir, self.tmp / "out")
        return report.read_text(), findings_md.read_text(), {d["id"]: d for d in out}

    def origins(self, *findings):
        return {k: d["origin"] for k, d in self.rerender(list(findings))[2].items()}

    def test_origin_is_added_by_a_fix_when_the_issue_is_absent_at_the_base(self):
        _, text, by_id = self.rerender([finding("Q1", origin="Failed fix of 2 Q2", at_base="Absent")])
        self.assertEqual(by_id["Q1"]["origin"], "Added by a fix")
        self.assertIn("- Re-review: yes\n", text)
        self.assertIn("### Q1\n- **Status:** Confirmed (Proven)\n- **Score:** 6 (Should-fix)\n- **Origin:** Added by a fix\n", text)

    def test_an_issue_present_at_the_base_is_a_failed_fix_only_when_it_names_a_fixed_row(self):
        origins = self.origins(
            finding("Q1", origin="Failed fix of 1 Q3", at_base="Present"),
            finding("Q2", origin="Failed fix of 1 Q9", at_base="Present"),
            finding("Q3", origin="Failed fix of 2 Q4", at_base="Present"),
            finding("Q4", origin="Added by a fix", at_base="Present"),
            finding("T1", at_base="Present"))
        before = "Before the fix run"
        self.assertEqual(origins, {"Q1": "Failed fix of 1 Q3", "Q2": before, "Q3": before, "Q4": before, "T1": before})

    def test_an_issue_from_before_the_fix_run_is_dismissed(self):
        html, _, by_id = self.rerender([finding("Q1", at_base="Present"),
                                        finding("Q2", origin="Failed fix of 2 Q2", at_base="Present")])
        self.assertTrue(by_id["Q1"]["dismissed"])
        self.assertFalse(by_id["Q2"]["dismissed"])
        self.assertIn("so this re-review does not judge it", html)
        self.assertIn("<td>0</td><td>1</td><td>0</td><td>1</td>", html)

    def test_an_unclear_answer_leaves_the_origin_not_settled(self):
        origins = self.origins(
            finding("T2", origin="Added by a fix", at_base="Unsettled"),
            finding("A1", origin="Added by a fix"),
            "=== A2 finding\n### Claim\n- **Where:** `Sources/A.swift:2`\n- **Score:** 9 (Blocking)\n"
            "- **Origin:** Added by a fix\n\n=== A2 verdict\nnot a verdict\n")
        self.assertEqual(origins, {"T2": "Not settled", "A1": "Not settled", "A2": "Not settled"})
        self.assertIn("A1: the verdict has no At base line, so its origin is not settled", render.warnings)

    def test_answers_and_proposals_may_carry_extra_words(self):
        origins = self.origins(finding("Q1", at_base="Absent, the guard is new."),
                               finding("Q2", origin="Failed fix of `1 Q3`", at_base="**Present**: line 3"))
        self.assertEqual(origins, {"Q1": "Added by a fix", "Q2": "Failed fix of 1 Q3"})

    def test_the_report_tags_each_finding_with_its_origin(self):
        html, _, _ = self.rerender([finding("Q1", at_base="Absent"),
                                    finding("Q2", origin="Failed fix of 1 Q3", at_base="Present")])
        self.assertIn('<span class="tag origin">added by a fix</span>', html)
        self.assertIn('<span class="tag origin">failed fix of 1 Q3</span>', html)
        self.assertIn("re-review of one fix run", html)

    def test_a_fix_context_alone_does_not_make_a_re_review(self):
        _, text, by_id = self.rerender([finding("Q1", at_base="Present")], meta_extra="")
        self.assertIsNone(by_id["Q1"]["origin"])
        self.assertNotIn("Re-review", text)
        self.assertNotIn("**Origin:**", text)

    def test_a_simplicity_finding_has_its_own_section_and_shows_its_check(self):
        simpler = finding("S1").replace("- **Why:** y.\n", "- **Why:** y.\n- **Checked:** `git grep strict` finds no caller.\n")
        html, text, by_id = self.rerender([simpler, finding("Q1")], meta_extra="", context=None)
        section = html[html.index('<section class="reviewer" id="simplicity">'):]
        plain, code = section.split('<summary>Technical details</summary>')
        self.assertIn('id="finding-S1"', plain)
        self.assertNotIn("Checked", plain)
        self.assertIn("<dt>Checked</dt><dd><code>git grep strict</code> finds no caller.</dd>", code)
        self.assertIn('<a href="#simplicity">Simplicity</a></td><td>0</td><td>1</td><td>0</td><td>0</td>', html)
        self.assertLess(text.index("### Q1"), text.index("### S1"))

    def test_a_simplicity_fix_can_fail(self):
        context = CONTEXT + "| 2 | S1 | — | `A.swift:1` | x. | Fixed | abc9999 |\n"
        _, _, by_id = self.rerender([finding("S1", origin="Failed fix of 2 S1", at_base="Present")], context=context)
        self.assertEqual(by_id["S1"]["origin"], "Failed fix of 2 S1")

    def test_the_earlier_findings_table_takes_its_columns_from_the_fix_context(self):
        html, _, _ = self.rerender([finding("Q1", at_base="Absent")])
        self.assertIn("<th>Origin</th>", html)
        self.assertIn("<td>Added by a fix</td>", html)

    def test_the_status_lines_name_each_origin(self):
        self.rerender([finding("Q1", at_base="Absent")])
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            render.main(["render.py", str(self.run_dir), str(self.tmp / "out")])
        self.assertIn("finding: Q1 Confirmed (Proven) 6/10 · Added by a fix\n", out.getvalue())


def block(kind, verdict, proof="Proven", score=None):
    return ("=== Q1 %s\n- **Verdict:** %s\n%s- **Proof:** %s\n- **Reason:** %s reason.\n"
            "- **Evidence:** `Sources/A.swift:1`: `x`\n\n") % (
        kind, verdict, "- **Score:** %d\n" % score if score else "", proof, kind)


class RenderPanel(unittest.TestCase):
    """A panel: meta.md says so, each finding has a panel block, and a ruling replaces its verdict."""

    def panel(self, findings):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.run_dir = self.tmp / "panel-run"
        self.run_dir.mkdir()
        (self.run_dir / "meta.md").write_text(
            "- Target: feature/x (Ref)\n- Repo: demo-app\n- Branch: feature/x\n- Mode: Ref\n"
            "- Stack: swift-app (argument)\n- Base: 3333333\n- Head: 4444444\n- Uncommitted: no\n"
            "- Panel: Opus, grok-4.7\n")
        (self.run_dir / "summary.md").write_text("### Overview\nA change.\n\n### Reversibility\nLevel: Revert-safe\n")
        (self.run_dir / "findings.md").write_text(findings)
        del render.warnings[:]
        report, findings_md, out = render.render(self.run_dir, self.tmp / "out")
        return report.read_text(), findings_md.read_text(), {d["id"]: d for d in out}

    FINDING = ("=== Q1 finding\n### Claim\n- **Where:** `Sources/A.swift:1`\n- **Score:** 8 (Blocking)\n"
               "- **What:** x.\n- **Why:** y.\n\n")
    PANEL = "=== Q1 panel\n- **Found by:** both\n- **Verified by:** grok-4.7\n- **Related:** T1\n\n"

    def test_a_ruling_replaces_the_disputed_verdict(self):
        html, text, by_id = self.panel(self.FINDING + block("verdict", "Refuted") + self.PANEL
                                       + block("ruling", "Confirmed"))
        self.assertEqual(by_id["Q1"]["status"], "Confirmed (Proven)")
        self.assertFalse(by_id["Q1"]["dismissed"])
        self.assertIn("<strong>Disputed by grok-4.7</strong>: Refuted. verdict reason.", html)
        self.assertIn("<strong>Ruling by the lead</strong>: <strong>Confirmed (Proven)</strong>: ruling reason.", html)
        self.assertIn('<span class="tag">ruled by the lead</span>', html)
        self.assertIn("- **Verdict:** Refuted\n", text)
        self.assertIn("**Ruling:**\n\n- **Verdict:** Confirmed\n", text)

    def test_a_ruling_can_dismiss_or_regrade(self):
        _, _, by_id = self.panel(self.FINDING + block("verdict", "Regraded", score=5) + self.PANEL
                                 + block("ruling", "Not worth fixing"))
        self.assertTrue(by_id["Q1"]["dismissed"])
        html, _, by_id = self.panel(self.FINDING + block("verdict", "Refuted") + self.PANEL
                                    + block("ruling", "Regraded", proof="Not proven", score=6))
        self.assertEqual((by_id["Q1"]["status"], by_id["Q1"]["score"]), ("Regraded (Not proven)", 6))

    def test_the_disputed_regrade_shows_its_score(self):
        html, _, _ = self.panel(self.FINDING + block("verdict", "Regraded", score=5) + self.PANEL
                                + block("ruling", "Confirmed"))
        self.assertIn("<strong>Disputed by grok-4.7</strong>: Regraded to 5/10.", html)

    def test_a_ruling_in_the_wrong_shape_is_unverified(self):
        _, _, by_id = self.panel(self.FINDING + block("verdict", "Refuted") + self.PANEL + "=== Q1 ruling\nno verdict\n")
        self.assertEqual(by_id["Q1"]["status"], "Unverified")
        self.assertIn("Q1: the ruling block is not in the brief's shape, so it is Unverified", render.warnings)

    def test_each_finding_shows_who_found_and_verified_it(self):
        html, text, _ = self.panel(self.FINDING + block("verdict", "Confirmed") + self.PANEL)
        self.assertIn("· panel of Opus, grok-4.7 ·", html)
        self.assertIn("<dt>Panel</dt><dd>found by both · verified by grok-4.7</dd>", html)
        self.assertIn('<dt>Related</dt><dd><a href="#finding-T1">T1</a></dd>', html)
        self.assertIn("- Panel: Opus, grok-4.7\n", text)
        self.assertIn("- **Score:** 8 (Blocking)\n- **Found by:** both\n- **Verified by:** grok-4.7\n"
                      "- **Related:** T1\n", text)
        self.assertNotIn("**Ruling:**", text)

    def test_the_status_lines_name_who_found_each_finding(self):
        self.panel(self.FINDING + block("verdict", "Confirmed") + self.PANEL)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            render.main(["render.py", str(self.run_dir), str(self.tmp / "out")])
        self.assertIn("finding: Q1 Confirmed (Proven) 8/10 · found by both\n", out.getvalue())


SUMMARY = ("### Overview\nThe composer saves drafts.\n\n### Change: Save the draft on close\n"
           "- **Files:** `Sources/A.swift`\n- **Why:** Drafts were lost.\n- **Scenario:** Sam closes the window.\n"
           "- **Before:** The text is gone.\n- **Now:** The text stays.\n\n#### Before\nNothing saved.\n```text\nclose()\n```\n\n"
           "#### Now\nIt saves.\n```text\nclose() -> save()\n```\n")


class RenderWalkthrough(unittest.TestCase):
    """A walkthrough: meta.md says so, so the page has the change summary and nothing that judges code."""

    def walk(self, stack, summary=SUMMARY, extra=""):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        run = self.tmp / "walk-run"
        run.mkdir()
        (run / "meta.md").write_text(
            "- Target: PR #7 (PR)\n- Repo: demo-app\n- Branch: feature/x\n- Mode: PR\n- Stack: %s\n"
            "- Base: 3333333\n- Head: 4444444\n- Uncommitted: no\n- Walkthrough: yes\n%s" % (stack, extra))
        (run / "summary.md").write_text(summary)
        del render.warnings[:]
        report, findings_md, findings = render.render(run, self.tmp / "out")
        return report, findings_md, findings, report.read_text()

    def test_the_page_shows_the_change_summary_and_no_review(self):
        report, findings_md, findings, html = self.walk("none")
        self.assertEqual(report.name, "walk-run.html")
        self.assertEqual((findings_md, findings), (None, []))
        self.assertEqual(sorted(p.name for p in report.parent.iterdir()), ["walk-run.html"])
        self.assertIn("<h1>Walkthrough: PR #7 (PR)</h1>", html)
        self.assertIn('<ol class="change-index"><li><a href="#change-1"><span class="num">1</span>'
                      '<span class="title">Save the draft on close</span><span class="chips"><span class="chip">1 file</span>'
                      '</span></a></li></ol>', html)
        self.assertNotIn("<th>Reviewer</th>", html)
        self.assertNotIn('href="#architecture"', html)
        self.assertNotIn('id="architecture"', html)
        self.assertNotRegex(html, r"\{\{[A-Z_]+\}\}|<!-- (if|end) ")

    def test_the_header_links_the_pr(self):
        _, _, _, html = self.walk("none", extra="- PR: https://github.com/acme/demo-app/pull/7\n")
        header = html[html.index('<header id="top">'):html.index("</header>")]
        self.assertIn('<a href="https://github.com/acme/demo-app/pull/7">PR #7</a> · demo-app', header)

    def test_without_a_pr_the_header_has_no_link(self):
        _, _, _, html = self.walk("none")
        self.assertNotIn("<a ", html[html.index('<header id="top">'):html.index("</header>")])

    def test_a_pr_line_that_is_not_a_pull_request_url_is_an_error(self):
        for value in ("none", "javascript:alert(1)/pull/7", "https://github.com/acme/demo-app/issues/7"):
            with self.assertRaisesRegex(render.RenderError, "not a pull request URL"):
                self.walk("none", extra="- PR: %s\n" % value)

    def test_without_a_stack_there_is_no_reversibility(self):
        _, _, _, html = self.walk("none")
        self.assertNotIn('id="reversibility"', html)
        self.assertNotIn('href="#reversibility"', html)
        self.assertNotIn("summary.md has no Reversibility level in the brief's shape", render.warnings)

    def test_with_a_stack_the_reversibility_shows(self):
        _, _, _, html = self.walk("pipeline (argument)", SUMMARY + "\n### Reversibility\nLevel: One-way\n"
                                  "- `package.py:3`: a released version stays resolvable.\n")
        self.assertIn('<section class="reversibility" id="reversibility">', html)
        self.assertIn('<span class="rev oneway">One-way</span>', html)
        self.assertIn("a released version stays resolvable.", html)

    def test_the_status_lines_name_the_page_only(self):
        report, _, _, _ = self.walk("none")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            render.main(["render.py", str(report.parent.parent / "walk-run"), str(report.parent)])
        self.assertEqual(out.getvalue(), "report: %s\n" % report)


class RenderPieces(unittest.TestCase):
    def test_pieces(self):
        _, f = render.fields("### t\n- **Fix:**\n  ```diff\n  -<a>\n  ```\n- **What:** x")
        self.assertIn("&lt;a&gt;", render.md(f["Fix"]))
        self.assertEqual(f["What"], "x")
        self.assertEqual(render.fill("{{A}}", {"A": "{{B}}"}), "{{B}}")
        self.assertEqual(render.graph("`A -> B -> C`").count("-->"), 2)
        self.assertEqual([render.band(s) for s in (3, 4, 7, 8)], ["Nit", "Should-fix", "Should-fix", "Blocking"])
        self.assertEqual(render.paths("`./Sources/A.swift:12`, as in the example"), ["Sources/A.swift"])
        self.assertEqual(render.paths("Sources/A.swift, .github/ci.yml:3-9"), ["Sources/A.swift", ".github/ci.yml"])
        self.assertTrue(render.same_file("App/Sources/A.swift", "Sources/A.swift"))
        self.assertFalse(render.same_file("Sources/BA.swift", "A.swift"))

    def test_an_entry_with_a_missing_part_renders_with_a_warning(self):
        e = render.change_entry(3, "t", "- **Why:** w.\n\n#### Before\nOld.")
        self.assertEqual((e["before"], e["now"], e["files"], e["scenario"]), ("Old.", "", [], None))
        self.assertIn("summary.md: change entry 3 has no Scenario", render.warnings)
        self.assertIn("summary.md: change entry 3 has no '#### Now' view", render.warnings)
        self.assertIn("summary.md: change entry 3 has no Files line, so no finding links to it", render.warnings)
        self.assertEqual(render.judge("T9", {"finding": "### t\n- **Score:** 5",
                                             "verdict": "- **Verdict:** Regraded\n- **Proof:** Proven"})["status"], "Unverified")


if __name__ == "__main__":
    unittest.main()
