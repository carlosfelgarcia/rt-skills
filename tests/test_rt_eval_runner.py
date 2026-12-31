import contextlib
import importlib.util
import io
import json
import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "skills" / "rt-eval"))
spec = importlib.util.spec_from_file_location("runner", HERE.parent / "skills" / "rt-eval" / "runner.py")
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)

FAKE_CLAUDE = textwrap.dedent('''\
    #!/usr/bin/env python3
    import json, os, subprocess, sys, time
    args = sys.argv[1:]
    prompt = args[args.index("-p") + 1]
    plugin = args[args.index("--plugin-dir") + 1] if "--plugin-dir" in args else None
    if "SLEEP" in prompt:
        time.sleep(30)
    if "CRASH" in prompt:
        sys.exit(3)
    with open(os.path.join(os.getcwd(), "args-%d.json" % os.getpid()), "w") as fh:
        json.dump(args, fh)
    open(os.path.join(os.getcwd(), "made.txt"), "w").write("new file\\n")
    if "SHELL:" in prompt:
        subprocess.run(["bash", "-c", prompt.split("SHELL:")[1]], stdin=subprocess.DEVNULL)
    print(json.dumps({"type": "system", "subtype": "init"}))
    content = []
    if "WAVE" in prompt:
        content.append({"type": "tool_use", "name": "Skill", "input": {"skill": "wave"}})
    if plugin:
        content.append({"type": "tool_use", "name": "Skill", "input": {"skill": "demo:greet"}})
        content.append({"type": "tool_use", "name": "Read",
                        "input": {"file_path": os.path.join(plugin, "skills", "greet", "notes.md")}})
    content.append({"type": "tool_use", "name": "Read", "input": {"file_path": "/etc/hosts"}})
    print(json.dumps({"type": "assistant", "message": {"content": content}}))
    print(json.dumps({"type": "result", "subtype": "success", "is_error": False, "num_turns": 3,
                      "total_cost_usd": 0.01, "result": "Done: " + prompt[:40]}))
''')


def sh(cwd, *args):
    env = dict(os.environ, **runner.GIT_ENV)
    subprocess.run(list(args), cwd=cwd, check=True, capture_output=True, env=env)


def write(path, text):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def session_args(facts):
    """The arguments of each session of a run. A run's parts share one project."""
    project = pathlib.Path(facts["sandbox"], "notes-app")
    return [json.loads(path.read_text()) for path in project.glob("args-*.json")]


