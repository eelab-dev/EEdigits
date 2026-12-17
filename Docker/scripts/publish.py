"""Push local architecture tags, then combine available registry images."""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys

from images import ARCHES, REPO, check_daemon, docker


def available_arches():
    tags = docker("image", "ls", "--format", "{{.Tag}}", REPO).splitlines()
    return [arch for arch in ARCHES if arch in tags]


def manifest(tag):
    try:
        result = subprocess.run(
            ["docker", "buildx", "imagetools", "inspect", "--raw", f"{REPO}:{tag}"],
            capture_output=True, timeout=90)
    except (OSError, subprocess.TimeoutExpired) as exc:
        sys.exit(f"Registry lookup failed: {exc}")
    if result.returncode:
        error = result.stderr.decode(errors="replace").strip()
        if "manifest unknown" in error.lower() or "not found" in error.lower():
            return None, {}
        sys.exit(f"Registry lookup failed for {tag}: {error}")
    raw = result.stdout
    digest = "sha256:" + hashlib.sha256(raw).hexdigest()
    data = json.loads(raw)
    if "manifests" not in data:
        return digest, {tag: digest}
    platforms = {}
    for entry in data["manifests"]:
        if entry.get("annotations", {}).get("vnd.docker.reference.type") == "attestation-manifest":
            continue
        platform = entry["platform"]
        arch = platform["architecture"]
        if platform["os"] != "linux" or arch not in ARCHES or arch in platforms:
            sys.exit(f"Unexpected platform in {tag}: {platform}")
        platforms[arch] = entry["digest"]
    return digest, platforms


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--amd64", action="store_true")
    parser.add_argument("--arm64", action="store_true")
    parser.add_argument("--no-merge", action="store_true", help="Only push the selected architecture tags")
    parser.add_argument("--check-only", action="store_true", help="Validate local images without publishing")
    parser.add_argument("--tag", default=os.environ.get("IMAGE_TAG", "latest"))
    args = parser.parse_args()
    selected = [a for a in ARCHES if getattr(args, a)]
    if args.tag in ARCHES or not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}", args.tag):
        parser.error("Invalid or reserved release tag")
    check_daemon()
    selected = selected or available_arches()
    if not selected:
        sys.exit(f"No local {REPO}:amd64 or {REPO}:arm64 images found")
    for arch in selected:
        tag = f"{REPO}:{arch}"
        if args.check_only:
            platform = docker("image", "inspect", "--format", "{{.Os}}/{{.Architecture}}", tag).strip()
            if platform != f"linux/{arch}":
                sys.exit(f"Unexpected platform for {tag}: {platform}")
            print(f"Found {tag} ({platform})")
        else:
            docker("push", tag, timeout=1800, capture=False)
    if args.check_only or args.no_merge:
        return

    indexes, children = {}, {}
    for arch in ARCHES:
        digest, platforms = manifest(arch)
        if not digest:
            print(f"Merge skipped. Waiting for {REPO}:{arch} in the registry.")
            return
        if set(platforms) != {arch}:
            sys.exit(f"Unexpected platforms for {REPO}:{arch}: {platforms}")
        indexes[arch] = digest
        children[arch] = platforms[arch]
    docker("buildx", "imagetools", "create", "-t", f"{REPO}:{args.tag}",
           *(f"{REPO}@{indexes[a]}" for a in ARCHES), timeout=300, capture=False)
    if manifest(args.tag)[1] != children:
        sys.exit("Published manifest differs from the selected images")


if __name__ == "__main__":
    main()
