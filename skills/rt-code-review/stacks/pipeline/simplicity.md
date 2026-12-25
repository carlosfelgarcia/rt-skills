# Simplicity: pipeline

The pipeline forms of the rules in `rules/simplicity.md`.

- **Unneeded code**: a compatibility branch for a Python or DCC version outside the ranges in the stack settings, an `is None` guard on a value no caller leaves `None`.
- **Reinvention**: hand-written code for what the standard library provides at the Python version in the stack settings, such as `pathlib`, `itertools`, `collections`, `contextlib` or `shutil`, or for what a package in `requires` provides in its released source (`stack.md` says where). Name the call in `Checked`.
- **Tangled flow**: nested `if` that an early `return` or `continue` flattens; a found-flag and `break` that `any()` or `next()` replaces.
- **Extra state**: an attribute that others determine; a class that only carries arguments from `__init__` to one method, where a function works.
- **Speculative Generality**: a base class with one subclass, a registry with one entry, a `**kwargs` or config key that nothing sets.
- **Middle Man**: a wrapper that only forwards to a ShotGrid, farm or host call.

**Keep**, as reasons that often hold: a DCC import inside a function or behind `except ImportError`, because the module exists only in its host; a retry, wait or ordering around a host, ShotGrid or farm call; a name that a menu, hook, shelf or `package.py` calls by string.