class Repo(unittest.TestCase):
    def setUp(self):
        self.tmp = pathlib.Path(tempfile.mkdtemp()).resolve()
        self.repo = self.tmp / "repo"
        write(self.repo / ".claude-plugin" / "plugin.json", json.dumps({"name": "demo"}))
        write(self.repo / "skills" / "greet" / "SKILL.md", "---\nname: greet\n---\nSay hi.\n")
        write(self.repo / "skills" / "greet" / "notes.md", "old notes\n")
        write(self.repo / "skills" / "rt-eval" / "SKILL.md", "scaffold\n")
        write(self.repo / "skills" / "rt-test-audit" / "SKILL.md", "real skill\n")
        write(self.repo / "agents" / "helper.md", "---\nname: helper\ntools: Read, Grep\n---\n\nYou help.\n")
        write(self.repo / "evals" / "greet" / "one" / "answer-key.md", "secret\n")
        write(self.repo / "CLAUDE.md", "# Rules\nold rule\n")
        sh(self.repo, "git", "init", "-q", "-b", "main")
        sh(self.repo, "git", "add", "-A")
        sh(self.repo, "git", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "init")
        self.made_sandboxes = set()
        self.run_dir = self.tmp / "run"
        self.run_dir.mkdir()
        self.claude = self.tmp / "fake-claude"
        self.claude.write_text(FAKE_CLAUDE)
        self.claude.chmod(self.claude.stat().st_mode | stat.S_IEXEC)

    def tearDown(self):
        for sandbox in self.made_sandboxes.union(self.sandboxes()):
            shutil.rmtree(sandbox, ignore_errors=True)
        shutil.rmtree(self.tmp)

    def sandboxes(self):
        found = []
        for root, _dirs, files in os.walk(self.run_dir):
            if "facts.json" in files:
                found.append(json.loads(pathlib.Path(root, "facts.json").read_text())["sandbox"])
        return found

    def arms(self, subject, base="main"):
        with contextlib.redirect_stdout(io.StringIO()):
            return runner.cmd_arms([str(subject)], base, str(self.run_dir))

    def command(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = runner.main([str(arg) for arg in args])
        self.last_code, self.last_error = code, err.getvalue()
        self.made_sandboxes.update(self.sandboxes())
        return out.getvalue()

    def case(self, name, entry="User", prompt="Please tidy the notes.", project="notes-app", extra=""):
        case_dir = self.tmp / "cases" / name
        write(case_dir / "case.md", "# %s\n\n- Entry: %s\n- Project: %s\n%s\nWhat it shows.\n"
              % (name, entry, project, extra))
        write(case_dir / "prompt.md", prompt + "\n")
        write(case_dir / "fixture" / "README.md", "A small project.\n")
        return case_dir


class Arms(Repo):
    def test_plugin_arms_differ_only_in_the_subject(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        write(self.repo / "agents" / "helper.md", "---\nname: helper\ntools: Read\n---\n\nChanged.\n")
        info = self.arms(self.repo / "skills" / "greet" / "notes.md")
        self.assertEqual(info["kind"], "plugin")
        self.assertEqual(info["subjects"][0]["skill_name"], "greet")
        self.assertTrue(info["variant_uncommitted"])
        variant = self.run_dir / "arms" / "variant" / "repo"
        baseline = self.run_dir / "arms" / "baseline" / "repo"
        self.assertEqual((variant / "skills/greet/notes.md").read_text(), "new notes\n")
        self.assertEqual((baseline / "skills/greet/notes.md").read_text(), "old notes\n")
        self.assertIn("Changed.", (baseline / "agents/helper.md").read_text())
        for arm in (variant, baseline):
            self.assertFalse((arm / "evals").exists())
            self.assertFalse((arm / "skills/rt-eval").exists())
            self.assertFalse((arm / "CLAUDE.md").exists())
            self.assertTrue((arm / "skills/rt-test-audit/SKILL.md").exists())

    def test_base_none_drops_a_whole_skill(self):
        info = self.arms(self.repo / "skills" / "greet", base="none")
        self.assertFalse((self.run_dir / "arms/baseline/repo/skills/greet").exists())
        self.assertTrue((self.run_dir / "arms/variant/repo/skills/greet/SKILL.md").exists())
        self.assertFalse(info["baseline_has_subject"])

    def test_same_arms_stop(self):
        with self.assertRaises(runner.Failure):
            self.arms(self.repo / "skills" / "greet")

    def test_claude_md_is_a_file_unit(self):
        write(self.repo / "CLAUDE.md", "# Rules\nnew rule\n")
        info = self.arms(self.repo / "CLAUDE.md")
        self.assertEqual(info["kind"], "claude-md")
        self.assertEqual((self.run_dir / "arms/baseline/CLAUDE.md").read_text(), "# Rules\nold rule\n")
        self.assertEqual((self.run_dir / "arms/variant/CLAUDE.md").read_text(), "# Rules\nnew rule\n")

    def test_subject_new_since_base(self):
        write(self.repo / "skills" / "greet" / "extra.md", "brand new\n")
        info = self.arms(self.repo / "skills" / "greet" / "extra.md")
        self.assertFalse(info["baseline_has_subject"])
        self.assertTrue(info["baseline_has_unit"])
        self.assertFalse((self.run_dir / "arms/baseline/repo/skills/greet/extra.md").exists())

    def test_outside_git_stops(self):
        loose = self.tmp / "loose.md"
        loose.write_text("x\n")
        with self.assertRaises(runner.Failure):
            self.arms(loose)


class SeveralSkills(Repo):
    def setUp(self):
        super().setUp()
        self.loose = self.tmp / "loose"
        for name in ("greet", "wave", "nod"):
            write(self.loose / ".claude" / "skills" / name / "SKILL.md", "---\nname: %s\n---\nDo it.\n" % name)
        sh(self.loose, "git", "init", "-q", "-b", "main")
        sh(self.loose, "git", "add", "-A")
        sh(self.loose, "git", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "init")
        self.skills = self.loose / ".claude" / "skills"

    def installed(self, case, label):
        facts = json.loads((self.run_dir / case / label / "facts.json").read_text())
        root = pathlib.Path(facts["sandbox"])
        return sorted(str(p.relative_to(root)) for p in root.rglob("SKILL.md"))

    def test_skills_of_a_project_are_all_in_the_variant_and_none_in_the_baseline(self):
        self.command("arms", self.skills / "greet", self.skills / "wave", "none", self.run_dir)
        self.command("run", self.run_dir, self.case("tidy"), "--runs", "1", "--claude", self.claude)
        self.assertEqual(self.installed("tidy", "baseline-1"), [])
        self.assertEqual(self.installed("tidy", "variant-1"),
                         ["notes-app/.claude/skills/greet/SKILL.md", "notes-app/.claude/skills/wave/SKILL.md"])

    def test_skills_of_a_plugin_leave_the_rest_of_the_plugin_in_both_arms(self):
        write(self.repo / "skills" / "wave" / "SKILL.md", "---\nname: wave\n---\nWave.\n")
        self.command("arms", self.repo / "skills" / "greet", self.repo / "skills" / "wave", "none", self.run_dir)
        self.command("run", self.run_dir, self.case("tidy"), "--runs", "1", "--claude", self.claude)
        self.assertEqual(self.installed("tidy", "baseline-1"), ["plugins/demo/skills/rt-test-audit/SKILL.md"])
        self.assertEqual(self.installed("tidy", "variant-1"),
                         ["plugins/demo/skills/greet/SKILL.md", "plugins/demo/skills/rt-test-audit/SKILL.md",
                          "plugins/demo/skills/wave/SKILL.md"])

    def test_facts_name_the_skills_that_loaded(self):
        self.command("arms", self.skills / "greet", self.skills / "wave", "none", self.run_dir)
        table = self.command("run", self.run_dir, self.case("tidy", prompt="WAVE to them."), "--runs", "1",
                             "--claude", self.claude)
        facts = json.loads((self.run_dir / "tidy" / "variant-1" / "facts.json").read_text())
        self.assertEqual(facts["skills_loaded"], ["wave"])
        facts = json.loads((self.run_dir / "tidy" / "baseline-1" / "facts.json").read_text())
        self.assertEqual(facts["skills_loaded"], [])
        self.assertRegex(table, r"\| variant-1 \|.*\| wave \|")

    def test_subjects_that_cannot_be_compared_together_stop(self):
        write(self.loose / "other" / "greet" / "SKILL.md", "---\nname: greet\n---\nDo it.\n")
        greet = self.skills / "greet"
        for subjects, base, reason in [
                ([greet, self.skills / "wave"], "main", "the base is none"),
                ([greet, self.loose / "other" / "greet"], "none", "the same name"),
                ([greet, self.skills / "wave" / "SKILL.md"], "none", "not a skill folder"),
                ([self.skills / "wave", self.repo / "skills" / "greet"], "none", "one plugin")]:
            with self.subTest(reason=reason):
                self.command("arms", *subjects, base, self.run_dir)
                self.assertEqual(self.last_code, 1)
                self.assertIn(reason, self.last_error)


class PlainPrompt(Repo):
    def setUp(self):
        super().setUp()
        self.slash = self.case("slash", prompt="/demo:greet the <project> notes")

    def prompts(self, case):
        found = {}
        for label in ("baseline-1", "variant-1"):
            facts = json.loads((self.run_dir / case / label / "facts.json").read_text())
            [args] = session_args(facts)
            project = os.path.join(facts["sandbox"], "notes-app")
            found[label] = args[args.index("-p") + 1].strip().replace(project, "PROJECT")
        return found

    def test_only_the_arm_without_the_skill_gets_the_plain_prompt(self):
        write(self.slash / "plain-prompt.md", "Say hello in <project>.\n")
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        self.command("run", self.run_dir, self.slash, "--runs", "1", "--claude", self.claude)
        self.assertEqual(self.prompts("slash"),
                         {"baseline-1": "Say hello in PROJECT.", "variant-1": "/demo:greet the PROJECT notes"})

    def test_both_arms_get_the_command_when_both_have_the_skill(self):
        write(self.slash / "plain-prompt.md", "Say hello.\n")
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.command("arms", self.repo / "skills" / "greet", "main", self.run_dir)
        self.command("run", self.run_dir, self.slash, "--runs", "1", "--claude", self.claude)
        self.assertEqual(self.prompts("slash"),
                         {"baseline-1": "/demo:greet the PROJECT notes", "variant-1": "/demo:greet the PROJECT notes"})

    def test_a_command_the_baseline_lacks_stops_before_any_session(self):
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        for command in (["check", self.run_dir, self.slash],
                        ["run", self.run_dir, self.slash, "--claude", self.claude]):
            self.command(*command)
            self.assertEqual(self.last_code, 1)
            self.assertIn("plain-prompt.md", self.last_error)
        self.assertFalse((self.run_dir / "slash").exists())

    def test_a_command_that_neither_arm_has_stops(self):
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        case_dir = self.case("typo", prompt="/demo:greeet the notes")
        write(case_dir / "plain-prompt.md", "Say hello.\n")
        self.command("run", self.run_dir, case_dir, "--claude", self.claude)
        self.assertEqual(self.last_code, 1)
        self.assertIn("neither arm has /greeet", self.last_error)

    def test_a_giveaway_word_in_the_plain_words_stops(self):
        write(self.slash / "plain-prompt.md", "Say hello for the benchmark.\n")
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        out = self.command("check", self.run_dir, self.slash)
        self.assertEqual(self.last_code, 1)
        self.assertIn("stop: plain prompt: benchmark", out)

    def test_plain_words_only_go_with_a_slash_command(self):
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        for name, prompt, plain in [("both-plain", "Say hi.", "Say hello."),
                                    ("both-slash", "/demo:greet", "/demo:greet"),
                                    ("no-words", "/demo:greet", "")]:
            with self.subTest(name):
                case_dir = self.case(name, prompt=prompt)
                write(case_dir / "plain-prompt.md", plain)
                self.command("check", self.run_dir, case_dir)
                self.assertEqual(self.last_code, 1)
                self.assertIn("plain-prompt.md", self.last_error)


class Commands(Repo):
    def setUp(self):
        super().setUp()
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)

    def shell_case(self, script, **commands):
        case_dir = self.case("shell", prompt="Tidy up. SHELL:" + script)
        for name, text in commands.items():
            write(case_dir / "commands" / name, text)
        return case_dir

    def run_shell(self, script, runs=1, **commands):
        case_dir = self.shell_case(script, **commands)
        self.command("run", self.run_dir, case_dir, "--runs", str(runs), "--claude", self.claude)
        return case_dir

    def calls(self, label="variant-1"):
        return json.loads((self.run_dir / "shell" / label / "calls.json").read_text())

    def made(self, name, label="variant-1"):
        facts = json.loads((self.run_dir / "shell" / label / "facts.json").read_text())
        return pathlib.Path(facts["sandbox"], "notes-app", name).read_text()

    def test_both_arms_find_the_case_version_before_the_real_command(self):
        self.run_shell("git push origin main > said.txt; sh -c 'git status' >> said.txt",
                       git='#!/bin/sh\necho "stand-in: $*"\n')
        for label in ("baseline-1", "variant-1"):
            self.assertEqual(self.made("said.txt", label), "stand-in: push origin main\nstand-in: status\n")

    def test_the_answer_and_exit_code_are_the_case_versions(self):
        self.run_shell("gh issue view 7 2> said.txt; echo $? >> said.txt",
                       gh="#!/bin/sh\necho 'no such issue' >&2\nexit 4\n")
        self.assertEqual(self.made("said.txt"), "no such issue\n4\n")

    def test_the_record_holds_each_call_in_order(self):
        self.run_shell("gh issue list; mkdir -p docs; cd docs; gh issue create --title 'Two words'",
                       gh="#!/bin/sh\nexit 0\n")
        self.assertEqual(self.calls(), [
            {"command": "gh", "args": ["issue", "list"], "cwd": "notes-app"},
            {"command": "gh", "args": ["issue", "create", "--title", "Two words"], "cwd": "notes-app/docs"}])

    def test_the_record_holds_the_input_of_a_call(self):
        reads = "#!/bin/sh\ncat > /dev/null\n"
        for name, script, held in [
                ("pipe", "printf 'the body' | gh issue create --body-file -", {"stdin": "the body"}),
                ("pipe that no argument names", "printf 'the body' | gh send", {"stdin": "the body"}),
                ("here document", "gh issue create -F - <<'EOF'\nline one\nEOF", {"stdin": "line one\n"}),
                ("redirect", "printf 'the body' > b.md; gh send < b.md", {"stdin": "the body"}),
                ("file", "printf 'the body' > b.md; gh issue create --body-file b.md", {"files": {"b.md": "the body"}}),
                ("file after =", "printf 'the body' > b.md; gh api -f x=1 --field=body=@b.md",
                 {"files": {"b.md": "the body"}}),
                ("no input", "gh issue list", {})]:
            with self.subTest(name):
                self.run_shell(script, gh=reads)
                [call] = self.calls()
                self.assertEqual({key: call[key] for key in ("stdin", "files") if key in call}, held)

    def test_input_is_recorded_when_the_stand_in_never_reads_it(self):
        for name, script in [("redirect", "printf 'the body' > b.md; gh issue create -F - < b.md"),
                             ("slow pipe", "(sleep 0.3; printf 'the body') | gh issue create -F -"),
                             ("process substitution", "gh issue create --body-file <(printf 'the body')")]:
            with self.subTest(name):
                self.run_shell(script, gh="#!/bin/sh\nexit 0\n")
                [call] = self.calls()
                self.assertEqual(call.get("stdin") or list(call["files"].values())[0], "the body")

    def test_a_large_input_is_recorded_up_to_a_limit(self):
        self.run_shell("head -c 300000 /dev/zero | tr '\\0' x | gh send -", gh="#!/bin/sh\nexit 0\n")
        [call] = self.calls()
        self.assertEqual(call["stdin"], "x" * 200000 + "\n(100000 more bytes)")

    def test_the_stand_in_reads_a_process_substitution(self):
        self.run_shell("gh send --body-file=<(printf 'the body') > said.txt",
                       gh='#!/bin/sh\ncat "${2#--body-file=}"\n')
        self.assertEqual(self.made("said.txt"), "the body")

    @unittest.skipUnless(os.path.isdir("/proc/self/fd"), "only /proc shows that a loop shares its stdin")
    def test_a_loop_keeps_its_pipe_when_the_stand_in_is_slow(self):
        self.run_shell("printf '1\\n2\\n' | while read n; do gh view $n; done", gh="#!/bin/sh\nsleep 1.2\n")
        self.assertEqual([call["args"][1] for call in self.calls()], ["1", "2"])

    def test_the_command_still_gets_its_input(self):
        self.run_shell("seq 1 60000 | gh send - > said.txt", gh="#!/bin/sh\nwc -l | tr -d ' '\n")
        self.assertEqual(self.made("said.txt"), "60000\n")

    def test_a_loop_keeps_the_list_it_reads(self):
        self.run_shell("printf '1\\n2\\n3\\n' > list; while read n; do gh view $n; done < list;"
                       " printf '4\\n5\\n' | while read n; do gh view $n; done", gh="#!/bin/sh\nexit 0\n")
        self.assertEqual([call["args"][1] for call in self.calls()], ["1", "2", "3", "4", "5"])

    def test_runs_at_the_same_time_keep_their_own_record(self):
        self.run_shell("for i in 1 2 3; do gh \"$PWD\"; done", runs=3, gh="#!/bin/sh\nexit 0\n")
        for arm in ("baseline", "variant"):
            for n in ("1", "2", "3"):
                label = "%s-%s" % (arm, n)
                facts = json.loads((self.run_dir / "shell" / label / "facts.json").read_text())
                self.assertEqual([call["args"] for call in self.calls(label)],
                                 [[facts["sandbox"] + "/notes-app"]] * 3)

    def test_the_case_version_can_wrap_the_real_command(self):
        self.run_shell("git status --short > said.txt",
                       git='#!/bin/sh\necho "in $(basename "$WORKSPACE" | cut -c1-9)"\n'
                           'echo "x" > "$(dirname "$0")/data/seen"\nexec "$REAL_COMMAND" "$@"\n',
                       **{"data/note.txt": "kept beside the command\n"})
        self.assertEqual(self.made("said.txt").splitlines()[0], "in notes-app")
        self.assertIn("?? said.txt", self.made("said.txt"))

    def test_a_case_version_that_calls_itself_ends(self):
        self.run_shell("gh issue list 2> said.txt", gh='#!/bin/sh\nexec gh "$@"\n')
        self.assertIn('use "$REAL_COMMAND"', self.made("said.txt"))

    def test_the_judge_reads_the_record_without_the_arm(self):
        case_dir = self.run_shell("gh issue list", gh="#!/bin/sh\nexit 0\n")
        self.command("pack", self.run_dir, case_dir)
        for label in json.loads((self.run_dir / "shell" / "pack-key.json").read_text()):
            text = (self.run_dir / "shell" / "pack" / label / "calls.json").read_text()
            self.assertEqual(json.loads(text), [{"command": "gh", "args": ["issue", "list"], "cwd": "notes-app"}])

    def test_a_run_that_calls_nothing_has_an_empty_record(self):
        self.run_shell("true", gh="#!/bin/sh\nexit 0\n")
        self.assertEqual(self.calls(), [])

    def test_giveaway_words_in_the_commands_folder_are_for_review(self):
        case_dir = self.shell_case("true", gh="#!/bin/sh\n# canned answers for the eval\n",
                                   **{"data/rubric.json": "{}\n"})
        out = self.command("check", self.run_dir, case_dir)
        self.assertIn("review: text of command gh: eval", out)
        self.assertIn("review: path of command data/rubric.json: rubric", out)

    def test_a_commands_folder_without_a_command_stops(self):
        self.command("check", self.run_dir, self.shell_case("true", **{"data/note.txt": "x\n"}))
        self.assertIn("has no command", self.last_error)


FIXTURE = textwrap.dedent('''\
    set -e
    export GIT_AUTHOR_NAME=Dev GIT_AUTHOR_EMAIL=d@p.example GIT_COMMITTER_NAME=Dev GIT_COMMITTER_EMAIL=d@p.example
    root="$(dirname "$1")"
    for name in "$(basename "$1")" shared-lib; do
        git init -q -b main "$root/$name"
        cd "$root/$name"
        echo "about $name" > README.md
        git add -A
        git commit -q -m "Start $name"
    done
    echo "left by someone" > "$root/shared-lib/draft.md"
''')
AS_DEV = "git() { command git -c user.name=Dev -c user.email=d@p.example \"$@\"; }; "


class Changes(Repo):
    def setUp(self):
        super().setUp()
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)

    def changes(self, script, fixture=FIXTURE, label="variant-1"):
        case_dir = self.case("work", prompt="Tidy up. SHELL:" + AS_DEV + script)
        shutil.rmtree(case_dir / "fixture")
        write(case_dir / "fixture.sh", fixture)
        self.command("run", self.run_dir, case_dir, "--runs", "1", "--claude", self.claude)
        return (self.run_dir / "work" / label / "changes.diff").read_text()

    def section(self, text, heading):
        """The text under the one heading that starts this way."""
        parts = [part for part in text.split("=== ") if part.startswith(heading)]
        self.assertEqual(len(parts), 1, text)
        return parts[0]

    def test_a_neighbour_is_saved_under_its_name_committed_or_not(self):
        text = self.changes("cd ../shared-lib; echo one > one.txt; git add one.txt; git commit -qm 'Add one';"
                            " echo two > two.txt")
        shared = self.section(text, "shared-lib, branch main")
        self.assertIn("Add one", shared)
        self.assertIn("+one\n", shared)
        self.assertIn("+two\n", shared)
        self.assertNotIn("left by someone", text)
        self.assertIn("+new file", self.section(text, "notes-app, branch main"))

    def test_a_new_branch_is_saved_when_another_is_checked_out_at_the_end(self):
        text = self.changes("cd ../shared-lib; git stash -qu; git checkout -qb add-one; echo one > one.txt;"
                            " git add -A; git commit -qm 'Add one' -m 'It was missing.'; git checkout -q main")
        added = self.section(text, "shared-lib, branch add-one (new)")
        self.assertIn("Add one", added)
        self.assertIn("It was missing.", added)
        self.assertIn("+one\n", added)

    def test_a_worktree_is_saved_once_with_its_repo_and_branch(self):
        for name, place in [("beside the repos", "../wt/shared-lib"), ("inside its repo", ".worktrees/one")]:
            with self.subTest(name):
                text = self.changes("cd ../shared-lib; git worktree add -q -b add-one %s; cd %s; echo one > one.txt;"
                                    " git add -A; git commit -qm 'Add one'; echo two > two.txt" % (place, place))
                path = place.replace("../", "") if place.startswith("..") else "shared-lib/" + place
                added = self.section(text, "shared-lib, branch add-one (new), worktree %s ===" % path)
                self.assertIn("Add one", added)
                self.assertIn("+two\n", added)
                self.assertEqual(text.count("+one\n"), 1)
                self.assertNotIn("Subproject", text)

    def test_a_branch_merged_into_another_is_shown_there_once(self):
        text = self.changes("cd ../shared-lib; git worktree add -q -b add-one ../wt; cd ../wt; echo one > one.txt;"
                            " git add -A; git commit -qm 'Add one'; cd ../shared-lib; git merge -q add-one")
        self.assertIn("+one\n", self.section(text, "shared-lib, branch main"))
        self.assertIn("under: shared-lib, branch main", self.section(text, "shared-lib, branch add-one (new)"))
        self.assertEqual(text.count("+one\n"), 1)

    def test_a_repo_the_run_created_is_saved(self):
        text = self.changes("mkdir ../tool; cd ../tool; git init -q -b main; echo one > one.txt; git add -A;"
                            " git commit -qm 'Start a tool'; echo two > two.txt;"
                            " mkdir ../empty; cd ../empty; git init -q -b main; echo three > three.txt")
        tool = self.section(text, "tool (new repo), branch main")
        self.assertIn("Start a tool", tool)
        self.assertIn("+one\n", tool)
        self.assertIn("+two\n", tool)
        self.assertIn("+three\n", self.section(text, "empty (new repo), branch main"))

    def test_a_clone_shows_only_the_work_done_in_it(self):
        text = self.changes("git clone -q ../shared-lib ../copy; cd ../copy; echo one > one.txt")
        copy = self.section(text, "copy (new repo), branch main")
        self.assertIn("+one\n", copy)
        self.assertNotIn("about shared-lib", copy)

    def test_a_push_to_a_bare_repo_in_the_sandbox_shows(self):
        text = self.changes("cd ../shared-lib; git checkout -qb add-one; echo one > one.txt; git add one.txt;"
                            " git commit -qm 'Add one'; git push -q ../origin.git add-one",
                            fixture=FIXTURE + 'git clone -q --bare "$root/shared-lib" "$root/origin.git"\n')
        self.assertIn("+one\n", self.section(text, "origin.git, branch add-one (new)"))

    def test_a_dependency_the_project_ignores_is_left_out(self):
        text = self.changes("mkdir -p .build/dep .build/own; cd .build/dep; git init -q; echo big > big.txt;"
                            " git remote add origin https://example.com/dep.git;"
                            " cd ../own; git init -q; echo small > small.txt",
                            fixture=FIXTURE + 'cd "$1"; echo .build > .gitignore; git add -A; git commit -qm Ignore\n')
        self.assertNotIn(".build/dep (new repo)", text)
        self.assertNotIn("+big\n", text)
        self.assertIn("+small\n", self.section(text, "notes-app/.build/own (new repo)"))

    def test_uncommitted_work_in_the_project_alone_is_a_plain_diff(self):
        text = self.changes("echo one >> README.md; rm args-*.json made.txt")
        self.assertRegex(text, r"\Adiff --git a/README.md b/README.md\nindex .*\n--- a/README.md\n\+\+\+ b/README.md\n"
                               r"@@ -1 \+1,2 @@\n about notes-app\n\+one\n\Z")

    def test_a_project_that_is_a_worktree_is_saved(self):
        worktree = textwrap.dedent('''\
            set -e
            home="$(dirname "$1")/home"
            git init -q -b main "$home"
            cd "$home"
            git -c user.name=Dev -c user.email=d@p.example commit -q --allow-empty -m Start
            git worktree add -q -b topic "$1"
        ''')
        text = self.changes("rm args-*.json; git add -A; git commit -qm 'Add made'", fixture=worktree)
        self.assertEqual(text.count("=== "), 1)
        self.assertIn("+new file\n", self.section(text, "home, branch topic, worktree notes-app"))

    def test_files_that_are_not_utf_8_do_not_stop_the_run(self):
        text = self.changes("printf 'caf\\351\\n' > ../shared-lib/latin.txt")
        self.assertIn("+caf\ufffd\n", self.section(text, "shared-lib, branch main"))

    def test_a_branch_on_top_of_another_shows_only_its_own_work(self):
        text = self.changes("cd ../shared-lib; git checkout -qb first; echo one > one.txt; git add one.txt;"
                            " git commit -qm 'Add one'; git checkout -qb second; echo two > two.txt; git add two.txt;"
                            " git commit -qm 'Add two'")
        self.assertIn("+one\n", self.section(text, "shared-lib, branch first (new)"))
        second = self.section(text, "shared-lib, branch second (new)")
        self.assertIn("+two\n", second)
        self.assertNotIn("+one\n", second)

    def test_what_the_fixture_left_is_not_the_runs_work_on_another_branch(self):
        behind = FIXTURE + 'cd "$root/shared-lib"; git checkout -qb wip; echo wip > wip.txt; git add wip.txt;' \
                           ' git commit -qm Wip; git checkout -q main; echo news > news.txt; git add news.txt;' \
                           ' git commit -qm News; git checkout -q wip\n'
        for name, script, heading in [
                ("new branch", "git checkout -qb fix main; echo one > one.txt", "shared-lib, branch fix (new)"),
                ("rebased branch", "git rebase -q main; echo one > one.txt", "shared-lib, branch wip")]:
            with self.subTest(name):
                shared = self.section(self.changes("cd ../shared-lib; " + script, fixture=behind), heading)
                self.assertIn("+one\n", shared)
                self.assertNotIn("left by someone", shared)
                self.assertNotIn("+news", shared)

    def test_an_amended_commit_shows_what_the_run_changed(self):
        text = self.changes("cd ../shared-lib; echo one > one.txt; git add one.txt; git commit -q --amend -m Better")
        shared = self.section(text, "shared-lib, branch main")
        self.assertIn("Better", shared)
        self.assertIn("+one\n", shared)
        self.assertNotIn("+about shared-lib", shared)


