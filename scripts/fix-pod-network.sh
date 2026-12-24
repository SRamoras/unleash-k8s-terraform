#!/usr/bin/env bash
# Usage: fix-pod-network.sh <profile>
# System pods can start before Calico is ready. They then get an address from another
# network and cluster DNS does not answer. Wait for Calico, then recreate them.
set -euo pipefail

if [ $# -ne 1 ]; then
  echo "Usage: $0 <profile>" >&2
  exit 1
fi

kc() { kubectl --context "$1" "${@:2}"; }

kc "$1" -n kube-system rollout status daemonset/calico-node --timeout=300s

for ns in kube-system local-path-storage; do
  kc "$1" -n "$ns" rollout restart deployment
done
for ns in kube-system local-path-storage; do
  kc "$1" -n "$ns" rollout status deployment --timeout=300s
done
