# Building and publishing EEdigits

Use Bash, Python 3, Docker with Buildx and a running daemon. Run the scripts
from a checkout of the same commit on each builder. For a source export
without Git metadata, set `SOURCE_REVISION` to the full commit ID of the export.
The build and functional tests check the image revision and build inputs.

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

Run `bash Docker/push_docker.sh` to push whichever local tags exist
(`amd64`, `arm64`, or both). Pass `--amd64` or `--arm64` to select one.
Publishing does not require matching Git commits, build labels or tool versions.

After pushing, the script combines the two registry images into `latest`
when both are available. Use `--tag NAME` to change the combined tag or
`--no-merge` to skip the merge. Use `--check-only` to inspect local
platforms without pushing or contacting the registry.
