#!/usr/bin/env python3
import argparse
import concurrent.futures
import json
import os
import random
import re
import shlex
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time

import workspace
from workspace import GIT_ENV, Failure, git

USAGE = """Build the arms, sandboxes and runs of an rt-eval eval.

  arms <subject>... <base ref | none> <run dir>
                                               copy the install unit of each subject once per arm
  check <run dir> <case dir>                   list the words a run would see that give the eval away
  run <run dir> <case dir> [options]           run both arms of one case in isolated headless sessions
  pack <run dir> <case dir>                    copy every run's output under a shuffled label, for the judge
"""

PLUGIN_PARTS = (".claude-plugin", "skills", "agents", "commands", "hooks", "output-styles",
                ".mcp.json", ".lsp.json")
ENTRY_PARTS = ("skills", "agents", "commands", "output-styles")
BANNED = ("eval", "test", "judg", "experiment", "rubric", "score", "scoring", "compar",
          "benchmark", "candidate", "arena", "baseline", "variant")
SCAFFOLD = ("eval", "judg", "experiment", "rubric", "benchmark", "candidate", "arena")
BANNED_RE = re.compile(r"(?<![A-Za-z])(%s)" % "|".join(BANNED), re.IGNORECASE)
SCAFFOLD_RE = re.compile(r"(?<![A-Za-z])(%s)" % "|".join(SCAFFOLD), re.IGNORECASE)
FIELD_RE = re.compile(r"^- (Entry|Project|Covers|Agent|Place): *(.*?) *$", re.MULTILINE)
PART_RE = re.compile(r"^## Part \d+[^\n]*\n", re.MULTILINE)
SLUG_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
ARMS = ("baseline", "variant")
TEXT_SUFFIXES = (".md", ".txt", ".rst")
LAUNCH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "launch.py")


def find_up(start, stop, test):
    here = start
    while True:
        if test(here):
            return here
        if here == stop or os.path.dirname(here) == here:
            return None
        here = os.path.dirname(here)


def detect_unit(repo, subject):
    if os.path.basename(subject) in ("CLAUDE.md", "AGENTS.md"):
        return "claude-md", subject
    start = subject if os.path.isdir(subject) else os.path.dirname(subject)
    plugin = find_up(start, repo, lambda d: os.path.isfile(os.path.join(d, ".claude-plugin", "plugin.json")))
    if plugin:
        return "plugin", plugin
    skill = find_up(start, repo, lambda d: os.path.isfile(os.path.join(d, "SKILL.md")))
    if skill:
        return "skill", skill
    if os.path.isfile(subject):
        return "file", subject
    raise Failure("%s is a folder that is neither a plugin nor a skill" % subject)


def locate(subject):
    subject = os.path.realpath(subject)
    if not os.path.exists(subject):
        raise Failure("%s does not exist" % subject)
    probe = os.path.dirname(subject) if os.path.isfile(subject) else subject
    top = git(probe, "rev-parse", "--show-toplevel", check=False)
    if top.returncode != 0:
        raise Failure("%s is not in a git repo" % subject)
    repo = os.path.realpath(top.stdout.strip())
    kind, unit = detect_unit(repo, subject)
    unit_name = os.path.basename(unit)
    return {"repo": repo, "kind": kind, "path": subject, "unit": unit, "unit_name": unit_name,
            "subject_in_unit": os.path.relpath(subject, unit) if kind in ("plugin", "skill") else unit_name}


def require_skills_that_install_together(found, base):
    for subject in found:
        if not os.path.isfile(os.path.join(subject["path"], "SKILL.md")):
            raise Failure("%s is not a skill folder: several subjects are all skills" % subject["path"])
    names = [os.path.basename(subject["path"]) for subject in found]
    if len(set(names)) < len(names):
        raise Failure("two of the skills have the same name: %s" % ", ".join(names))
    homes = {(s["repo"], s["kind"], s["unit"] if s["kind"] == "plugin" else None) for s in found}
    if len(homes) > 1:
        raise Failure("the skills are not all in one plugin, or all outside a plugin in one repo")
    if base != "none":
        raise Failure("several skills are compared with having none of them: the base is none, not %s" % base)


def skill_name(unit_kind, unit, subject):
    if unit_kind not in ("plugin", "skill"):
        return None
    start = subject if os.path.isdir(subject) else os.path.dirname(subject)
    found = find_up(start, unit, lambda d: os.path.isfile(os.path.join(d, "SKILL.md")))
    return os.path.basename(found) if found else None


def listed_files(repo, unit):
    rel = os.path.relpath(unit, repo)
    out = git(repo, "ls-files", "-co", "--exclude-standard", "-z", "--", rel).stdout
    return [p for p in out.split("\0") if p]


