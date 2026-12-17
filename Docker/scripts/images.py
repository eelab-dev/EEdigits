"""Shared checks for Docker builds, tests and publication."""
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
REPO = "danchitnis/eedigits"
ARCHES = ("amd64", "arm64")
REVISION = "org.opencontainers.image.revision"
INPUTS = "dev.eelab.eedigits.inputs"


def docker(*args, timeout=30, capture=True):
    try:
        return subprocess.run(["docker", *args], check=True, timeout=timeout,
                              stdout=subprocess.PIPE if capture else None,
                              text=True).stdout
    except subprocess.TimeoutExpired:
        sys.exit(f"Docker timed out during {args[0]} after {timeout}s. Check the daemon or registry.")
    except (OSError, subprocess.CalledProcessError) as exc:
        sys.exit(f"Docker failed: {exc}")


def check_daemon():
    docker("version", "--format", "{{.Server.Version}}", timeout=15)


def revision():
    if (ROOT / ".git").exists():
        return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    return os.environ.get("SOURCE_REVISION", "unknown")


def fingerprint():
    digest = hashlib.sha256()
    for line in (ROOT / ".dockerignore").read_text().splitlines():
        if line.startswith("!") and not line.endswith("/"):
            path = ROOT / line[1:]
            digest.update(line.encode() + b"\0" + hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def native_arch():
    arch = platform.machine()
    if arch in ("arm64", "aarch64"):
        return "arm64"
    if arch in ("amd64", "x86_64"):
        return "amd64"
    sys.exit(f"Unsupported architecture: {arch}")


def verify_image(tag, arch):
    image = json.loads(docker("image", "inspect", tag))[0]
    if (image["Os"], image["Architecture"]) != ("linux", arch):
        sys.exit(f"Wrong platform for {tag}")
    labels = image["Config"].get("Labels") or {}
    if labels.get(INPUTS) != fingerprint() or labels.get(REVISION) != revision():
        sys.exit(f"Stale or unverified {tag}. Rebuild from this checkout.")
    return image["Id"]


def local_image(arch):
    if arch not in ARCHES:
        sys.exit(f"Expected amd64 or arm64, got {arch}")
    return verify_image(f"{REPO}:{arch}", arch)


if __name__ == "__main__":
    option = sys.argv[1] if len(sys.argv) > 1 else None
    if option == "--revision":
        print(revision())
    elif option == "--test":
        if len(sys.argv) > 3:
            sys.exit("Expected at most one test architecture")
        check_daemon()
        print(local_image(sys.argv[2] if len(sys.argv) == 3 else native_arch()))
    elif option == "--inputs":
        print(fingerprint())
    else:
        check_daemon()
        if option != "--health":
            print(local_image(option or native_arch()))
