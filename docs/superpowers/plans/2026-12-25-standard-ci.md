# Standard CI and Galaxy release for the mount role

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the mount role runs the same CI as the other 25 roles and is ready to publish from a tag.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md)
in `michaelrigart/ansible-role-aliases`, step 3

**Status:** Implemented by the pull request from `feat/standard-ci`; Task 4 runs on that pull request

## What is special here

- `tests/run.sh <image>` already runs on the host and `tests/cases.sh` in the container, so the entry
  point stays. It builds an image with systemd and runs the cases twice: with systemd running and with
  systemd only installed. Its containers get a name with `mount` in it, so that they can be told apart
  on a shared machine.
- The role needs the collection `ansible.posix`, so `tests/requirements.txt` holds `ansible` too. The
  tests in the container install the same file.
- `tests/role.yml` and `tests/test.yml` are both playbooks and stay where they are. `.ansible-lint` is
  already the shared one.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` are byte for byte those of
  `feat/standard-ci` in aliases, or of its `main` once merged. No difference is allowed for this role.
- Pins, exactly: `ansible==14.7.0`, `ansible-core==2.21.7`, `ansible-lint==26.11.1`,
  `cryptography==50.0.2`. No other dependency.
- `tasks`, `handlers` and `defaults` do not change. A fault in the role itself is parked for Michael.
- Nothing in this plan pushes a tag.
- No more container tests on a local machine (Michael, 2026-12-25). The runs in Task 2 were done before
  that; from now on CI on the pull request runs both images.

## Task 1: The shared files

**Depends on:** nothing

**Files:** copy `.github/workflows/ci.yml` and `tests/lint.sh`; modify `tests/requirements.txt`

- [x] **Step 1:** Copy the files from aliases and set the four pins.
- [x] **Step 2:** The git blob ids of the three shared files equal those in aliases, and `tests/lint.sh`
  is executable.
- [x] **Step 3:** `tests/lint.sh` exits 0. With an unknown play key in a new `tests/broken.yml` it exits
  non-zero. Remove that file.
- [x] **Step 4:** Commit: `Run the standard CI and publish from a version tag`

## Task 2: The test script

**Depends on:** Task 1 (`tests/requirements.txt`)

**Files:** modify `tests/run.sh`

- [x] **Step 1:** Name both containers `mount-role-test-…`, unique per run.
- [x] **Step 2:** `tests/run.sh ubuntu:24.04` and `tests/run.sh debian:13`, one after the other, each
  print `all passed` twice and exit 0. No container is left behind.
- [x] **Step 3:** Break one assertion of the cases with systemd, then one of the case without: each time
  `tests/run.sh` exits non-zero with that `FAIL` line and leaves no container. Restore them. Without an
  argument it prints the usage and exits non-zero.
- [x] **Step 4:** Commit: `Name the test containers after the role`

## Task 3: Metadata and README

**Depends on:** nothing

**Files:** modify `meta/main.yml`, `README.md`

- [x] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`. In the README use
  `michaelrigart.mount` in the example and `tests/lint.sh` as the lint command.
- [x] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `mount`, namespace
  `michaelrigart`, no error. `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`.
- [x] **Step 3:** `tests/lint.sh` passes.
- [x] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Task 4: On GitHub

**Depends on:** Tasks 1 to 3, the final review and Codex's approval

- [x] **Step 1:** Compare the shared files with aliases again before the pre-merge review.
- [ ] **Step 2:** Push the branch and open the PR with the table below and a link to the spec. `lint`, both
  `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 3:** The PR stays on hold until aliases `v1.0.0` is published and the shared files still
  match its `main`.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` and `tests/role.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, strict, offline | the same, in `tests/lint.sh` |
| No Ansible deprecation warning in either | the same, in `tests/lint.sh`; a Python one fails too |
| `tests/run.sh` on `ubuntu:24.04` and `debian:13` | the same script and systems, in the job `role` |
| 9 cases with systemd running, 1 with it only installed | the same, `tests/cases.sh` is unchanged |
| No Ansible deprecation warning while the role runs | the same, `tests/cases.sh` |
| `ansible` 14.2.0 | `ansible` 14.7.0 with `ansible-core` 2.21.7 |
| On pull requests | the same, and on pushes to `main` and version tags |
| none | `ci`, green only when all of the above are; `publish`, for a version tag only |
