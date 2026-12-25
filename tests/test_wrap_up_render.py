import contextlib
import importlib.util
import io
import pathlib
import re
import shutil
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("wrap_up_render", HERE.parent / "skills" / "rt-chief-of-staff" / "render.py")
wrap_up = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wrap_up)

ASKED = "- **Suggest:** Leave it\n- **Because:** Nothing breaks today.\n"
HEAD = "# Findings: demo\n\n- Repo: demo\n- Branch: feat/x\n- Report: /tmp/%s.html\n- Stack: swift-app\n- Reversibility: %s\n\n## Findings\n\n"


def finding(fid, title, score, outcome="", origin="", status="Confirmed (Proven)", extra=""):
    return ("### %s\n- **Status:** %s\n- **Score:** %d (Should-fix)\n%s%s\n### %s\n- **Where:** `A.swift:1`\n- **Score:** 5 (Should-fix)\n"
            "- **What:** What of %s.\n- **Scenario:** Ana opens the app.\n- **Goes wrong:** It closes.\n- **Once fixed:** It opens.\n"
            "- **Fix:** Old fix.\n\n- **Verdict:** Confirmed\n- **Proof:** Proven\n- **Evidence:** `A.swift:1`: `x`\n%s\n\n") % (
        fid, status, score, "- **Origin:** %s\n" % origin if origin else "", "- **Outcome:** %s\n" % outcome if outcome else "",
        title, fid, extra)


def item(iid, status, **f):
    names = {"Reverted_in": "Reverted"}
    return "### %s\n- **Status:** %s\n" % (iid, status) + "".join("- **%s:** %s\n" % (names.get(k, k), v) for k, v in f.items()) + "\n"


def decided(iid, status="Decided", did="Deleted", original="// saves", **more):
    return item(iid, status, Title="Title of " + iid, Did=did, Why="It repeats the code.", Where="`A.swift:9`", Commit="abc1234",
                **more, Original="\n  ````swift\n  %s\n  ````" % original)


