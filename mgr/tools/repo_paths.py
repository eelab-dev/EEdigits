"""Repository-relative path helpers shared by the MGR tools.

Manifests store paths relative to the repository root, so a campaign can be
copied or cloned anywhere and still be audited.  Older manifests that hold an
absolute path (for example /workspaces/digital-tools/mgr/... or /w/mgr/...)
are mapped back into the current checkout.
"""
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
_ANCHORS = ("mgr", "examples", "extended")


def to_repo(path):
    """Return `path` relative to the repository root (POSIX style) if it is inside it."""
    p = Path(path).resolve()
    try:
        return p.relative_to(REPO_ROOT).as_posix()
    except ValueError:
        return str(p)


def from_repo(text):
    """Resolve a manifest path to a file in this checkout."""
    p = Path(text)
    if not p.is_absolute():
        return (REPO_ROOT / p).resolve()
    if p.exists():
        return p
    for i, part in enumerate(p.parts):
        if part in _ANCHORS:
            return (REPO_ROOT / Path(*p.parts[i:])).resolve()
    return p