def keep_in_plugin(rel_in_unit, subjects_in_unit):
    parts = rel_in_unit.split("/")
    if parts[0] not in PLUGIN_PARTS:
        return False
    if parts[0] in ENTRY_PARTS and len(parts) > 1:
        entry = "/".join(parts[:2])
        holds_subject = any(subject == "." or subject == entry or subject.startswith(entry + "/")
                            or entry.startswith(subject + "/") for subject in subjects_in_unit)
        if SCAFFOLD_RE.search(parts[1]) and not holds_subject:
            return False
    return True


def copy_unit(repo, kind, unit, subjects_in_unit, dest):
    if kind in ("claude-md", "file"):
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copy2(unit, dest)
        return
    for rel in listed_files(repo, unit):
        src = os.path.join(repo, rel)
        rel_in_unit = os.path.relpath(src, unit)
        if kind == "plugin" and not keep_in_plugin(rel_in_unit, subjects_in_unit):
            continue
        if not os.path.isfile(src):
            continue
        target = os.path.join(dest, rel_in_unit)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(src, target)


def remove_path(path):
    if os.path.isdir(path) and not os.path.islink(path):
        shutil.rmtree(path)
    elif os.path.lexists(path):
        os.remove(path)


def extract_at(repo, ref, rel, dest_root, strip):
    proc = subprocess.run(["git", "-C", repo, "archive", "--format=tar", ref, "--", rel],
                          capture_output=True)
    if proc.returncode != 0:
        return False
    with tempfile.TemporaryDirectory() as tmp:
        tar_path = os.path.join(tmp, "a.tar")
        with open(tar_path, "wb") as fh:
            fh.write(proc.stdout)
        with tarfile.open(tar_path) as tar:
            members = [m for m in tar.getmembers() if m.isfile()]
            if not members:
                return False
            for m in members:
                rel_out = os.path.relpath(m.name, strip) if strip != "." else m.name
                target = os.path.join(dest_root, rel_out)
                os.makedirs(os.path.dirname(target), exist_ok=True)
                with tar.extractfile(m) as src, open(target, "wb") as out:
                    shutil.copyfileobj(src, out)
    return True


def tree_digest(root):
    found = {}
    for here, _dirs, files in os.walk(root):
        for name in files:
            path = os.path.join(here, name)
            with open(path, "rb") as fh:
                found[os.path.relpath(path, root)] = fh.read()
    return found


def cmd_arms(subjects, base, run_dir):
    found = [locate(subject) for subject in subjects]
    if len(found) > 1:
        require_skills_that_install_together(found, base)
    repo, kind = found[0]["repo"], found[0]["kind"]
    plugin_name = None
    if kind == "plugin":
        with open(os.path.join(found[0]["unit"], ".claude-plugin", "plugin.json")) as fh:
            plugin_name = json.load(fh).get("name") or found[0]["unit_name"]
    arms_dir = os.path.join(run_dir, "arms")
    if os.path.exists(arms_dir):
        shutil.rmtree(arms_dir)
    os.makedirs(os.path.join(arms_dir, "baseline"))
    for unit, unit_name in sorted({(s["unit"], s["unit_name"]) for s in found}):
        variant = os.path.join(arms_dir, "variant", unit_name)
        baseline = os.path.join(arms_dir, "baseline", unit_name)
        copy_unit(repo, kind, unit, [s["subject_in_unit"] for s in found if s["unit"] == unit], variant)
        if os.path.isdir(variant):
            shutil.copytree(variant, baseline)
        else:
            shutil.copy2(variant, baseline)
    base_sha = None
    if base != "none":
        resolved = git(repo, "rev-parse", "--verify", base + "^{commit}", check=False)
        if resolved.returncode != 0:
            raise Failure("base %s is not a commit" % base)
        base_sha = resolved.stdout.strip()
    baselines = [put_baseline_subject(repo, subject, base_sha, os.path.join(arms_dir, "baseline"))
                 for subject in found]
    rels = [os.path.relpath(s["path"], repo) for s in found]
    if tree_digest(os.path.join(arms_dir, "baseline")) == tree_digest(os.path.join(arms_dir, "variant")):
        raise Failure("the arms are the same: %s does not differ at %s" % (", ".join(rels), base))
    dirty = git(repo, "status", "--porcelain", "--", *rels).stdout.strip() != ""
    info = {
        "repo": repo, "kind": kind, "plugin_name": plugin_name,
        "subjects": [{"path": rel, "unit": os.path.relpath(s["unit"], repo), "unit_name": s["unit_name"],
                      "subject_in_unit": s["subject_in_unit"],
                      "skill_name": skill_name(kind, s["unit"], s["path"])} for s, rel in zip(found, rels)],
        "base": base, "base_sha": base_sha, "baseline_has_subject": any(baselines),
        "baseline_has_unit": all(os.path.exists(os.path.join(arms_dir, "baseline", s["unit_name"])) for s in found),
        "variant_head": git(repo, "rev-parse", "HEAD").stdout.strip(), "variant_uncommitted": dirty,
    }
    with open(os.path.join(run_dir, "arms.json"), "w") as fh:
        json.dump(info, fh, indent=2)
    return info


