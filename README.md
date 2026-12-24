Ansible Mount Role
==================

An ansible role for mounting devices.

Requirements
------------

- ansible-core 2.16.3 or later. Older 2.16 releases crash while installing this role.
- The `ansible.posix` collection. The `ansible` package includes it; with only `ansible-core`, run
  `ansible-galaxy collection install ansible.posix`.

The role is tested on Ubuntu 24.04 and Debian 13.

Role Variables
--------------

```yaml
# list of dictionaries holding all devices that need to be mounted.
mount_devices:
  - name: /                         # NO default
    src: /dev/mapper/root           # NO default
    fstype: ext4                    # NO default
    opts: noatime,errors=remount-ro # default: "defaults"
    state: present                  # default: "mounted"
    dump: 0                         # default: "0"
    passno: 1                       # default: "0"
    fstab: /etc/fstab               # default: "/etc/fstab"
```

systemd
-------

systemd reads `/etc/fstab` only at boot and on a reload. When the role changes something, it
therefore runs a daemon reload, if systemd is running on the host.

The reload is a handler, so it runs after the roles and tasks of the play. It makes a new automount
(`x-systemd.automount`) known to systemd but does not start it; the next boot does. To use one
that has `state: present` earlier, for example for `/mnt/files`:

```yaml
- name: Reload systemd now
  ansible.builtin.meta: flush_handlers

- name: Start the automount
  ansible.builtin.systemd_service:
    name: mnt-files.automount
    state: started
```

Example Playbook
----------------

```yaml
- name: Mount the devices
  hosts: servers
  roles:
    - role: MichaelRigart.mount
      become: true
```

Tests
-----

The test adds two entries to `/etc/fstab` and mounts one of them, so run it on a machine you can
throw away:

```shell
ansible-playbook -i tests/inventory tests/test.yml --syntax-check
ansible-playbook -i tests/inventory tests/test.yml
ansible-lint
```

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