class WrapUp(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.run_dir = self.tmp / "demo-feat-x"
        self.run_dir.mkdir()
        self.write("one.findings.md", HEAD % ("one", "One-way")
                   + finding("A1", "Needs a redesign", 5, "Held: needs a new module")
                   + finding("A2", "Not real", 6, "Dismissed: Refuted", status="Refuted")
                   + finding("T1", "Small thing", 2, "Skipped: Score 2 below threshold 4")
                   + finding("Q1", "Paywall skips a screen", 7, "Fixed aaaaaaa"))
        self.write("two.findings.md", HEAD % ("two", "Revert-safe")
                   + finding("Q1", "Paywall still skips it", 6, "Fixed bbbbbbb", origin="Failed fix of 1 Q1")
                   + "## Fix context\n\n| Run | Finding | Outcome |\n|---|---|---|\n| 1 | Q1 | Fixed |\n")
        self.write("comments.md", "# Decisions: comment audit\n\n" + decided("C1")
                   + decided("C2", did="Filed an issue", Issue="https://github.com/o/r/issues/7", original="```not a fence```")
                   + item("C3", "Needs you", Title="Order matters here", Ask="Does it still matter?", Suggest="none",
                          Because="Only you know if the old importer still runs.")
                   + item("C4", "Kept", Title="Host quirk", Why="No name can carry it."))
        self.write("tests.md", "# Decisions: test audit\n\n" + decided("D1"))
        self.meta = {"Repo": "demo", "Branch": "feat/x", "Stack": "swift-app", "Start": "1" * 40, "Head": "2" * 40, "Threshold": "4",
                     "Findings": "%s, %s" % (self.tmp / "one.findings.md", self.tmp / "two.findings.md"), "Fixes": "done",
                     "Comment audit": "done", "Test audit": "done", "Comment decisions": self.tmp / "comments.md",
                     "Test decisions": self.tmp / "tests.md", "Tests": "passed: swift test"}
        (self.run_dir / "questions.md").write_text("### A1\n- **Ask:** Split it, or leave it?\n" + ASKED)

    def write(self, name, text):
        (self.tmp / name).write_text(text)

    def render(self, **meta):
        self.meta.update({k.replace("_", " "): v for k, v in meta.items()})
        (self.run_dir / "meta.md").write_text("".join("- %s: %s\n" % kv for kv in self.meta.items() if kv[1] is not None))
        self.result = wrap_up.render(self.run_dir, self.tmp / "out")
        self.html = self.result["report"].read_text()
        return self.result

    def section(self, name):
        start = self.html.index('<section id="%s">' % name)
        return self.html[start:self.html.index("</section>", start)]

    def test_each_item_lands_in_its_section(self):
        self.render()
        self.assertEqual(re.findall(r'id="item-([\w.]+)"', self.section("needs")), ["A1", "C3"])
        self.assertEqual(re.findall(r'id="item-([\w.]+)"', self.section("decided")), ["C2", "C1", "D1"])
        self.assertEqual(re.findall(r'id="item-([\w.]+)"', self.section("fixed")), ["Q1"])
        self.assertEqual(re.findall(r'class="id">([\w.]+)<', self.section("left")), ["T1", "A2", "C4"])
        self.assertNotRegex(self.html, r"\{\{[A-Z_]+\}\}")
        self.assertIn("One-way", self.html)

    def test_a_failed_fix_that_was_fixed_again_counts_once(self):
        self.render()
        fixed = [d for d in self.result["findings"] if d["kind"] == "Fixed"]
        self.assertEqual([(d["id"], d["commits"]) for d in fixed], [("Q1", ["aaaaaaa", "bbbbbbb"])])

    def test_a_failed_fix_left_open_takes_its_finding_out_of_fixed(self):
        self.write("two.findings.md", HEAD % ("two", "Revert-safe") + finding("Q1", "Paywall still skips it", 6, origin="Failed fix of 1 Q1")
                   + "## Fix context\n\n| Run | Finding |\n|---|---|\n| 1 | Q1 |\n")
        with self.assertRaisesRegex(wrap_up.RenderError, r"Q1 Paywall still skips it"):
            self.render()
        (self.run_dir / "questions.md").write_text("### A1\n- **Ask:** a\n" + ASKED + "\n### Q1\n- **Ask:** b\n" + ASKED)
        self.render()
        self.assertIn('id="item-Q1"', self.section("needs"))
        self.assertNotIn('id="item-Q1"', self.section("fixed"))

    def test_an_open_finding_a_fix_added_waits_only_at_its_gate(self):
        text = (HEAD % ("two", "Revert-safe") + finding("Q1", "Bug a fix added", 7, origin="Added by a fix")
                + finding("A1", "Smell a fix added", 7, origin="Added by a fix") + finding("A2", "Old", 9, origin="Before the fix run")
                + "## Fix context\n\n| Run | Finding |\n|---|---|\n| 1 | Q9 |\n")
        self.write("two.findings.md", text)
        (self.run_dir / "questions.md").write_text("### A1\n- **Ask:** a\n" + ASKED + "\n### 2.Q1\n- **Ask:** b\n" + ASKED)
        self.render()
        kinds = {d["id"]: d["kind"] for d in self.result["findings"]}
        self.assertEqual((kinds["2.Q1"], kinds["2.A1"], kinds["2.A2"]), ("Held", "Skipped", "Dismissed"))

    def test_the_default_threshold_is_3_for_simplicity_and_4_for_the_others(self):
        self.write("one.findings.md", HEAD % ("one", "Revert-safe") + finding("S1", "Flatten it", 3) + finding("A1", "Odd name", 3))
        (self.run_dir / "questions.md").write_text("### S1\n- **Ask:** a\n" + ASKED)
        kinds = lambda: {d["id"]: d["kind"] for d in self.result["findings"]}
        self.render(Findings=self.tmp / "one.findings.md", Threshold="default")
        self.assertEqual(kinds(), {"S1": "Held", "A1": "Skipped"})
        self.render(Threshold="4")
        self.assertEqual(kinds(), {"S1": "Skipped", "A1": "Skipped"})
        with self.assertRaisesRegex(wrap_up.RenderError, "Threshold is not a number or default"):
            self.render(Threshold="4, simplicity 3")

    def test_the_verifiers_scenario_replaces_the_reviewers(self):
        self.write("one.findings.md", HEAD % ("one", "Revert-safe") + finding(
            "Q1", "T", 7, "Fixed aaaaaaa", extra="- **Scenario:** Ben buys Pro.\n- **Goes wrong:** Home opens.\n- **Once fixed:** Welcome opens."
            "\n\n**Ruling:**"))
        self.render(Findings=self.tmp / "one.findings.md")
        self.assertIn("Ben buys Pro.", self.section("fixed"))
        self.assertNotIn("Ana opens", self.section("fixed"))
        self.assertNotIn("Ruling", self.section("fixed"))

    def test_a_held_finding_with_no_question_is_an_error(self):
        (self.run_dir / "questions.md").unlink()
        with self.assertRaisesRegex(wrap_up.RenderError, "A1 Needs a redesign"):
            self.render()

    def test_a_held_finding_with_no_suggested_answer_is_an_error(self):
        (self.run_dir / "questions.md").write_text("### A1\n- **Ask:** Split it, or leave it?\n")
        with self.assertRaisesRegex(wrap_up.RenderError, "A1 Needs a redesign .*: no Suggest, Because"):
            self.render()

    def test_an_audit_item_with_no_suggested_answer_is_an_error(self):
        self.write("comments.md", item("C3", "Needs you", Title="t", Ask="Does it still matter?"))
        with self.assertRaisesRegex(wrap_up.RenderError, "C3 has no Suggest, Because"):
            self.render()

    def test_each_card_that_needs_the_user_shows_its_suggested_answer(self):
        self.render()
        needs = self.section("needs")
        self.assertIn('<p class="suggest">Suggested: Leave it. Nothing breaks today.</p>', needs)
        self.assertIn('<p class="suggest">No suggestion: Only you know if the old importer still runs.</p>', needs)

    def test_headline(self):
        self.assertEqual(self.render()["headline"], "Ready to push after 2 answers from you")
        self.assertEqual(self.render(Tests="failed: swift test: x")["headline"], "Not ready to push: the tests fail")
        self.assertEqual(self.render(Tests="passed: x", Stopped="The fixes left a failing test.")["headline"], "Stopped before the end")
        self.assertIn("The fixes left a failing test.", self.html)

    def test_a_run_with_no_audits_and_nothing_open_is_ready(self):
        self.write("one.findings.md", HEAD % ("one", "Revert-safe") + "No findings.\n")
        self.render(Findings=self.tmp / "one.findings.md", Fixes="skipped: no findings", Comment_audit="nothing to audit",
                    Test_audit="nothing to audit", Comment_decisions=None, Test_decisions=None)
        self.assertEqual(self.result["headline"], "Ready to push")
        self.assertNotIn('id="decided"', self.html)
        self.assertIn("skipped: no findings", self.html)

    def test_reverted_and_answered_items(self):
        self.write("tests.md", "# Decisions: test audit\n\n" + decided("D1", status="Reverted", Reverted_in="ccccccc"))
        (self.run_dir / "answers.md").write_text("### A1\n- **Answer:** leave it\n- **Result:** Left as it is.\n- **Commit:** none\n")
        self.render()
        self.assertEqual(self.result["headline"], "Ready to push after 1 answer from you")
        self.assertEqual(re.findall(r'type="checkbox" value="(\w+)"', self.html), ["C2", "C1"])
        self.assertIn("<code>ccccccc</code>", self.section("decided"))
        self.assertIn("Left as it is.", self.section("needs"))
        small = {name: (big, text) for name, big, text in self.result["cards"]}
        self.assertEqual(small["Fixes"], ("1 fixed", "0 need you · 1 answered · 1 skipped · 1 dismissed"))
        self.assertEqual(small["Test audit"], ("0 decided", "0 need you · 0 kept · 1 reverted"))

    def test_an_answer_for_an_unknown_item_is_an_error(self):
        (self.run_dir / "answers.md").write_text("### Z9\n- **Answer:** x\n")
        with self.assertRaisesRegex(wrap_up.RenderError, "Z9"):
            self.render()

    def test_a_decision_missing_its_original_is_an_error(self):
        self.write("tests.md", item("D1", "Decided", Title="t", Did="Deleted", Why="w", Where="`a:1`", Commit="abc1234"))
        with self.assertRaisesRegex(wrap_up.RenderError, "D1 has no Original"):
            self.render()

    def test_the_original_keeps_its_fence_and_is_escaped(self):
        self.write("tests.md", decided("D1", original="```<b>```"))
        self.render()
        self.assertIn("```&lt;b&gt;```", self.section("decided"))

    def test_many_plain_deletions_fold_into_one_line(self):
        self.write("comments.md", "".join(decided("C%d" % n) for n in range(1, 9)))
        self.render()
        self.assertIn("<summary>8 comments that only went</summary>", self.section("decided"))

    def test_main_prints_what_the_reply_needs(self):
        self.render()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(wrap_up.main(["render.py", str(self.run_dir), str(self.tmp / "out")]), 0)
        self.assertIn("needs: A1: Needs a redesign. Split it, or leave it? Suggested: Leave it.\n"
                      "needs: C3: Order matters here. Does it still matter? No suggestion: Only you know if the old importer still runs.\n",
                      out.getvalue())
        self.assertIn("issue: https://github.com/o/r/issues/7: Title of C2\n", out.getvalue())
        self.assertIn("Comment audit: 2 decided · 1 need you · 1 kept · 1 issue\n", out.getvalue())


if __name__ == "__main__":
    unittest.main()
