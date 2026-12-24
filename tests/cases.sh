#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

log="$(mktemp)"
last="$(mktemp)"

fail() { echo "FAIL: $1" >&2; exit 1; }
play() { ansible-playbook -i inventory "$@" 2>&1 | tee -a "$log" | tee "$last"; }
role() { play role.yml -e "{\"mount_devices\": $1}" "${@:2}"; }
recap() { grep -Eq "$1" "$last"; }
mounted() { findmnt --mountpoint "$1" >/dev/null; }

if [ "${1:-}" = without-systemd ]; then
  echo "== systemd is installed but not running"
  [ "$(basename "$(readlink -f /sbin/init)")" = systemd ] || fail "systemd is not the installed init"
  [ ! -e /run/systemd/system ] || fail "systemd is running"
  role '[{"name": "/mnt/plain", "src": "tmpfs", "fstype": "tmpfs"}]' || fail "the role fails"
  recap 'changed=1 .*failed=0 +skipped=1' || fail "the reload is not skipped"
  mounted /mnt/plain || fail "the device is not mounted"
else
  for _ in $(seq 60); do
    state="$(systemctl is-system-running 2>/dev/null || true)"
    case "$state" in running | degraded) break ;; esac
    sleep 1
  done
  case "$state" in running | degraded) ;; *) fail "systemd did not start: $state" ;; esac

  echo "== first run"
  play test.yml || fail "the first run"

  echo "== second run"
  play test.yml || fail "the second run"
  recap 'changed=0 .*failed=0' || fail "the second run changed something"

  echo "== changed options"
  role '[{"name": "/mnt/role_test", "src": "tmpfs", "fstype": "tmpfs", "opts": "size=2m"}]' || fail "changed options"
  grep -q size=2048k <<< "$(findmnt --noheadings --output OPTIONS /mnt/role_test)" || fail "the new options are not active"

  echo "== absent"
  role '[{"name": "/mnt/role_test", "src": "tmpfs", "fstype": "tmpfs", "state": "absent"}]' || fail "absent"
  if mounted /mnt/role_test; then fail "an absent device is still mounted"; fi
  if grep -q '/mnt/role_test ' /etc/fstab; then fail "an absent device is still in fstab"; fi

  echo "== no devices"
  play role.yml || fail "no devices"
  recap 'ok=0 +changed=0 .*failed=0' || fail "the role did something without devices"

  echo "== an fstab of its own"
  before="$(sha256sum /etc/fstab)"
  role '[{"name": "/mnt/own", "src": "tmpfs", "fstype": "tmpfs", "state": "present", "fstab": "/tmp/own.fstab"}]' ||
    fail "an fstab of its own"
  grep -q '/mnt/own ' /tmp/own.fstab || fail "the entry is not in its own fstab"
  [ "$(sha256sum /etc/fstab)" = "$before" ] || fail "/etc/fstab changed"

  echo "== check mode"
  role '[{"name": "/mnt/check", "src": "tmpfs", "fstype": "tmpfs"}]' --check || fail "check mode"
  if mounted /mnt/check; then fail "check mode mounted a device"; fi
  [ "$(sha256sum /etc/fstab)" = "$before" ] || fail "check mode changed /etc/fstab"

  echo "== a list in the list"
  role '[[{"name": "/mnt/nested", "src": "tmpfs", "fstype": "tmpfs"}]]' || fail "a list in the list"
  mounted /mnt/nested || fail "a device in a nested list is not mounted"

  echo "== an empty entry is refused"
  if role '[null]'; then fail "an empty entry is accepted"; fi
fi

if grep -F '[DEPRECATION WARNING]' "$log"; then fail "Ansible printed a deprecation warning"; fi
echo "all passed"
