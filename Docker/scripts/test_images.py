"""Offline release regression tests. All Docker operations are simulated."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import images
import publish


class ImageTests(unittest.TestCase):
    def test_stalled_daemon(self):
        with patch("subprocess.run", side_effect=subprocess.TimeoutExpired("docker", 15)):
            with self.assertRaisesRegex(SystemExit, "timed out"):
                images.check_daemon()

    def test_reject_wrong_platform_and_old_inputs(self):
        image = {"Id": "test", "Architecture": "amd64", "Os": "linux",
                 "Config": {"Labels": {images.REVISION: images.revision(),
                                       images.INPUTS: images.fingerprint()}}}
        with patch("images.docker", side_effect=lambda *a: json.dumps([image])):
            self.assertEqual(images.local_image("amd64"), "test")
            with self.assertRaisesRegex(SystemExit, "Wrong platform"):
                images.local_image("arm64")
            for key in (images.REVISION, images.INPUTS):
                with patch.dict(image["Config"]["Labels"], {key: "old"}):
                    with self.assertRaisesRegex(SystemExit, "Stale"):
                        images.local_image("amd64")

    def test_manifest_discards_attestations(self):
        raw = json.dumps({"manifests": [
            {"platform": {"os": "linux", "architecture": "amd64"}, "digest": "child"},
            {"platform": {"os": "unknown", "architecture": "unknown"},
             "annotations": {"vnd.docker.reference.type": "attestation-manifest"}},
        ]})
        with patch("publish.docker", return_value=raw):
            self.assertEqual(publish.manifest("amd64")[1], {"amd64": "child"})

    def test_scripts(self):
        with tempfile.TemporaryDirectory() as tmp:
            binary = Path(tmp) / "docker"
            binary.write_text("""#!/bin/sh
echo "$@" >> "$LOG"
case "$1" in
  version) exit 0 ;;
  buildx) exit 23 ;;
  *) exit 1 ;;
esac
""")
            binary.chmod(0o755)
            log = Path(tmp) / "calls"
            env = dict(os.environ, PATH=tmp + ":" + os.environ["PATH"], LOG=str(log))
            env.pop("CVC5_TAG", None)
            for arch in images.ARCHES:
                for extra in ([], ["--no-cache"]):
                    with self.subTest(arch=arch, flags=extra):
                        run = subprocess.run(
                            ["bash", "Docker/build_docker.sh", "--" + arch, *extra],
                            env=env, cwd=images.ROOT)
                        self.assertEqual(run.returncode, 23)
                        args = log.read_text().splitlines()[-1].split()
                        self.assertIn("--pull", args)
                        self.assertEqual("--no-cache" in args, bool(extra))
                        self.assertIn("linux/" + arch, args)
            for test in ("test_docker_simulation", "test_formal_verification"):
                run = subprocess.run(["bash", f"Docker/{test}.sh"], env=env,
                                     capture_output=True, cwd=images.ROOT)
                self.assertNotEqual(run.returncode, 0)
            self.assertNotIn(":latest", log.read_text())
            self.assertNotIn("run ", log.read_text())


class PublishTests(unittest.TestCase):
    def setUp(self):
        for name in ("docker", "local_image", "remote_image", "versions",
                     "revision", "check_daemon", "manifest"):
            mock = patch.object(publish, name)
            setattr(self, name, mock.start())
            self.addCleanup(mock.stop)
        self.revision.return_value = "a" * 40
        self.versions.return_value = dict.fromkeys(publish.TOOLS, "current")
        self.local_image.side_effect = lambda arch: arch
        self.remote_image.side_effect = lambda arch: ("index-" + arch, "child-" + arch, arch)
        self.manifest.return_value = ("index", {a: "child-" + a for a in images.ARCHES})

    def invoke(self, *args):
        with patch.object(sys, "argv", ["publish", *args]):
            publish.main()

    def test_one_platform(self):
        self.invoke("--arm64", "--no-merge")
        self.docker.assert_called_once_with("push", images.REPO + ":arm64",
                                            timeout=1800, capture=False)

    def test_check_only(self):
        self.invoke("--amd64", "--check-only")
        self.docker.assert_not_called()

    def test_versions_must_match(self):
        for key in publish.TOOLS:
            current = self.versions.return_value
            self.versions.side_effect = [current, {**current, key: "old"}]
            with self.assertRaisesRegex(SystemExit, key):
                self.invoke("--arm64")
        self.docker.assert_not_called()

    def test_tag_changed_during_validation(self):
        self.local_image.side_effect = ["old", "new"]
        with self.assertRaisesRegex(SystemExit, "changed"):
            self.invoke("--arm64", "--no-merge")
        self.docker.assert_not_called()

    def test_failed_registry_check_stops_release(self):
        self.remote_image.side_effect = SystemExit("registry unavailable")
        with self.assertRaisesRegex(SystemExit, "registry unavailable"):
            self.invoke("--amd64")
        self.docker.assert_not_called()

    def test_wrong_merged_platforms(self):
        self.manifest.return_value = ("index", {"amd64": "child-amd64"})
        with self.assertRaisesRegex(SystemExit, "manifest differs"):
            self.invoke("--amd64", "--arm64")

    def test_merge_uses_checked_digests(self):
        self.invoke("--amd64")
        self.docker.assert_called_with("buildx", "imagetools", "create", "-t",
                                       images.REPO + ":latest", images.REPO + "@index-amd64",
                                       images.REPO + "@index-arm64", timeout=300, capture=False)


if __name__ == "__main__":
    unittest.main()
