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
    """Each repo under `root` by its main checkout. One that the repo around it ignores, such as a
    downloaded dependency, is left out."""
    repos = []
    for here, dirs, files in os.walk(root):
        bare = is_bare(here)
        if here in hidden:
            dirs[:] = []
        elif bare or ".git" in dirs or ".git" in files:
            dirs[:] = [] if bare else sorted(d for d in dirs if d != ".git")
            if here != root and ask(os.path.dirname(here), "check-ignore", here) is not None:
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
    state = {"commits": set(), "repos": {}}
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
    in the project, it is the plain diff, with no heading."""
    repos = find_repos(root, hidden)
    everywhere = every_checkout(repos)
    repos.sort(key=lambda repo: (project not in {c["path"] for c in checkouts(repo)}, repo["path"]))
    sections = [section for repo in repos
                for section in repo_sections(root, repo, hidden, everywhere, before)]
    if len(sections) == 1 and sections[0]["path"] == project and not sections[0]["news"] \
            and not sections[0]["commits"]:
        return sections[0]["diff"]
    return "\n".join(render(section) for section in sections)


def repo_sections(root, repo, hidden, everywhere, before):
    was = before["repos"].get(repo["common"], {"branches": {}, "checkouts": {}})
    known = [sha for sha in sorted(before["commits"]) if ask(repo["path"], "cat-file", "-e", sha + "^{commit}") is not None]
    places = checkouts(repo)
    checked_out = {place["branch"] for place in places}
    installed = set().union(*(inside(place["path"], hidden) for place in places))
    places += [{"path": None, "branch": name, "tip": sha} for name, sha in sorted(branches(repo).items())
               if name not in checked_out and was["branches"].get(name) != sha]
    sections = []
    for place in places:
        path, branch, tip = place["path"], place["branch"], place["tip"]
        started = was["checkouts"].get(path)
        base = was["branches"].get(branch) or (tip and known and ask(repo["path"], "merge-base", tip, *known)) or None
        start = started["tree"] if started and started["tip"] == base else base or EMPTY_TREE
        nested = inside(path, everywhere) if path else set()
        skipped = exclude(installed | nested)
        if path:
            git(path, "add", "-A", "-N", *exclude(nested), env=GIT_ENV, check=False)
        diff = git(path or repo["path"], "diff", start, *([] if path else [tip]), *skipped, check=False).stdout
        log = ask(repo["path"], "log", "--reverse", "--format=%h %B%x00", tip, "--not", *known) if tip else ""
        news = repo["common"] not in before["repos"] or (branch and branch not in was["branches"]) or \
            (path and (not started or started["branch"] != branch))
        if not (diff or log or news):
            continue
        sections.append({
            "path": path, "tip": tip, "news": bool(news), "diff": diff,
            "commits": [message.strip() for message in (log or "").split("\0") if message.strip()],
            "heading": heading(root, repo, place, was, repo["common"] not in before["repos"]),
            "committed": not path or not git(path, "diff", tip or start, *skipped, check=False).stdout,
        })
    return [dict(section, inside=holder(repo, section, sections)) for section in sections]


def holder(repo, section, sections):
    """The heading of another section that shows all of this one's work, such as the branch it was merged into."""
    if not section["commits"] or not section["committed"]:
        return None
    for other in sections:
        if other is section or not other["tip"] or \
                (other["tip"] == section["tip"] and sections.index(other) > sections.index(section)):
            continue
        if ask(repo["path"], "merge-base", "--is-ancestor", section["tip"], other["tip"]) is not None:
            return other["heading"]
    return None


def heading(root, repo, place, was, new_repo):
    def name(path):
        return os.path.relpath(path, root) if (path + os.sep).startswith(root + os.sep) else path

    branch = "branch %s" % place["branch"] if place["branch"] else "detached HEAD"
    if place["branch"] and place["branch"] not in was["branches"] and not new_repo:
        branch += " (new)"
    parts = [name(repo["path"]) + (" (new repo)" if new_repo else ""), branch]
    if place["path"] and place["path"] != repo["path"]:
        parts.append("worktree %s" % name(place["path"]))
    return ", ".join(parts)


def render(section):
    lines = ["=== %s ===" % section["heading"]]
    if section["inside"]:
        return "\n".join(lines + ["All of its work is under: %s" % section["inside"], ""])
    for message in section["commits"]:
        lines.append("Commit " + message.replace("\n", "\n    "))
    return "\n".join(lines) + "\n\n" + (section["diff"] or "(no changes to files)\n")
