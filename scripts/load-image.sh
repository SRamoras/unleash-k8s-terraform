#!/usr/bin/env bash
# Usage: load-image.sh <profile> <image>
# Copies an image from the local Docker to every node of a minikube cluster.
set -euo pipefail

if [ $# -ne 2 ]; then
  echo "Usage: $0 <profile> <image>" >&2
  exit 1
fi

profile=$1
image=$2

minikube -p "$profile" image load "$image"

# "image load" can fail without an error code
loaded=$(minikube -p "$profile" image ls)
if ! grep -qF "$image" <<< "$loaded"; then
  echo "Image $image is not in the cluster $profile" >&2
  exit 1
fi
