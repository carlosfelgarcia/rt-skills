"""Every git repo of a run's sandbox: its state before the run, and what the run changed in it."""
import os
import subprocess
import tempfile

GIT_ENV = {
    "GIT_AUTHOR_NAME": "Project Dev", "GIT_AUTHOR_EMAIL": "dev@project.example",
    "GIT_COMMITTER_NAME": "Project Dev", "GIT_COMMITTER_EMAIL": "dev@project.example",
    "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
}
EMPTY_TREE = "4b825dc642cb6eb9a060e54bf8d69288fbee4904"


class Failure(Exception):
    pass


def git(cwd, *args, env=None, check=True):
    full_env = dict(os.environ)
    if env:
        full_env.update(env)
    proc = subprocess.run(["git", "-C", cwd, "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"]
                          + list(args), capture_output=True, text=True, errors="replace", env=full_env)
    if check and proc.returncode != 0:
        raise Failure("git %s: %s" % (" ".join(args), proc.stderr.strip()))
    return proc


def ask(cwd, *args):
    """What git prints, or None when it fails."""
    proc = git(cwd, *args, env=GIT_ENV, check=False)
    return proc.stdout.strip() if proc.returncode == 0 else None


def is_bare(folder):
    return os.path.isfile(os.path.join(folder, "HEAD")) and \
        all(os.path.isdir(os.path.join(folder, name)) for name in ("objects", "refs"))


def find_repos(root, hidden=()):
    """Each repo under `root` by its main checkout. A dependency is left out: a repo that the one around it
    ignores and that came from outside `root`."""
    repos = []
    for here, dirs, files in os.walk(root):
        bare = is_bare(here)
        if here in hidden:
            dirs[:] = []
        elif bare or ".git" in dirs or ".git" in files:
            dirs[:] = [] if bare else sorted(d for d in dirs if d != ".git")
            if here != root and is_dependency(here, root):
                dirs[:] = []
            elif bare:
                repos.append({"path": here, "common": here, "bare": True})
            else:
                where = ask(here, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-dir",
                            "--git-common-dir")
                top, git_dir, common = where.splitlines() if where else (None, None, None)
                if top == here and git_dir == common:
                    repos.append({"path": here, "common": common, "bare": False})
    return repos


def is_dependency(path, root):
    if ask(os.path.dirname(path), "check-ignore", path) is None:
        return False
    remotes = ask(path, "config", "--get-regexp", r"^remote\..*\.url$") or ""
    return any(not line.split(" ", 1)[1].startswith(root + os.sep) for line in remotes.splitlines())


def branches(repo):
    listed = ask(repo["path"], "for-each-ref", "--format=%(objectname) %(refname)", "refs/heads") or ""
    return {ref[len("refs/heads/"):]: sha for sha, ref in (line.split(" ", 1) for line in listed.splitlines())}


def checkouts(repo):
    """The main checkout and every worktree, wherever it is, as {path, branch, tip}. `branch` is None on
    a detached HEAD, and `tip` before the first commit."""
    found = []
    for index, block in enumerate((ask(repo["path"], "worktree", "list", "--porcelain") or "").split("\n\n")):
        fields = dict((line.split(" ", 1) + [""])[:2] for line in block.splitlines())
        path = repo["path"] if index == 0 else fields.get("worktree", "")
        if "bare" in fields or not os.path.isdir(path):
            continue
        branch = fields.get("branch")
        found.append({"path": path, "branch": branch[len("refs/heads/"):] if branch else None,
                      "tip": fields.get("HEAD", "").strip("0") and fields["HEAD"] or None})
    return found


def exclude(paths):
    return ["--"] + [":(top,exclude,literal)" + path for path in sorted(paths)] if paths else []


def inside(folder, paths):
    return {os.path.relpath(path, folder) for path in paths if path.startswith(folder + os.sep)}


def files_tree(path, tip, nested):
    """A tree of the files as they are now, uncommitted ones too. The checkout's own index is not touched."""
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(GIT_ENV, GIT_INDEX_FILE=os.path.join(tmp, "index"))
        if tip:
            git(path, "read-tree", tip, env=env)
        git(path, "add", "-A", *exclude(nested), env=env, check=False)
        return git(path, "write-tree", env=env).stdout.strip()


def every_checkout(repos):
    """The paths of all checkouts, but for submodules, whose moves are changes to the repo around them."""
    return {checkout["path"] for repo in repos if repo["common"] in (repo["path"], os.path.join(repo["path"], ".git"))
            for checkout in checkouts(repo)}


def snapshot(root, project, hidden):
    """The state that `changes` compares with. The project starts at its head commit, and every other
    checkout as its files are now. `hidden` holds the paths that the runner put in the sandbox."""
    repos = find_repos(root, hidden)
    everywhere = every_checkout(repos)
    state = {"commits": set(), "repos": {}, "project_tip": ask(project, "rev-parse", "HEAD")}
    for repo in repos:
        trees = {}
        for checkout in checkouts(repo):
            path, tip = checkout["path"], checkout["tip"]
            tree = tip or EMPTY_TREE
            if path != project:
                tree = files_tree(path, tip, inside(path, everywhere))
            trees[path] = dict(checkout, tree=tree)
        heads = branches(repo)
        state["repos"][repo["common"]] = {"branches": heads, "checkouts": trees}
        state["commits"].update(heads.values(), (c["tip"] for c in trees.values() if c["tip"]))
    return state