def put_baseline_subject(repo, subject, base_sha, arm_dir):
    """Replaces the variant's subject in the baseline's copy with the one at the base, if it was there."""
    kind, unit, subject_in_unit = subject["kind"], subject["unit"], subject["subject_in_unit"]
    subject_rel = os.path.relpath(subject["path"], repo)
    baseline = os.path.join(arm_dir, subject["unit_name"])
    whole = kind in ("claude-md", "file") or subject_in_unit == "."
    remove_path(baseline if whole else os.path.join(baseline, subject_in_unit))
    present = False
    if base_sha:
        if kind in ("claude-md", "file"):
            dest_root, strip = os.path.dirname(baseline), os.path.dirname(subject_rel) or "."
        else:
            dest_root, strip = baseline, os.path.relpath(unit, repo)
        os.makedirs(dest_root, exist_ok=True)
        present = extract_at(repo, base_sha, subject_rel, dest_root, strip)
        if present and kind == "plugin":
            for path in list(tree_digest(baseline)):
                if not keep_in_plugin(path, [subject_in_unit]):
                    remove_path(os.path.join(baseline, path))
    if os.path.isdir(baseline) and not os.listdir(baseline):
        os.rmdir(baseline)
    return present


def read_plain_prompt(case_dir, entry, prompt):
    path = os.path.join(case_dir, "plain-prompt.md")
    if not os.path.isfile(path):
        return None
    if entry != "user" or not prompt.startswith("/"):
        raise Failure("%s only goes with a User case whose prompt.md starts with a slash command" % path)
    with open(path) as fh:
        plain = fh.read().strip()
    if not plain or plain.startswith("/"):
        raise Failure("%s says in plain words what the slash command asks for" % path)
    return plain


def read_stand_ins(case_dir):
    folder = os.path.join(case_dir, "commands")
    if not os.path.isdir(folder):
        return []
    names = sorted(name for name in os.listdir(folder)
                   if not name.startswith(".") and os.path.isfile(os.path.join(folder, name)))
    if not names:
        raise Failure("%s has no command: each file directly in it is one" % folder)
    return names


def read_case(case_dir):
    path = os.path.join(case_dir, "case.md")
    if not os.path.isfile(path):
        raise Failure("%s has no case.md" % case_dir)
    with open(path) as fh:
        text = fh.read()
    fields = dict(FIELD_RE.findall(text))
    entry = fields.get("Entry", "").strip().lower()
    if entry not in ("user", "caller"):
        raise Failure("%s: Entry is %r, not User or Caller" % (path, fields.get("Entry")))
    project = fields.get("Project", "").strip("` ")
    if not SLUG_RE.match(project):
        raise Failure("%s: Project %r is not a lower-case slug" % (path, project))
    prompt_path = os.path.join(case_dir, "prompt.md")
    if not os.path.isfile(prompt_path):
        raise Failure("%s has no prompt.md" % case_dir)
    with open(prompt_path) as fh:
        prompt = fh.read()
    pieces = PART_RE.split(prompt)
    parts = [p.strip() for p in pieces[1:]] if len(pieces) > 1 else [prompt.strip()]
    if entry == "user" and len(parts) > 1:
        raise Failure("%s: a User case has one prompt, not parts" % prompt_path)
    if any(not p for p in parts):
        raise Failure("%s: a prompt is empty" % prompt_path)
    agent = fields.get("Agent", "").strip("` ") or None
    if entry == "caller" and not agent:
        raise Failure("%s: a Caller case names its Agent" % path)
    return {
        "plain_prompt": read_plain_prompt(case_dir, entry, parts[0]), "stand_ins": read_stand_ins(case_dir),
        "name": os.path.basename(os.path.normpath(case_dir)), "dir": os.path.realpath(case_dir),
        "entry": entry, "project": project, "agent": agent,
        "place": fields.get("Place", "").strip("` ") or None, "parts": parts,
    }


