#!/bin/bash
set -e

# Image repo
IMAGE_REPO="danchitnis/eedigits"
IMAGE_TAG="${IMAGE_TAG:-latest}"
IMAGE_NAME="${IMAGE_REPO}:${IMAGE_TAG}"

SKIP_MERGE=false

while [[ "$#" -gt 0 ]]; do
    case $1 in
        --no-merge) SKIP_MERGE=true; shift ;;
        --tag) IMAGE_TAG="$2"; IMAGE_NAME="${IMAGE_REPO}:${IMAGE_TAG}"; shift 2 ;;
        *) echo "Unknown parameter passed: $1"; exit 1 ;;
    esac
done

echo "Checking for local images to push..."

# Check and push local amd64 image
if docker image inspect "${IMAGE_REPO}:amd64" >/dev/null 2>&1; then
    echo "Found local AMD64 image. Pushing..."
    docker push "${IMAGE_REPO}:amd64"
fi

# Check and push local arm64 image
if docker image inspect "${IMAGE_REPO}:arm64" >/dev/null 2>&1; then
    echo "Found local ARM64 image. Pushing..."
    docker push "${IMAGE_REPO}:arm64"
fi

if [ "$SKIP_MERGE" = false ]; then
    echo "Checking if multi-arch merge is possible..."
    
    # Check if both architectures exist in the remote registry
    AMD64_EXISTS=false
    ARM64_EXISTS=false
    
    if docker buildx imagetools inspect "${IMAGE_REPO}:amd64" >/dev/null 2>&1; then
        AMD64_EXISTS=true
    fi
    
    if docker buildx imagetools inspect "${IMAGE_REPO}:arm64" >/dev/null 2>&1; then
        ARM64_EXISTS=true
    fi
    
    if [ "$AMD64_EXISTS" = true ] && [ "$ARM64_EXISTS" = true ]; then
        echo "Both AMD64 and ARM64 images found in registry. Merging to ${IMAGE_NAME}..."
        docker buildx imagetools create \
            -t "$IMAGE_NAME" \
            "${IMAGE_REPO}:amd64" \
            "${IMAGE_REPO}:arm64"
        
        echo "Verifying multi-arch image..."
        docker buildx imagetools inspect "$IMAGE_NAME"
    else
        echo "Wait: Could not find both architectures in the registry yet."
        [ "$AMD64_EXISTS" = false ] && echo " - Missing: ${IMAGE_REPO}:amd64"
        [ "$ARM64_EXISTS" = false ] && echo " - Missing: ${IMAGE_REPO}:arm64"
        echo "Merge skipped. It will run automatically once the other architecture is pushed."
    fi
fi

echo "Process complete!"