def changes(root, project, hidden, before):
    """Everything the run changed, one section per branch it worked on. When that is only uncommitted work
    in the project, it is the plain diff, with no heading. It adds new files to each checkout's index, as
    `git add -N` does."""
    repos = find_repos(root, hidden)
    everywhere = every_checkout(repos)
    repos.sort(key=lambda repo: (project not in {c["path"] for c in checkouts(repo)}, repo["path"]))
    installed = inside(project, hidden)
    sections = [section for repo in repos
                for section in repo_sections(root, repo, hidden, installed, everywhere, before)]
    if len(sections) == 1 and sections[0]["path"] == project and not sections[0]["moved"] \
            and not sections[0]["commits"]:
        return sections[0]["diff"]
    return "\n".join(render(section) for section in sections)


def is_ancestor(repo, older, newer):
    return ask(repo["path"], "merge-base", "--is-ancestor", older, newer) is not None


def repo_sections(root, repo, hidden, installed, everywhere, before):
    new_repo = repo["common"] not in before["repos"]
    was = before["repos"].get(repo["common"], {"branches": {}, "checkouts": {}})
    known = [sha for sha in sorted(before["commits"])
             if ask(repo["path"], "cat-file", "-e", sha + "^{commit}") is not None]
    if before["project_tip"] not in known:
        installed = set()
    places = checkouts(repo)
    checked_out = {place["branch"] for place in places}
    places += [{"path": None, "branch": name, "tip": sha} for name, sha in sorted(branches(repo).items())
               if name not in checked_out and was["branches"].get(name) != sha]
    for place in places:
        place["new_branch"] = bool(place["branch"]) and place["branch"] not in was["branches"]
    sections = []
    for place in places:
        path, tip = place["path"], place["tip"]
        started = was["checkouts"].get(path)
        seen = known + (tips_below(repo, place, places) if place["new_branch"] else [])
        start = start_tree(repo, started, base_commit(repo, was["branches"].get(place["branch"]), tip, seen))
        nested = inside(path, everywhere) if path else set()
        skipped = exclude(nested | installed | (inside(path, hidden) if path else set()))
        if path:
            git(path, "add", "-A", "-N", *exclude(nested), env=GIT_ENV, check=False)
        diff = git(path or repo["path"], "diff", start, *([] if path else [tip]), *skipped, check=False).stdout
        log = ask(repo["path"], "log", "--reverse", "--format=%h %B%x00", tip, "--not", *seen) if tip else ""
        moved = new_repo or place["new_branch"] or \
            bool(path) and (not started or started["branch"] != place["branch"])
        if diff or log or moved:
            sections.append(dict(
                place, diff=diff, moved=moved, heading=heading(root, repo, place, new_repo),
                commits=[message.strip() for message in (log or "").split("\0") if message.strip()],
                committed=not path or not git(path, "diff", tip or start, *skipped, check=False).stdout))
    return [dict(section, shown_under=holder(repo, section, sections)) for section in sections]


def tips_below(repo, place, places):
    """The tips that a new branch was built on top of, whose work their own sections show."""
    return [other["tip"] for other in places if place["tip"] and other["tip"] not in (None, place["tip"])
            and is_ancestor(repo, other["tip"], place["tip"])]


def base_commit(repo, old_tip, tip, seen):
    """The commit a branch's work starts from: its old tip, or where it left the commits already seen when it
    is new or was rebased onto another branch."""
    fork = ask(repo["path"], "merge-base", tip, *seen) if tip and seen else None
    if old_tip and (not fork or is_ancestor(repo, old_tip, tip) or is_ancestor(repo, fork, old_tip)):
        return old_tip
    return fork


def start_tree(repo, started, base):
    """The tree of `base` with the uncommitted files that its checkout held at the start."""
    if not started or started["tip"] == base:
        return started["tree"] if started else base or EMPTY_TREE
    planted = (ask(repo["path"], "diff-tree", "-r", "-z", "--no-renames", started["tip"] or EMPTY_TREE,
                   started["tree"]) or "").split("\0")
    if len(planted) < 2:
        return base or EMPTY_TREE
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(GIT_ENV, GIT_INDEX_FILE=os.path.join(tmp, "index"))
        git(started["path"], "read-tree", base or EMPTY_TREE, env=env)
        for fields, name in zip(planted[::2], planted[1::2]):
            _old_mode, mode, _old_sha, sha, status = fields.split()
            change = ["--force-remove", name] if status == "D" else ["--add", "--cacheinfo", mode, sha, name]
            git(started["path"], "update-index", *change, env=env)
        return git(started["path"], "write-tree", env=env).stdout.strip()


def holder(repo, section, sections):
    """The heading of another section that shows all of this one's work, such as the branch it was merged into."""
    if not section["commits"] or not section["committed"]:
        return None
    index = sections.index(section)
    for other_index, other in enumerate(sections):
        same = other["tip"] == section["tip"] and other_index < index
        above = other["tip"] not in (None, section["tip"]) and not other["new_branch"] \
            and is_ancestor(repo, section["tip"], other["tip"])
        if same or above:
            return other["heading"]
    return None


def heading(root, repo, place, new_repo):
    def name(path):
        return os.path.relpath(path, root) if (path + os.sep).startswith(root + os.sep) else path

    branch = "branch %s" % place["branch"] if place["branch"] else "detached HEAD"
    if place["new_branch"] and not new_repo:
        branch += " (new)"
    parts = [name(repo["path"]) + (" (new repo)" if new_repo else ""), branch]
    if place["path"] and place["path"] != repo["path"]:
        parts.append("worktree %s" % name(place["path"]))
    return ", ".join(parts)


def render(section):
    lines = ["=== %s ===" % section["heading"]]
    if section["shown_under"]:
        return "\n".join(lines + ["All of its work is under: %s" % section["shown_under"], ""])
    for message in section["commits"]:
        lines.append("Commit " + message.replace("\n", "\n    "))
    return "\n".join(lines) + "\n\n" + (section["diff"] or "(no changes to files)\n")
