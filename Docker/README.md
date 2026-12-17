# Building and publishing EEdigits

Use Bash, Python 3, Docker with Buildx and a running daemon. Run the scripts
from a checkout of the same commit on each builder. For a source export
without Git metadata, set `SOURCE_REVISION` to the full commit ID of the export.
The scripts check the image revision and a hash of its build inputs.

## Build and verify

On the AMD64 builder, run the following commands. Substitute `arm64` on the
ARM64 builder. The tests default to the host architecture. For a non-native
test, pass the architecture as a positional argument and configure emulation.

```sh
bash Docker/build_docker.sh --amd64
bash Docker/test_docker_simulation.sh amd64
bash Docker/test_formal_verification.sh amd64
bash Docker/push_docker.sh --amd64 --check-only
```

Every build checks for a newer `alpine:latest`. Development builds reuse
cached layers. A new base image can trigger a full rebuild. Changes to
upstream tools alone do not invalidate cached downloads.

For a release, add `--no-cache` to the build command before running the
checks above. CI does this automatically. This refreshes Alpine packages,
upstream default branches, the latest stable cvc5 and the latest Verible release.

```sh
bash Docker/build_docker.sh --amd64 --no-cache
```

Use both architecture flags to build both locally. Set `BUILD_CPUSET` if you need to restrict the
CPU set available to each build step on a compatible Buildx installation.

Run `python3 -B Docker/scripts/test_images.py -b` for offline regression tests.

## Publish

After verifying both images, sign in to Docker Hub. On the first builder,
push only its platform tag, for example `bash Docker/push_docker.sh --arm64 --no-merge`.
On the second, run `bash Docker/push_docker.sh --amd64`. If both builds are on
one host, use `bash Docker/push_docker.sh --amd64 --arm64` instead.

The final command fetches any missing peer by digest, compares source
revision, build inputs, Alpine release and all eight tool revisions,
then publishes the selected platform tags and a combined
`latest` index. Use `--tag NAME` to change the combined tag. If an upstream
version changed between builds, rebuild both with `--no-cache` and verify them before retrying.
The scheduled workflow separately publishes a tested AMD64 candidate to `next`.