def arm_commands(run_dir, arm):
    """The slash commands that an arm's copy of the subject brings, without their plugin."""
    names = set()
    for here, _dirs, files in os.walk(os.path.join(run_dir, "arms", arm)):
        if "SKILL.md" in files:
            names.add(os.path.basename(here))
        if os.path.basename(here) == "commands":
            names.update(os.path.splitext(name)[0] for name in files)
    return names


def arm_parts(run_dir, arms, case):
    """The prompts each arm gets: the plain one where the case's slash command does not exist."""
    command = command_name(case["parts"][0]) if case["entry"] == "user" else None
    having = [arm for arm in ARMS if command in arm_commands(run_dir, arm)]
    if command and not having and arms["kind"] in ("plugin", "skill") and not arms["baseline_has_subject"]:
        raise Failure("%s: neither arm has /%s" % (case["dir"], command))
    parts = {arm: case["parts"] for arm in ARMS}
    if len(having) == 1:
        [lacking] = set(ARMS) - set(having)
        if not case["plain_prompt"]:
            raise Failure("%s: the %s has no /%s, so the case needs a plain-prompt.md: the same request in plain words"
                          % (case["dir"], lacking, command))
        parts[lacking] = [case["plain_prompt"]]
    return parts


def load_arms(run_dir):
    path = os.path.join(run_dir, "arms.json")
    if not os.path.isfile(path):
        raise Failure("%s has no arms.json: run arms first" % run_dir)
    with open(path) as fh:
        return json.load(fh)


def build_fixture(case, project_dir):
    script = os.path.join(case["dir"], "fixture.sh")
    folder = os.path.join(case["dir"], "fixture")
    if os.path.isfile(script) and os.path.isdir(folder):
        raise Failure("%s has both fixture.sh and fixture/" % case["dir"])
    if os.path.isfile(script):
        proc = subprocess.run(["bash", script, project_dir], capture_output=True, text=True)
        if proc.returncode != 0:
            raise Failure("fixture.sh failed: %s" % proc.stderr.strip())
    elif os.path.isdir(folder):
        shutil.copytree(folder, project_dir)
    else:
        os.makedirs(project_dir)


def install_target(arms, unit_name, case, root, project_dir):
    kind = arms["kind"]
    if kind == "plugin":
        return os.path.join(root, "plugins", arms["plugin_name"]), None
    if kind == "skill":
        return os.path.join(project_dir, ".claude", "skills", unit_name), ".claude/skills/%s/" % unit_name
    if kind == "claude-md":
        return os.path.join(project_dir, unit_name), unit_name
    if not case["place"]:
        raise Failure("the subject is a plain file, so the case names where it goes with a Place line")
    return os.path.join(project_dir, case["place"]), case["place"]


def subject_location(arms, subject, installed):
    if arms["kind"] in ("claude-md", "file") or subject["subject_in_unit"] == ".":
        return installed
    return os.path.join(installed, subject["subject_in_unit"])


def unit_names(arms):
    return sorted({subject["unit_name"] for subject in arms["subjects"]})


def install_stand_ins(case, root):
    local = os.path.join(root, ".local")
    shutil.copytree(os.path.join(case["dir"], "commands"), os.path.join(local, "lib"))
    for folder in ("bin", "libexec", "log"):
        os.makedirs(os.path.join(local, folder))
    launch = os.path.join(local, "libexec", "launch.py")
    shutil.copy2(LAUNCH, launch)
    for name in case["stand_ins"]:
        os.chmod(os.path.join(local, "lib", name), 0o755)
        path = os.path.join(local, "bin", name)
        with open(path, "w") as fh:
            fh.write("#!/bin/sh\nexec %s -I %s %s \"$@\"\n" % tuple(map(shlex.quote, (sys.executable, launch, name))))
        os.chmod(path, 0o755)
    return local


def make_sandbox(arms, case, arm, run_dir):
    tmp = os.path.realpath("/tmp")
    while True:
        root = os.path.join(tmp, "%s-%06x" % (case["project"], random.SystemRandom().getrandbits(24)))
        try:
            os.makedirs(root)
            break
        except FileExistsError:
            continue
    project_dir = os.path.join(root, case["project"])
    build_fixture(case, project_dir)
    local = install_stand_ins(case, root) if case["stand_ins"] else None
    installed = {}
    excluded = []
    targets = []
    for unit_name in unit_names(arms):
        source = os.path.join(run_dir, "arms", arm, unit_name)
        target, ignored = install_target(arms, unit_name, case, root, project_dir)
        targets.append(target)
        if ignored:
            excluded.append(ignored)
        if not os.path.exists(source):
            continue
        installed[unit_name] = target
        os.makedirs(os.path.dirname(target), exist_ok=True)
        if os.path.isdir(source):
            shutil.copytree(source, target)
        else:
            shutil.copy2(source, target)
    if os.path.exists(os.path.join(project_dir, ".git")):
        if excluded:
            listed = os.path.join(project_dir, git(project_dir, "rev-parse", "--git-path", "info/exclude").stdout.strip())
            os.makedirs(os.path.dirname(listed), exist_ok=True)
            with open(listed, "a") as fh:
                fh.write("".join("\n/%s\n" % path for path in excluded))
    else:
        git(project_dir, "init", "-q", "-b", "main", env=GIT_ENV)
        git(project_dir, "add", "-A", env=GIT_ENV)
        git(project_dir, "commit", "-q", "--allow-empty", "-m", "Initial commit", env=GIT_ENV)
    hidden = targets + ([local] if local else [])
    plugin = next(iter(installed.values()), None) if arms["kind"] == "plugin" else None
    return {"root": root, "project": project_dir, "installed": installed, "plugin": plugin,
            "local": local, "hidden": hidden, "before": workspace.snapshot(root, project_dir, hidden)}


