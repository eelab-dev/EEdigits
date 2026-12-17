"""Validate architecture images and assemble a verified Docker Hub release."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile

from images import ARCHES, REPO, check_daemon, docker, local_image, revision, verify_image

TOOLS = ("alpine", "iverilog", "yosys", "z3", "bitwuzla", "cvc5", "yices2", "sby", "verible")


def versions(image, arch):
    # Read recorded versions without running foreign-architecture binaries.
    container = docker("create", "--pull=never", "--platform", f"linux/{arch}", image).strip()
    try:
        with tempfile.TemporaryDirectory() as folder:
            docker("cp", f"{container}:/usr/local/share/eedigits/.", folder)
            result = {}
            for name in TOOLS:
                path = Path(folder) / name
                if path.is_symlink() or not path.is_file() or not path.read_text().strip():
                    sys.exit(f"Invalid {name} metadata in {image}")
                result[name] = path.read_text().strip()
            return result
    finally:
        docker("rm", container)


def manifest(tag):
    raw = docker("buildx", "imagetools", "inspect", "--raw", f"{REPO}:{tag}", timeout=90)
    digest = "sha256:" + hashlib.sha256(raw.encode()).hexdigest()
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


def remote_image(arch):
    index, platforms = manifest(arch)
    if set(platforms) != {arch}:
        sys.exit(f"Wrong platform(s) for remote {arch}: {platforms}")
    ref = f"{REPO}@{platforms[arch]}"
    docker("pull", "--platform", f"linux/{arch}", ref, timeout=600)
    image = verify_image(ref, arch)
    return index, platforms[arch], image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--amd64", action="store_true")
    parser.add_argument("--arm64", action="store_true")
    parser.add_argument("--no-merge", action="store_true", help="Only push the selected architecture tags")
    parser.add_argument("--check-only", action="store_true", help="Validate local images without publishing")
    parser.add_argument("--tag", default=os.environ.get("IMAGE_TAG", "latest"))
    args = parser.parse_args()
    selected = [a for a in ARCHES if getattr(args, a)]
    if not selected:
        parser.error("Specify --amd64 and/or --arm64")
    if args.tag in ARCHES or not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]{0,127}", args.tag):
        parser.error("Invalid or reserved release tag")
    if not args.check_only and not re.fullmatch(r"[0-9a-f]{40}", revision()):
        parser.error("A Git checkout or SOURCE_REVISION containing the full commit ID is required")
    check_daemon()
    merging = not (args.check_only or args.no_merge)
    indexes, children, images, metadata = {}, {}, {}, {}
    for arch in ARCHES:
        if arch in selected:
            images[arch] = local_image(arch)
        elif merging:
            indexes[arch], children[arch], images[arch] = remote_image(arch)
        else:
            continue
        metadata[arch] = versions(images[arch], arch)
        print(f"Verified {arch} image {images[arch]}", flush=True)
    if len(metadata) == 2:
        mismatch = [key for key in TOOLS if metadata["amd64"][key] != metadata["arm64"][key]]
        if mismatch:
            sys.exit("Rebuild both architectures. Versions differ: " + ", ".join(mismatch))
    if args.check_only:
        return
    for arch in selected:
        if local_image(arch) != images[arch]:
            sys.exit(f"{arch} changed during validation")
        docker("push", f"{REPO}:{arch}", timeout=1800, capture=False)
        if merging:
            indexes[arch], children[arch], uploaded = remote_image(arch)
            if images[arch] not in (indexes[arch], children[arch], uploaded):
                # Classic Docker stores the configuration digest as its image ID.
                child = docker("buildx", "imagetools", "inspect", "--raw",
                               f"{REPO}@{children[arch]}", timeout=90)
                if json.loads(child)["config"]["digest"] != images[arch]:
                    sys.exit(f"Published {arch} differs from the validated image")
            if versions(uploaded, arch) != metadata[arch]:
                sys.exit(f"Published {arch} metadata changed")
    if merging:
        # Reference exactly the inspected indexes, even if a tag moves mid-release.
        docker("buildx", "imagetools", "create", "-t", f"{REPO}:{args.tag}",
               *(f"{REPO}@{indexes[a]}" for a in ARCHES), timeout=300, capture=False)
        if manifest(args.tag)[1] != children:
            sys.exit("Published manifest differs from validated images")


if __name__ == "__main__":
    main()