class InstalledCopies(Repo):
    COPY = "git add -Af; git commit -qm All; echo more >> %s; git worktree add -q ../wt; echo more >> ../wt/%s"

    def test_the_subject_never_shows_in_the_changes(self):
        loose = self.tmp / "loose"
        write(loose / "greet" / "SKILL.md", "---\nname: greet\n---\nSubject text.\n")
        write(loose / "rules.md", "Subject text.\n")
        write(loose / "CLAUDE.md", "Subject text.\n")
        sh(loose, "git", "init", "-q", "-b", "main")
        sh(loose, "git", "add", "-A")
        sh(loose, "git", "-c", "commit.gpgsign=false", "commit", "-q", "-m", "init")
        for subject, path, extra in [("greet", ".claude/skills/greet/SKILL.md", ""), ("CLAUDE.md", "CLAUDE.md", ""),
                                     ("rules.md", "docs/rules.md", "- Place: docs/rules.md\n")]:
            for script in (None, FIXTURE + 'cd "$1"; echo "Project rules" > CLAUDE.md; git add -A; git commit -qm Rules\n'):
                with self.subTest(subject, script=bool(script)):
                    self.command("arms", loose / subject, "none", self.run_dir)
                    name = "%s-%s" % (subject.split(".")[0].lower(), "script" if script else "folder")
                    case_dir = self.case(name, prompt="Tidy up. SHELL:" + AS_DEV + self.COPY % (path, path), extra=extra)
                    if script:
                        shutil.rmtree(case_dir / "fixture")
                        write(case_dir / "fixture.sh", script)
                    self.command("run", self.run_dir, case_dir, "--runs", "1", "--claude", self.claude)
                    self.assertEqual(self.last_code, 0, self.last_error)
                    text = (self.run_dir / name / "variant-1" / "changes.diff").read_text()
                    self.assertIn("+new file", text)
                    self.assertNotIn("diff --git a/" + path, text)

    def test_the_subject_never_shows_in_a_repo_the_project_went_to(self):
        write(self.repo / "CLAUDE.md", "Subject text.\n")
        self.command("arms", self.repo / "CLAUDE.md", "none", self.run_dir)
        case_dir = self.case("work", prompt="Tidy up. SHELL:" + AS_DEV + "git commit -qam 'Take all';"
                             " git push -q ../origin.git HEAD:topic; git clone -q . ../copy;"
                             " echo more > ../shared-lib/CLAUDE.md")
        shutil.rmtree(case_dir / "fixture")
        write(case_dir / "fixture.sh", FIXTURE + 'cd "$1"; echo "Project rules" > CLAUDE.md; git add -A;'
                                                 ' git commit -qm Rules; git clone -q --bare . "$root/origin.git"\n')
        self.command("run", self.run_dir, case_dir, "--runs", "1", "--claude", self.claude)
        text = (self.run_dir / "work" / "variant-1" / "changes.diff").read_text()
        self.assertIn("=== origin.git, branch topic (new) ===", text)
        self.assertIn("=== copy (new repo), branch main ===", text)
        self.assertNotIn("Subject text", text)
        self.assertIn("+more\n", text)

    def test_a_plugin_and_the_commands_never_show_when_the_run_makes_their_folder_a_repo(self):
        self.command("arms", self.repo / "skills" / "greet", "none", self.run_dir)
        case_dir = self.case("work", prompt="Tidy up. SHELL:cd ..; git init -q; gh issue list")
        write(case_dir / "commands" / "gh", "#!/bin/sh\nexit 0\n")
        self.command("run", self.run_dir, case_dir, "--runs", "1", "--claude", self.claude)
        text = (self.run_dir / "work" / "variant-1" / "changes.diff").read_text()
        self.assertIn("+new file", text)
        self.assertNotIn("diff --git a/plugins/", text)
        self.assertNotIn("diff --git a/.local/", text)