def hits(regex, text, allowed):
    found = []
    for m in regex.finditer(text):
        word_start = m.start()
        word_end = m.end()
        while word_end < len(text) and (text[word_end].isalnum() or text[word_end] in "-_"):
            word_end += 1
        while word_start > 0 and (text[word_start - 1].isalnum() or text[word_start - 1] in "-_:"):
            word_start -= 1
        token = text[word_start:word_end]
        if any(piece in allowed for piece in token.split(":")):
            continue
        found.append(token)
    return found


def real_names(arms, run_dir):
    names = set(unit_names(arms))
    if arms.get("plugin_name"):
        names.add(arms["plugin_name"])
    for unit_name in unit_names(arms):
        for part in ENTRY_PARTS:
            folder = os.path.join(run_dir, "arms", "variant", unit_name, part)
            if os.path.isdir(folder):
                for entry in os.listdir(folder):
                    names.add(os.path.splitext(entry)[0])
    return names


def stand_in_hits(case, allowed):
    folder = os.path.join(case["dir"], "commands")
    found = []
    for here, dirs, files in os.walk(folder) if case["stand_ins"] else ():
        for name in files + dirs:
            rel = os.path.relpath(os.path.join(here, name), folder)
            found += [("path of command %s" % rel, token) for token in hits(BANNED_RE, name, allowed)]
        for name in files:
            with open(os.path.join(here, name), errors="replace") as fh:
                text = fh.read()
            rel = os.path.relpath(os.path.join(here, name), folder)
            if "\0" not in text:
                found += [("text of command %s" % rel, token) for token in hits(BANNED_RE, text, allowed)]
    return found


def bare_repo_hits(repo, label, allowed):
    found = []
    for branch in workspace.branches(repo):
        listed = git(repo["path"], "ls-tree", "-r", "-z", "--name-only", branch).stdout
        for path in filter(None, listed.split("\0")):
            where = "%s/%s" % (label, path)
            found += [("path %s" % where, token) for token in hits(BANNED_RE, path, allowed)]
            if path.endswith(TEXT_SUFFIXES):
                text = git(repo["path"], "show", "%s:%s" % (branch, path)).stdout
                found += [("text of %s" % where, token) for token in hits(BANNED_RE, text, allowed)]
    return found


def fixture_hits(root, project_dir, allowed):
    """Hits in the project, named by the path inside it, and in what the fixture builds beside it, named by
    the path from the folder that holds them all."""
    def name(path):
        return os.path.relpath(path, project_dir if path.startswith(project_dir + os.sep) else root)

    found = []
    repos = workspace.find_repos(root)
    bare = {repo["path"] for repo in repos if repo["bare"]}
    for here, dirs, files in os.walk(root):
        for entry in files + [d for d in dirs if d != ".git"]:
            path = os.path.join(here, entry)
            if path != project_dir:
                found += [("path %s" % name(path), token) for token in hits(BANNED_RE, entry, allowed)]
        dirs[:] = [d for d in dirs if d != ".git" and os.path.join(here, d) not in bare]
        for entry in files:
            if entry.endswith(TEXT_SUFFIXES):
                path = os.path.join(here, entry)
                with open(path, errors="replace") as fh:
                    found += [("text of %s" % name(path), token) for token in hits(BANNED_RE, fh.read(), allowed)]
    for repo in repos:
        if repo["bare"]:
            found += bare_repo_hits(repo, name(repo["path"]), allowed)
        of_repo = "" if repo["path"] == project_dir else " of %s" % name(repo["path"])
        log = git(repo["path"], "log", "--all", "--format=%B", check=False).stdout
        found += [("commit messages" + of_repo, token) for token in hits(BANNED_RE, log, allowed)]
        for branch in workspace.branches(repo):
            found += [("branch" + of_repo, token) for token in hits(BANNED_RE, branch, allowed)]
    return found


