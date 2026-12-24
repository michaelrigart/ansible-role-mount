#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

base="${1:?usage: tests/run.sh <image>, for example debian:13}"
image="mount-role-test:${base//[^a-z0-9]/-}"
name="mount-role-test-$$"
options=(--cap-add SYS_ADMIN --security-opt apparmor=unconfined --volume "$PWD:/role:ro")

docker build --quiet --tag "$image" --build-arg "BASE=$base" tests

trap 'docker rm --force "$name" >/dev/null' EXIT
docker run --detach --name "$name" "${options[@]}" \
  --security-opt writable-cgroups=true --cgroupns private --tmpfs /run --tmpfs /run/lock "$image"
docker exec "$name" /role/tests/cases.sh

docker run --rm "${options[@]}" "$image" /role/tests/cases.sh without-systemd