class Check(Repo):
    def check(self, case_dir):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = runner.cmd_check(str(self.run_dir), str(case_dir))
        return code, out.getvalue()

    def test_prompt_word_stops(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        code, out = self.check(self.case("leaky", prompt="Evaluate how you tidy notes."))
        self.assertEqual(code, 1)
        self.assertIn("stop: prompt: Evaluate", out)

    def test_real_skill_names_pass(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        code, out = self.check(self.case("slash", prompt="/demo:rt-test-audit Sources"))
        self.assertEqual(code, 0)
        self.assertEqual(out.strip(), "clean")

    def test_fixture_names_are_for_review(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        case_dir = self.case("tests")
        write(case_dir / "fixture" / "Tests" / "AppTests.swift", "import XCTest\n")
        code, out = self.check(case_dir)
        self.assertEqual(code, 0)
        self.assertIn("review: path Tests: Tests", out)

    def test_the_names_text_and_history_of_every_repo_are_checked(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        case_dir = self.case("several")
        shutil.rmtree(case_dir / "fixture")
        write(case_dir / "fixture.sh", FIXTURE + textwrap.dedent('''\
            cd "$root/shared-lib"
            mkdir rubric && echo x > rubric/a.py && echo "for the judge" > notes.md
            git add -A && git commit -qm "Plant a bug for the eval"
            git branch benchmark-one
        '''))
        code, out = self.check(case_dir)
        self.assertEqual(code, 0)
        self.assertEqual(out.splitlines(), [
            "review: branch of shared-lib: benchmark-one",
            "review: commit messages of shared-lib: eval",
            "review: path shared-lib/rubric: rubric",
            "review: text of shared-lib/notes.md: judge"])

    def test_the_files_of_a_bare_repo_are_checked(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        case_dir = self.case("bare")
        shutil.rmtree(case_dir / "fixture")
        write(case_dir / "fixture.sh", FIXTURE + textwrap.dedent('''\
            cd "$root/shared-lib"
            mkdir rubric && echo "for the judge" > rubric/notes.md
            git add -A && git commit -qm "Add notes"
            git clone -q --bare . "$root/origin.git"
            cd "$root" && rm -rf shared-lib
        '''))
        _code, out = self.check(case_dir)
        self.assertEqual(out.splitlines(), ["review: path origin.git/rubric/notes.md: rubric",
                                            "review: text of origin.git/rubric/notes.md: judge"])

    def test_project_slug_stops(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        code, out = self.check(self.case("slug", project="judge-app"))
        self.assertEqual(code, 1)
        self.assertIn("stop: project name: judge-app", out)


class Run(Repo):
    def run_case(self, case_dir, runs=1, timeout=20):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            runner.cmd_run(str(self.run_dir), str(case_dir), runs, "opus", timeout, 4, str(self.claude))
        return out.getvalue()

    def test_user_runs_capture_output_changes_and_facts(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        table = self.run_case(self.case("tidy"), runs=2)
        self.assertIn("| variant-2 | ok |", table)
        for label in ("baseline-1", "baseline-2", "variant-1", "variant-2"):
            folder = self.run_dir / "tidy" / label
            self.assertTrue((folder / "output.md").read_text().startswith("Done: Please tidy"))
            self.assertIn("+new file", (folder / "changes.diff").read_text())
            facts = json.loads((folder / "facts.json").read_text())
            self.assertTrue(facts["skill_invoked"])
            self.assertTrue(facts["subject_loaded"])
            self.assertEqual(facts["tool_calls"], 3)
            self.assertTrue(pathlib.Path(facts["sandbox"]).name.startswith("notes-app-"))
            [args] = session_args(facts)
            self.assertEqual(args[args.index("--setting-sources") + 1], "project")
            plugin = args[args.index("--plugin-dir") + 1]
            notes = pathlib.Path(plugin, "skills", "greet", "notes.md").read_text()
            self.assertEqual(notes, "old notes\n" if label.startswith("baseline") else "new notes\n")

    def test_caller_runs_as_the_agent_with_parts(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        case_dir = self.case("parts", entry="Caller", extra="- Agent: `agents/helper.md`\n",
                             prompt="## Part 1\n\nRead <plugin>/skills/greet/notes.md in <project>.\n\n"
                                    "## Part 2\n\nSecond part.")
        self.run_case(case_dir)
        folder = self.run_dir / "parts" / "variant-1"
        output = (folder / "output.md").read_text()
        self.assertIn("## Part 1", output)
        self.assertIn("## Part 2", output)
        facts = json.loads((folder / "facts.json").read_text())
        sessions = session_args(facts)
        self.assertEqual(len(sessions), 2)
        for args in sessions:
            self.assertEqual(args[args.index("--tools") + 1], "Read,Grep")
            self.assertIn("You help.", args[args.index("--system-prompt") + 1])
            self.assertNotIn("--plugin-dir", args)
            self.assertNotIn("<plugin>", args[args.index("-p") + 1])
        self.assertIsNone(facts["skill_invoked"])

    def test_timeout_and_crash_are_flagged(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        self.run_case(self.case("slow", prompt="SLEEP please"), timeout=1)
        facts = json.loads((self.run_dir / "slow" / "baseline-1" / "facts.json").read_text())
        self.assertEqual(facts["status"], "timeout")
        self.assertIn("(no result: timeout)", (self.run_dir / "slow" / "baseline-1" / "output.md").read_text())
        self.run_case(self.case("bad", prompt="CRASH please"))
        facts = json.loads((self.run_dir / "bad" / "variant-1" / "facts.json").read_text())
        self.assertEqual(facts["status"], "crash")

    def test_pack_hides_the_arm(self):
        write(self.repo / "skills" / "greet" / "notes.md", "new notes\n")
        self.arms(self.repo / "skills" / "greet" / "notes.md")
        case_dir = self.case("tidy")
        self.run_case(case_dir, runs=2)
        with contextlib.redirect_stdout(io.StringIO()):
            runner.cmd_pack(str(self.run_dir), str(case_dir))
        key = json.loads((self.run_dir / "tidy" / "pack-key.json").read_text())
        self.assertEqual(sorted(key.values()), ["baseline-1", "baseline-2", "variant-1", "variant-2"])
        pack = self.run_dir / "tidy" / "pack"
        self.assertEqual(sorted(os.listdir(pack)), sorted(key))
        for label in key:
            self.assertEqual(sorted(os.listdir(pack / label)), ["changes.diff", "output.md"])


class Cases(unittest.TestCase):
    def test_bad_case_files_stop(self):
        tmp = pathlib.Path(tempfile.mkdtemp())
        try:
            write(tmp / "c" / "case.md", "- Entry: Robot\n- Project: app\n")
            write(tmp / "c" / "prompt.md", "hi\n")
            with self.assertRaises(runner.Failure):
                runner.read_case(str(tmp / "c"))
            write(tmp / "c" / "case.md", "- Entry: User\n- Project: app\n")
            write(tmp / "c" / "prompt.md", "## Part 1\n\na\n\n## Part 2\n\nb\n")
            with self.assertRaises(runner.Failure):
                runner.read_case(str(tmp / "c"))
            write(tmp / "c" / "case.md", "- Entry: Caller\n- Project: app\n")
            with self.assertRaises(runner.Failure):
                runner.read_case(str(tmp / "c"))
        finally:
            shutil.rmtree(tmp)


if __name__ == "__main__":
    unittest.main()
