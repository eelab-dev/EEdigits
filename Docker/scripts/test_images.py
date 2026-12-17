"""Offline release regression tests. All Docker operations are simulated."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import call, patch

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
        with patch("subprocess.run", return_value=subprocess.CompletedProcess([], 0, raw.encode())):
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
        for name in ("docker", "check_daemon", "manifest"):
            mock = patch.object(publish, name)
            setattr(self, name, mock.start())
            self.addCleanup(mock.stop)
        self.manifest.side_effect = [
            ("index-amd64", {"amd64": "child-amd64"}),
            ("index-arm64", {"arm64": "child-arm64"}),
            ("merged", {"amd64": "child-amd64", "arm64": "child-arm64"}),
        ]

    def invoke(self, *args):
        with patch.object(sys, "argv", ["publish", *args]):
            publish.main()

    def test_auto_detect_local_tags(self):
        for tags in (["amd64"], ["arm64"], ["amd64", "arm64"]):
            self.docker.reset_mock()
            self.docker.return_value = "\n".join(tags + ["latest", "next"])
            self.invoke("--no-merge")
            self.assertEqual(self.docker.call_args_list[1:], [
                call("push", images.REPO + ":" + arch, timeout=1800, capture=False)
                for arch in tags])
        self.manifest.assert_not_called()

    def test_explicit_push_needs_no_metadata(self):
        self.invoke("--arm64", "--no-merge")
        self.docker.assert_called_once_with("push", images.REPO + ":arm64",
                                            timeout=1800, capture=False)

    def test_check_only(self):
        self.docker.return_value = "linux/amd64"
        self.invoke("--amd64", "--check-only")
        self.assertEqual(self.docker.call_args[0][:2], ("image", "inspect"))
        self.manifest.assert_not_called()

    def test_missing_peer_skips_only_merge(self):
        self.manifest.side_effect = [(None, {})]
        self.invoke("--arm64")
        self.docker.assert_called_once_with("push", images.REPO + ":arm64",
                                            timeout=1800, capture=False)

    def test_failed_push_stops_merge(self):
        self.docker.side_effect = SystemExit("push failed")
        with self.assertRaisesRegex(SystemExit, "push failed"):
            self.invoke("--amd64")
        self.manifest.assert_not_called()

    def test_no_local_tags(self):
        self.docker.return_value = "latest"
        with self.assertRaisesRegex(SystemExit, "No local"):
            self.invoke()
        self.manifest.assert_not_called()

    def test_merge_uses_checked_digests(self):
        self.invoke("--amd64")
        self.docker.assert_called_with("buildx", "imagetools", "create", "-t",
                                       images.REPO + ":latest", images.REPO + "@index-amd64",
                                       images.REPO + "@index-arm64", timeout=300, capture=False)


if __name__ == "__main__":
    unittest.main()
