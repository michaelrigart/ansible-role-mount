# Bring the mount role up to date with current Ansible

**Status:** Implemented in https://github.com/michaelrigart/ansible-role-mount/pull/5
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations", asked with the exception for
Python's `CryptographyDeprecationWarning`
**Size:** about 110 lines of non-test code (added plus deleted), plus about 35 lines of test
playbook. It rests on a scratch version of these files that passes the linter and the tests below.

## Summary

- **Goal.** Current Ansible syntax, checked on every pull request; the variables stay as they are.
- **Done when.** The role works on Ubuntu 24.04 and Debian 13, passes the syntax check and
  `ansible-lint` without deprecation warnings, and GitHub Actions runs both on every PR.
- **One behaviour change.** After a change the role reloads systemd, so it sees the new `/etc/fstab`.
- **CI also runs the role for real** on Ubuntu 24.04 and Debian 13 (Debian 13 was added after
  sign-off, see "Changed after sign-off").
- **Galaxy metadata** lists Ubuntu 24.04 and Debian 13 instead of "all". CI uses four pinned tools.
- **One notice stays.** Python prints a `CryptographyDeprecationWarning` about ansible-core's own
  code. The role cannot fix it, so "no deprecation warnings" means Ansible's own.

## Mandate

- **Goal.** Bring the role up to date with ansible 14.2 / ansible-core 2.21 without changing its
  variables.
- **Done when.**
  1. Every case under Tests passes, on the systems its row names.
  2. `ansible-playbook --syntax-check` and `ansible-lint` (profile `production`, strict) exit 0, and
     neither they nor the test playbook print Ansible's `[DEPRECATION WARNING]`. Python's notice
     about ansible-core's own code (see Risks) does not count.
  3. A GitHub Actions workflow runs 2 on every pull request, plus the test playbook on Ubuntu 24.04,
     and it is green on this PR.
  4. The README names the behaviour change, the supported versions and the needed collection.
- **May touch.** Only the repository `michaelrigart/ansible-role-mount`, on `feat/modernize`. Not
  `master`, not the forge's settings, not the sibling role repositories.
- **Increments.** One.
- **Dependencies.** Each was looked up at its registry, is the intended project, and is more than
  seven days old. In CI:
  - `actions/checkout` v7.0.1 (`3d3c42e5aac5ba805825da76410c181273ba90b1`),
    https://github.com/actions/checkout
  - `actions/setup-python` v7.1.0 (`6d4fd22b20465ccc0f7354476588e8df7c9ca0e0`),
    https://github.com/actions/setup-python
  - `ansible` 14.2.0, https://pypi.org/project/ansible/ (brings ansible-core 2.21 and the
    `ansible.posix` collection)
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/

  For users of the role: the `ansible.posix` collection. It is not new, because the short name
  `mount` already resolves to it, but the README does not say so today.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. The linter reports something new: I change the code. I silence a rule only where it is wrong for
     this role, on that one line, with the reason in the PR.
  2. CI behaves differently from the local run: I change the workflow or the test, never what the
     role does.
  3. GitHub Actions turns out to be disabled for the repository: I park the switch for you and open
     the PR with CI marked as not run.

## What is there now

Verified on 2026-12-24 in systemd containers of both systems, with ansible-core 2.21.7 on Ubuntu
24.04 and 2.22.1 on Debian 13.

- The unchanged role works: it mounts, remounts on changed options, removes, and changes nothing on a
  second run.
- **The gap.** systemd reads `/etc/fstab` only at boot and on a reload. After the role adds an entry
  with `state: present` and `x-systemd.automount`, `systemctl show` reports its automount unit as
  `not-found` until `systemctl daemon-reload`. `mount` itself prints a hint to do that reload, but the
  module does not show it. The reload makes the unit `loaded`, not active: it still has to be started,
  or the machine rebooted (measured on Debian 13 during the build).
- `ansible-lint` 26.11.1 reports 7 failures and 2 warnings: the removed `categories` key, unnamed
  play, lower-case task name, a role named by path, and layout.
- `tests/test.yml` names the role `../../ansible-role-mount`. In a checkout with any other folder name
  that is another copy of the role, or none. It also mounts nothing, because `mount_devices` is empty.
- There is no CI.

## Design

**Role files**

- `tasks/main.yml`: `ansible.posix.mount` with `path:` in place of its alias `name:`. The variables
  and their defaults stay. `loop: "{{ mount_devices | flatten(levels=1, skip_nulls=false) }}"`
  replaces `with_items`; the filter keeps a list of lists working and an empty (null) entry failing,
  as `with_items` did. The task notifies the reload.
- `handlers/main.yml` (new): two handlers that listen to one name of the role's own, in this order.
  1. Check whether `/run/systemd/system` exists, systemd's own test for "is it running". It needs no
     facts, so a play with `gather_facts: false` keeps working.
  2. `ansible.builtin.systemd_service` with `daemon_reload: true`, only when it exists. A container
     or chroot without a running systemd is skipped instead of failing.
