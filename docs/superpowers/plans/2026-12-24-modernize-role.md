# Modernize the mount role: implementation plan

> **For agentic workers:** the tasks are small and build on each other, so the line's own session
> does them in order (superpowers:executing-plans). Steps use checkbox (`- [ ]`) syntax.

**Status:** Completed in https://github.com/michaelrigart/ansible-role-mount/pull/5. Do not run it again.
CI and the local run changed after it: see "Changed after sign-off" in the spec.

**Goal:** Current Ansible syntax, a systemd reload after a change, a test that really mounts, and CI.

**Architecture:** One task and two handlers. A committed link lets the test playbook load its own
checkout. CI runs the same commands as a local run.

**Tech Stack:** ansible 14.2.0 (ansible-core 2.21), `ansible.posix`, ansible-lint 26.11.1, GitHub
Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global Constraints

- The variables of `mount_devices` entries and their defaults do not change: `name`, `src`, `fstype`
  (no default), `opts` `defaults`, `state` `mounted`, `dump` `0`, `passno` `0`, `fstab` `/etc/fstab`.
- Only `[DEPRECATION WARNING]` from Ansible counts; Python's `CryptographyDeprecationWarning` does not.
- CI pins exactly: `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1),
  `actions/setup-python@6d4fd22b20465ccc0f7354476588e8df7c9ca0e0` (v7.1.0), `ansible==14.2.0`,
  `ansible-lint==26.11.1`.
- Every commit passes the syntax check.

## Review Focus

Inputs the committed test does not cover. Each is a case of the local run (below).

1. systemd is installed as init but not running: the role succeeds and skips the reload.
2. `mount_devices` is left at its default, an empty list: nothing happens, no handler runs.
3. An entry with its own `fstab` file: the entry lands there and `/etc/fstab` stays as it was.
4. `--check` for a new mount: the play succeeds and mounts nothing.
5. A list inside the list: accepted, as `with_items` did.

## The local run

Throwaway containers, one per system, built from this file with `--build-arg BASE=ubuntu:24.04` or
`debian:13`. It is not committed.

```dockerfile
ARG BASE
FROM ${BASE}
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      systemd systemd-sysv python3 python3-venv sudo mount ca-certificates \
 && python3 -m venv /opt/ansible \
 && /opt/ansible/bin/pip install -q ansible==14.2.0
CMD ["/sbin/init"]
```

Started with `docker run -d --cap-add SYS_ADMIN --security-opt apparmor=unconfined --security-opt
writable-cgroups=true --cgroupns private --tmpfs /run --tmpfs /run/lock`, and then used with `docker
exec`. The case without a running systemd is one foreground `docker run --rm --cap-add SYS_ADMIN
--security-opt apparmor=unconfined <image> bash <script>`. The checkout is mounted read-only.

`/etc/fstab` and systemd's loaded units outlive a play. So every phase that must start clean (the
failing test, the run of all cases, the revert check, the 2.16 run) gets a new container; only the
second run of `tests/test.yml` reuses one, on purpose.

The 2.16 run uses the Ubuntu image with one more layer, and first checks that `ansible --version`
says 2.16:

```dockerfile
FROM mount-local:ubuntu2404
RUN python3 -m venv /opt/ansible216 \
 && /opt/ansible216/bin/pip install -q 'ansible-core==2.16.*' \
 && /opt/ansible216/bin/ansible-galaxy collection install \
      -p /usr/share/ansible/collections ansible.posix:==2.2.2
```

| Case | Passes when |
|---|---|
| `tests/test.yml` | `failed=0` |
| `tests/test.yml` again | `changed=0` and `failed=0` |
| `opts` changed from `size=1m` to `size=2m` | `findmnt` shows `size=2048k` |
| `state: absent` | not mounted, not in `/etc/fstab` |
| the five Review Focus cases | as stated there |
| `tests/test.yml`, twice, with ansible-core 2.16 (Ubuntu only) | as the first two rows |

---

### Task 1: The role and its test

**Files:** create `handlers/main.yml`, `tests/roles/mount` (symbolic link to `../..`); modify
`tasks/main.yml`, `tests/test.yml`, `tests/inventory`.

**Depends on:** nothing.

**Interfaces:** produces the role name `mount` for the test playbook, and the commands
`ansible-playbook -i tests/inventory tests/test.yml [--syntax-check]`, which Task 3 runs.

- [x] **Step 1: Make the test load this checkout.** Add the link. `tests/inventory` becomes
  `localhost ansible_connection=local`.
- [x] **Step 2: Write the failing test.** `tests/test.yml`: a named play on `all`, `become: true`,
  `gather_facts: false`, role `mount`, with these entries and checks:

```yaml
    mount_devices:
      - name: /mnt/role_test
        src: tmpfs
        fstype: tmpfs
        opts: size=1m
      - name: /mnt/role_test_auto
        src: tmpfs
        fstype: tmpfs
        opts: noauto,x-systemd.automount
        state: present
```

  In `post_tasks`: `findmnt --noheadings --output FSTYPE,OPTIONS /mnt/role_test` registered as
  `mounted` with `changed_when: false`; `ansible.builtin.systemd_service` with only
  `name: mnt-role_test_auto.automount` registered as `automount`; then one `assert`:

```yaml
        that:
          - mounted.stdout is match('tmpfs .*size=1024k')
          - automount.status.LoadState == 'loaded'