def cmd_check(run_dir, case_dir):
    arms = load_arms(run_dir)
    case = read_case(case_dir)
    arm_parts(run_dir, arms, case)
    allowed = real_names(arms, run_dir)
    stops = []
    reviews = []
    for where, text in [("project name", case["project"]), ("plugin name", arms.get("plugin_name") or ""),
                        *(("install folder", name) for name in unit_names(arms)), ("place", case["place"] or "")]:
        for token in hits(BANNED_RE, text, allowed):
            stops.append((where, token))
    if case["entry"] == "user":
        for token in hits(BANNED_RE, case["parts"][0], allowed):
            stops.append(("prompt", token))
        for token in hits(BANNED_RE, case["plain_prompt"] or "", allowed):
            stops.append(("plain prompt", token))
    reviews += stand_in_hits(case, allowed)
    with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
        tmp = os.path.realpath(tmp)
        project_dir = os.path.join(tmp, case["project"])
        build_fixture(case, project_dir)
        reviews += fixture_hits(tmp, project_dir, allowed)
    for where, token in stops:
        print("stop: %s: %s" % (where, token))
    for where, token in sorted(set(reviews)):
        print("review: %s: %s" % (where, token))
    if not stops and not reviews:
        print("clean")
    return 1 if stops else 0


def frontmatter(path):
    with open(path) as fh:
        text = fh.read()
    if not text.startswith("---\n"):
        return {}, text
    end = text.find("\n---", 4)
    if end == -1:
        return {}, text
    meta = {}
    for line in text[4:end].splitlines():
        if ":" in line:
            key, _, value = line.partition(":")
            meta[key.strip()] = value.strip()
    return meta, text[end + 4:].lstrip("\n")


def session_command(claude, arms, case, sandbox, prompt, model, run_dir, arm):
    cmd = [claude, "-p", prompt, "--output-format", "stream-json", "--verbose",
           "--setting-sources", "project", "--no-session-persistence", "--model", model,
           "--permission-mode", "bypassPermissions"]
    if case["entry"] == "caller":
        agent_file = os.path.join(run_dir, "arms", arm, unit_names(arms)[0], case["agent"])
        if not os.path.isfile(agent_file):
            raise Failure("the %s arm has no agent file %s" % (arm, case["agent"]))
        meta, body = frontmatter(agent_file)
        cmd += ["--system-prompt", body]
        if meta.get("tools"):
            cmd += ["--tools", ",".join(t.strip() for t in meta["tools"].split(","))]
    elif sandbox["plugin"]:
        cmd += ["--plugin-dir", sandbox["plugin"]]
    return cmd


def session_env(sandbox):
    if not sandbox["local"]:
        return None
    return dict(os.environ, PATH=os.path.join(sandbox["local"], "bin") + os.pathsep + os.environ.get("PATH", os.defpath))


def run_session(cmd, cwd, env, transcript, stderr_path, timeout):
    started = time.time()
    with open(transcript, "w") as out, open(stderr_path, "w") as err, open(os.devnull) as devnull:
        proc = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=devnull, stdout=out, stderr=err)
        try:
            code = proc.wait(timeout=timeout)
            status = "ok" if code == 0 else "crash"
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            status = "timeout"
    return status, time.time() - started