- `meta/main.yml`: `galaxy_tags` in place of `categories`; platforms Ubuntu `noble` and Debian
  `trixie`; `min_ansible_version: "2.16"`, the oldest version `ansible.posix` 2.2.2 accepts. Ansible
  enforces neither. No `role_name` or `namespace`: the Galaxy name stays as it is.
- `defaults/main.yml`: layout only.
- `README.md`: supported versions, the `ansible.posix` requirement with its install command, the
  systemd reload, and how to run the tests, with the warning that they change `/etc/fstab`.

**Checks**

- `tests/test.yml` uses the role as `mount`, found through a committed link `tests/roles/mount` to the
  repository root, so it tests its own checkout whatever the folder is called. Installing the role
  with `ansible-galaxy` from an archive that holds the link works.
- `tests/inventory` sets `ansible_connection=local`, so the test needs no SSH to the machine itself.
- `.ansible-lint` sets the `production` profile and strict mode, so a local run equals CI.
- `tests/requirements.txt` holds the two Python pins. `tests/Dockerfile` builds a systemd container
  with them. `tests/run.sh <image>` starts it and runs `tests/cases.sh` inside, once with systemd
  running and once without. CI and a developer use the same command.
- `.github/workflows/ci.yml` runs on `pull_request`, on `ubuntu-24.04`, with read-only permissions and
  actions pinned by commit. The job `lint` installs the pins, checks the syntax, lints, and fails on
  `[DEPRECATION WARNING]`. The job `role` runs `tests/run.sh` on each of the two images, which fails on
  that warning too.

## Tests

`tests/test.yml` runs with `gather_facts: false` and two tmpfs entries: one mounted with `size=1m`,
and one `state: present` with `noauto,x-systemd.automount`. After the role it checks the results.

| Case | Passes when | Where |
|---|---|---|
| Mounted entry | `findmnt` shows a tmpfs of 1024k | CI, both systems |
| Automount entry | its systemd automount unit is loaded, and nothing is mounted there | CI, both systems |
| Second run | the recap says `changed=0` and `failed=0` | CI, both systems |
| Changed options, `absent`, no devices, own `fstab`, check mode | as their names say | CI, both systems |
| Nested list, empty (null) entry | accepted, refused | CI, both systems |
| A play with its own `Reload systemd` handler | that handler does not run | CI, both systems |
| systemd installed as init but not running | the role succeeds and skips the reload | CI, both systems |
| ansible-core 2.16 | the test playbook passes | Ubuntu 24.04 locally; 2.16 lacks Python 3.13 support |

Revert check: without the notification the automount case fails. The nested, empty, handler and
not-running cases each fail on a copy of the role without the code they cover.

## Changed after sign-off

Michael, 2026-12-24, in this line's session with the pull request open: "all other roles have this as
well in the ci, so it would be great if all roles are tested equally". The signed design had one CI
job, on Ubuntu 24.04 only, and the other cases ran only locally. Most sibling roles have a lint job
beside a job that runs the role on both systems. This role now does the same:

- CI has a job for the syntax check and the linter, and one that runs `tests/run.sh` on `ubuntu:24.04`
  and on `debian:13`. The Ubuntu run moves from GitHub's machine itself into a container on it.
- Every case under Tests except ansible-core 2.16 is in the repository and runs in CI.
- **New dependencies, for CI only:** the official Docker Hub images `ubuntu:24.04` and `debian:13`, with
  `systemd`, `systemd-sysv`, `mount`, `sudo`, `ca-certificates` and `python3-venv` from their own
  archives. They follow the tag, not a digest. The container gets `SYS_ADMIN`, writable cgroups and no
  AppArmor profile, because the tests mount and systemd runs inside. It gets no secret, and the
  workflow's token can only read.

## Rejected

- **No reload, only a README note:** a play cannot start a new automount, because systemd does not
  know it before a reboot.
- **A reload as a task in place of a handler:** it must run on `is changed`, which the linter rejects,
  and it repeats per use of the role in a play.
- **Starting the automount as well:** a second behaviour change. The README shows how a play does it.
- **The `service_mgr` fact in place of the `/run/systemd/system` check:** it says `systemd` when
  systemd is only installed, and the reload then fails (reproduced in a container). In a play without
  facts it is undefined.
- **`src` and `fstype` optional for `state: absent`:** useful, but no OS change forces it.
- **ansible 15 (ansible-core 2.22) in CI:** 14.2 is the version asked for.

## Risks

- **The reload runs after the play's roles and tasks, not at once.** A later role, or a task under
  `tasks`, that needs an automount unit has to flush handlers first (`meta: flush_handlers`) and then
  start the unit. The README says so.
- **States that always report a change** (`remounted`, `ephemeral`) reload systemd on each run. A
  reload restarts no service.
- **The test changes the machine it runs on.** `tests/run.sh` runs it in throwaway containers,
  and the README warns against running the scripts and playbooks behind it directly.
- **Python's own notice.** ansible-core prints a `CryptographyDeprecationWarning` about its own SSH
  code with the newest `cryptography`. CI will show it. Hiding it, or pinning an older
  `cryptography`, would only quiet the log.