```

- [x] **Step 3: See it fail** in a new container per system. Expected: the mounted entry is right, and the assert
  fails on `automount.status.LoadState == 'loaded'`.
- [x] **Step 4: Write the task.** `tasks/main.yml`: `ansible.posix.mount` with `path`, `src`,
  `fstype`, `opts`, `state`, `dump`, `passno`, `fstab` from the item, defaults as in Global
  Constraints; `loop: "{{ mount_devices | flatten(levels=1) }}"`; `notify: Reload systemd`.
- [x] **Step 5: Write the handlers.** `handlers/main.yml`, both with `listen: Reload systemd`, in this
  order: `ansible.builtin.stat` on `/run/systemd/system`, registered as `mount_systemd_running`; then
  `ansible.builtin.systemd_service` with `daemon_reload: true`,
  `when: mount_systemd_running.stat.exists`.
- [x] **Step 6: Run every case of the local run** in new containers. Expected: all pass.
- [x] **Step 7: Revert check.** In new containers, on a copy without the `notify` line, Step 3's failure
  returns.
- [x] **Step 8: Commit** `Use current module names and reload systemd after a change`.

### Task 2: Metadata, linter and README

**Files:** create `.ansible-lint`; modify `meta/main.yml`, `defaults/main.yml`, `README.md`.

**Depends on:** Task 1 (the linter reads its files; the README describes its behaviour).

**Interfaces:** produces `.ansible-lint`, so that Task 3 runs plain `ansible-lint`.

- [x] **Step 1: Add `.ansible-lint`:** `profile: production`, `strict: true`, `offline: true`.
- [x] **Step 2: See `ansible-lint` fail** on `meta/main.yml` and `defaults/main.yml` only.
- [x] **Step 3: Fix the metadata.** `meta/main.yml`: `galaxy_tags: [system]` as a block list in place
  of `categories`; `min_ansible_version: "2.16"`; platforms Ubuntu `noble` and Debian `trixie`.
  `defaults/main.yml`: no blank line after `---`, a newline at the end.
- [x] **Step 4: Run `ansible-lint`.** Expected: exit 0, 0 failures, 0 warnings.
- [x] **Step 5: Update `README.md`.** Keep its headings and add:
  - **Requirements:** ansible-core 2.16.3 or later (older 2.16 releases crash while installing a role
    that holds the test link); tested on Ubuntu 24.04 and Debian 13; the
    `ansible.posix` collection, which the `ansible` package includes and `ansible-core` does not:
    `ansible-galaxy collection install ansible.posix`.
  - **systemd:** when an entry changes something the role runs a daemon reload, if systemd is
    running; it happens after the play's roles and tasks, so a later role or task that needs a new
    automount unit first runs `ansible.builtin.meta: flush_handlers`.
  - **Tests:** the two `tests/test.yml` commands and `ansible-lint`; the test adds two mounts to
    `/etc/fstab`, so run it on a machine you can throw away.
  - The example play gets a name and block style; role name and variables as they are.
- [x] **Step 6: Check the install.** Stage everything, archive the staged tree (`git archive
  --prefix=role/ $(git write-tree)`), and install it with `ansible-galaxy role install -r <file with
  src: file://…>`, once with ansible 14.2.0 and once with ansible-core 2.16.3. Expected: exit 0 and
  the new `meta/main.yml` on both; on 14.2.0 `tests/roles/mount` still points to `../..`.
- [x] **Step 7: Commit** `Update the metadata and README and add the linter's settings`.

### Task 3: CI

**Files:** create `.github/workflows/ci.yml`.

**Depends on:** Task 1 (its commands) and Task 2 (`.ansible-lint`).

- [x] **Step 1: Write the workflow.** Name `CI`; on `pull_request`; `permissions: contents: read`;
  `defaults.run.shell: bash` (which sets `pipefail`); one job on `ubuntu-24.04`. Steps: checkout with
  `persist-credentials: false`; setup-python with `python-version: "3.13"`; `pip install` of the two
  pins; then, each with `2>&1 | tee -a "$RUNNER_TEMP/output.log"`, because Ansible writes its warnings
  to stderr:
  1. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check`
  2. `ansible-lint`
  3. `ansible-playbook -i tests/inventory tests/test.yml`
  4. the same again, its output also in its own file, followed by `grep -E 'changed=0 .*failed=0'` on
     that file

  and a last step: `! grep -F '[DEPRECATION WARNING]' "$RUNNER_TEMP/output.log"`.
- [x] **Step 2: Lint it.** Expected: exit 0. This checks the file's layout only: `ansible-lint` accepts a
  misspelled workflow key. The proof that the workflow works is its green run on the PR. If Actions
  cannot run there, the PR says that the workflow is untested.
- [x] **Step 3: Check that the last step can fail.** In a container, run a scratch play that uses a
  deprecated feature through the same `2>&1 | tee -a` and `grep`. Expected: the play exits 0 and the
  `grep` line exits 1.
- [x] **Step 4: Commit** `Run the syntax check, linter and role on every pull request`.

### Finish

- [x] The full local run, the syntax check and `ansible-lint` on the final commit; the final branch
  review and the pre-merge review; the PR, with the local runs' commands and results. The CI result
  is on the PR, not here. Set the spec to `Implemented` and mark this plan completed, both citing the
  PR.