def parse_transcript(path):
    events = []
    with open(path, errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                events.append(json.loads(line))
            except ValueError:
                continue
    tools = []
    result = None
    for e in events:
        if e.get("type") == "assistant":
            for block in (e.get("message") or {}).get("content") or []:
                if isinstance(block, dict) and block.get("type") == "tool_use":
                    tools.append({"name": block.get("name"), "input": block.get("input") or {}})
        elif e.get("type") == "result":
            result = e
    return tools, result


def paths_read(tool, given, subject_path):
    if tool == "Bash":
        command = given.get("command")
        return ["Bash: " + command[:200]] if isinstance(command, str) and subject_path in command else []
    found = []
    for key in ("file_path", "path"):
        value = given.get(key)
        if isinstance(value, str) and value:
            real = os.path.realpath(value)
            if real == subject_path or real.startswith(subject_path + "/"):
                found.append(real)
    return found


def command_name(prompt):
    """The name in a prompt that starts with a slash command, without its plugin."""
    return prompt.split()[0][1:].split(":")[-1] if prompt.startswith("/") else None


def run_facts(arms, case, prompt, sandbox, sessions):
    paths = [subject_location(arms, s, sandbox["installed"][s["unit_name"]]) if s["unit_name"] in sandbox["installed"]
             else None for s in arms["subjects"]]
    tool_calls = 0
    turns = 0
    cost = 0.0
    invoked = [False] * len(paths)
    reads = [set() for _ in paths]
    statuses = []
    for session in sessions:
        tools, result = parse_transcript(session["transcript"])
        tool_calls += len(tools)
        status = session["status"]
        if status == "ok" and (result is None or result.get("is_error")):
            status = "crash"
        statuses.append(status)
        if result:
            turns += result.get("num_turns") or 0
            cost += result.get("total_cost_usd") or 0.0
        for tool in tools:
            name = tool["name"]
            given = tool["input"]
            for index, subject in enumerate(arms["subjects"]):
                if name == "Skill" and subject["skill_name"]:
                    skill = str(given.get("skill", ""))
                    if skill == subject["skill_name"] or skill.endswith(":" + subject["skill_name"]):
                        invoked[index] = True
                if paths[index]:
                    reads[index].update(paths_read(name, given, paths[index]))
    slash = case["entry"] == "user" and prompt.startswith("/")
    if "timeout" in statuses:
        status = "timeout"
    elif "crash" in statuses:
        status = "crash"
    else:
        status = "ok"
    several = len(paths) > 1
    loaded = [bool(path) and (invoked[index] or bool(reads[index]) or arms["kind"] == "claude-md"
                              or (slash and (not several or command_name(prompt) == subject["skill_name"])))
              for index, (subject, path) in enumerate(zip(arms["subjects"], paths))]
    facts = {
        "status": status, "seconds": round(max(s["seconds"] for s in sessions), 1),
        "turns": turns, "tool_calls": tool_calls, "cost_usd": round(cost, 4),
        "skill_invoked": any(invoked) if (arms["subjects"][0]["skill_name"] and not slash
                                          and case["entry"] == "user") else None,
        "subject_reads": sorted(set().union(*reads)), "subject_loaded": any(loaded), "sandbox": sandbox["root"],
    }
    if several:
        facts["skills_loaded"] = [s["skill_name"] for s, was_loaded in zip(arms["subjects"], loaded) if was_loaded]
    return facts


def write_output(sessions, path):
    chunks = []
    for index, session in enumerate(sessions, 1):
        _tools, result = parse_transcript(session["transcript"])
        text = result.get("result") if result and isinstance(result.get("result"), str) else None
        if text is None:
            text = "(no result: %s)" % session["status"]
        chunks.append(("## Part %d\n\n%s" % (index, text)) if len(sessions) > 1 else text)
    with open(path, "w") as fh:
        fh.write("\n\n".join(chunks).rstrip() + "\n")


def write_changes(sandbox, path):
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(workspace.changes(sandbox["root"], sandbox["project"], sandbox["hidden"], sandbox["before"]))


def write_calls(sandbox, path):
    folder = os.path.join(sandbox["local"], "log")
    calls = []
    for name in sorted(os.listdir(folder)):
        if name.endswith(".json"):
            with open(os.path.join(folder, name)) as fh:
                calls.append(json.load(fh))
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(calls, fh, indent=2, ensure_ascii=False)


def cmd_run(run_dir, case_dir, runs, model, timeout, jobs, claude):
    arms = load_arms(run_dir)
    case = read_case(case_dir)
    if case["entry"] == "caller" and not arms["baseline_has_unit"]:
        raise Failure("a Caller case needs a baseline with the subject's unit: pass base=<ref>")
    parts = arm_parts(run_dir, arms, case)
    case_out = os.path.join(run_dir, case["name"])
    if os.path.exists(case_out):
        shutil.rmtree(case_out)
    plan = []
    for arm in ARMS:
        for n in range(1, runs + 1):
            label = "%s-%d" % (arm, n)
            out = os.path.join(case_out, label)
            os.makedirs(out)
            sandbox = make_sandbox(arms, case, arm, run_dir)
            prompts = []
            for part in parts[arm]:
                text = part.replace("<project>", sandbox["project"])
                if sandbox["plugin"]:
                    text = text.replace("<plugin>", sandbox["plugin"])
                elif "<plugin>" in text:
                    raise Failure("the prompt names <plugin>, but the %s arm installs no plugin" % arm)
                prompts.append(text)
            plan.append({"arm": arm, "n": n, "label": label, "out": out, "sandbox": sandbox,
                         "prompts": prompts})
    claude = shutil.which(claude) or claude
    jobs_list = []
    for item in plan:
        for index, prompt in enumerate(item["prompts"], 1):
            cmd = session_command(claude, arms, case, item["sandbox"], prompt, model, run_dir, item["arm"])
            jobs_list.append((item, index, cmd))
    results = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        futures = {}
        for item, index, cmd in jobs_list:
            transcript = os.path.join(item["out"], "transcript-%d.jsonl" % index)
            stderr_path = os.path.join(item["out"], "stderr-%d.txt" % index)
            future = pool.submit(run_session, cmd, item["sandbox"]["project"], session_env(item["sandbox"]),
                                 transcript, stderr_path, timeout)
            futures[future] = (item["label"], index, transcript)
        for future in concurrent.futures.as_completed(futures):
            label, index, transcript = futures[future]
            status, seconds = future.result()
            results.setdefault(label, []).append({"index": index, "status": status, "seconds": seconds,
                                                  "transcript": transcript})
    rows = []
    for item in plan:
        sessions = sorted(results[item["label"]], key=lambda s: s["index"])
        write_output(sessions, os.path.join(item["out"], "output.md"))
        write_changes(item["sandbox"], os.path.join(item["out"], "changes.diff"))
        if item["sandbox"]["local"]:
            write_calls(item["sandbox"], os.path.join(item["out"], "calls.json"))
        facts = run_facts(arms, case, item["prompts"][0], item["sandbox"], sessions)
        with open(os.path.join(item["out"], "facts.json"), "w") as fh:
            json.dump(facts, fh, indent=2)
        rows.append((item["label"], facts))
    print("| Run | Status | Seconds | Turns | Tool calls | Cost (USD) | Subject loaded |")
    print("|---|---|---|---|---|---|---|")
    for label, facts in rows:
        print("| %s | %s | %s | %s | %s | %s | %s |" % (
            label, facts["status"], facts["seconds"], facts["turns"], facts["tool_calls"],
            facts["cost_usd"], ", ".join(facts.get("skills_loaded", [])) or ("yes" if facts["subject_loaded"] else "no")))
    return 0


def cmd_pack(run_dir, case_dir):
    case = read_case(case_dir)
    case_out = os.path.join(run_dir, case["name"])
    labels = sorted(d for d in os.listdir(case_out) if re.match(r"^(baseline|variant)-\d+$", d)) \
        if os.path.isdir(case_out) else []
    if not labels:
        raise Failure("%s has no runs: run the case first" % case_out)
    order = list(labels)
    random.SystemRandom().shuffle(order)
    pack = os.path.join(case_out, "pack")
    if os.path.exists(pack):
        shutil.rmtree(pack)
    key = {}
    for index, run in enumerate(order):
        label = "project-%s" % chr(ord("a") + index) if index < 26 else "project-%d" % index
        dest = os.path.join(pack, label)
        os.makedirs(dest)
        for name in ("output.md", "changes.diff") + (("calls.json",) if case["stand_ins"] else ()):
            shutil.copy2(os.path.join(case_out, run, name), os.path.join(dest, name))
        key[label] = run
    with open(os.path.join(case_out, "pack-key.json"), "w") as fh:
        json.dump(key, fh, indent=2)
    print(pack)
    for label in sorted(key):
        print(label)
    return 0


def main(argv):
    parser = argparse.ArgumentParser(description=USAGE, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command")
    p = sub.add_parser("arms")
    p.add_argument("subject", nargs="+")
    p.add_argument("base")
    p.add_argument("run_dir")
    p = sub.add_parser("check")
    p.add_argument("run_dir")
    p.add_argument("case_dir")
    p = sub.add_parser("run")
    p.add_argument("run_dir")
    p.add_argument("case_dir")
    p.add_argument("--runs", type=int, default=3)
    p.add_argument("--model", default="opus")
    p.add_argument("--timeout", type=int, default=1200)
    p.add_argument("--jobs", type=int, default=12)
    p.add_argument("--claude", default="claude")
    p = sub.add_parser("pack")
    p.add_argument("run_dir")
    p.add_argument("case_dir")
    args = parser.parse_args(argv)
    try:
        if args.command == "arms":
            os.makedirs(args.run_dir, exist_ok=True)
            print(json.dumps(cmd_arms(args.subject, args.base, os.path.realpath(args.run_dir)), indent=2))
            return 0
        if args.command == "check":
            return cmd_check(os.path.realpath(args.run_dir), args.case_dir)
        if args.command == "run":
            if args.runs < 1 or args.timeout < 1 or args.jobs < 1:
                raise Failure("runs, timeout and jobs are at least 1")
            return cmd_run(os.path.realpath(args.run_dir), args.case_dir, args.runs, args.model,
                           args.timeout, args.jobs, args.claude)
        if args.command == "pack":
            return cmd_pack(os.path.realpath(args.run_dir), args.case_dir)
        parser.print_help()
        return 2
    except Failure as exc:
        print("error: %s" % exc, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
