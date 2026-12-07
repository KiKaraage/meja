---
name: meja-spare-disk-boot
description: Boot the Meja OCI image on a spare disk under QEMU TCG and run a real console login, PAM, greetd, or Secret Service test. Use when a change needs a real boot and the host has no /dev/kvm, no QEMU, and no bootc, and when debugging the boot image, oo7, PAM, or greetd beyond the headless suite.
---

# Meja spare-disk boot test

This skill boots the real Meja image userspace on a real kernel and systemd, then drives a login over the serial console. Use it for PAM, greetd, oo7, keyring, and session changes that a container cannot prove. Read `docs/oo7-switch.md` and `docs/buildlog.md` section 31 first for the results this workflow produced.

## Facts about the image

- The base is a bootc image from `quay.io/hummingbird-community/os-minimal`.
- The kernel is `7.3.5-200.fc44.x86_64` and it has ext4, `virtio_blk`, and `sd_mod` built in. A plain ext4 disk boots with `-kernel` and no initramfs.
- The shipped `/usr/lib/modules/*/initramfs.img` is host-only and lacks virtio and ext4 modules. Do not use it.
- The default target is graphical and greetd is the only display manager. The unit has no `WantedBy`; it is enabled by the preset in `packages/meja.preset` and by the `display-manager.service` alias. On a real boot `systemctl is-enabled greetd` is `enabled` and `systemctl is-active` is `active`, and session `c1` is `cage -- gtkgreet --command desk-session` on seat0.
- gdm is not installed and the GNOME desktop is not installed. `rpm -q gdm gnome-shell mutter gnome-session libadwaita` must report all five as absent. If any is present, the image under test is not the current one.
- `/home` is a symlink to `/var/home`. User files live under `/var/home/USER`.

## Space budget first

The full sequence needs about 25 GiB free: 6 GiB for the OCI archive, 9.5 GiB for the rootful store or export, and 9 GiB for the sparse disk. Check `df -h /` before you start. If the host is below 20 GiB free, clean old loop images and `podman` temp dirs first. A full host breaks the boot and the build.

## Workflow

### 1. Check the host

    ls -l /dev/kvm
    command -v qemu-system-x86_64 qemu-img bootc
    sudo -n true

Install QEMU if it is missing:

    sudo -n apt-get install -y qemu-system-x86 qemu-utils

Without `/dev/kvm` the guest runs under TCG. Expect about 50 s to the login prompt.

### 2. Do not start with bootc install

`bootc install to-disk` fails inside a container because the kernel cannot re-read the loop partition table. `bootc install to-filesystem` needs an `oci-archive` source, and it needs about 20 GiB for the ostree import on top of the image and the archive. Try it only on a host with 60 GiB free and a spare block device. Otherwise go straight to the rootfs disk below.

### 3. Build the spare disk

    truncate -s 14G build/vm/meja-trial.raw
    LOOP=$(sudo -n losetup -f --show build/vm/meja-trial.raw)
    sudo -n mkfs.ext4 -q -L meja-root "$LOOP"
    sudo -n mkdir -p /mnt/meja-trial
    sudo -n mount "$LOOP" /mnt/meja-trial
    podman create --name meja-export localhost/meja:test
    podman export meja-export | sudo -n tar -x --numeric-owner -C /mnt/meja-trial
    podman rm meja-export

Restore the file capabilities that `podman export` drops:

    sudo -n setcap cap_net_bind_service,cap_net_admin,cap_sys_nice=ep /mnt/meja-trial/usr/libexec/gstreamer-1.0/gst-ptp-helper
    sudo -n setcap cap_setuid=ep /mnt/meja-trial/usr/bin/newuidmap
    sudo -n setcap cap_setgid=ep /mnt/meja-trial/usr/bin/newgidmap

### 4. Add the test fixture

Bind `/dev`, `/proc`, and `/sys` into the target for `useradd`, then:

    sudo -n rm -f /mnt/meja-trial/etc/machine-id
    echo meja-trial | sudo -n tee /mnt/meja-trial/etc/hostname
    sudo -n sed -i 's/^SELINUX=.*/SELINUX=permissive/' /mnt/meja-trial/etc/selinux/config
    sudo -n chroot /mnt/meja-trial useradd -m -s /bin/bash -G wheel meja
    echo 'meja:CHOOSE-A-PASSWORD' | sudo -n chroot /mnt/meja-trial chpasswd
    sudo -n mkdir -p /mnt/meja-trial/etc/systemd/system/getty.target.wants
    sudo -n ln -sf /usr/lib/systemd/system/serial-getty@.service \
      /mnt/meja-trial/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service

Use a password that does not contain the user name. `chpasswd` prints `BAD PASSWORD` yet still sets the hash when pwquality is not enforcing. Check `/etc/shadow` if in doubt.

For a keyring fixture, generate a gnome-keyring `login.keyring` in a container from `localhost/meja:pre-oo7` with `--privileged`, `dbus-run-session`, `gnome-keyring-daemon --unlock`, and `secret-tool store`. The fixture password must equal the login password, or migration will correctly refuse it.

### 5. Boot

    qemu-system-x86_64 -machine q35 -cpu max -smp 2 -m 3072 \
      -kernel build/vm/boot/vmlinuz \
      -append "root=/dev/vda rw console=ttyS0 selinux=0 systemd.show_status=1" \
      -drive file=build/vm/meja-trial.raw,format=raw,if=virtio \
      -net none -display none -serial mon:stdio -no-reboot

Extract `vmlinuz` from the image with `podman run --rm -v $PWD/build/vm/boot:/out localhost/meja:test cp /usr/lib/modules/*/vmlinuz /out/vmlinuz`.

### 6. Drive the console with tmux

    tmux new-session -d -s boot -x 200 -y 50 "bash build/vm/boot-qemu.sh"
    tmux pipe-pane -t boot -o 'cat >> build/logs/boot-console.log'
    tmux send-keys -t boot "meja" Enter
    tmux capture-pane -t boot -p | tail -20

Use `capture-pane` to check the prompt before each `send-keys`. Send the password only after the `Password:` line appears. `Ctrl-A x` stops QEMU.

### 7. Test, then clean up

Log in and run the checks. For oo7: `systemctl is-enabled greetd`, `grep -c pam_oo7 /etc/pam.d/login`, `oo7-cli -s PASSWORD store` and `lookup`, `oo7-cli -s PASSWORD migrate FILE`, and `busctl --user list | grep portal`. Always unmount and detach the loop device when done:

    sudo -n umount /mnt/meja-trial
    sudo -n losetup -D

Keep the pre-oo7 image for rollback. Never commit the disk, the kernel, or the logs. They live under `build/`, which is ignored.

## Repeatable failures

- `bootc install to-disk` prints `Creating rootfs: Device has no children` or `Re-reading the partition table failed`. The container cannot re-read a loop table. Use `to-filesystem` with a host-made layout, or the rootfs disk.
- `bootc install to-filesystem` from a `docker-archive` prints `invalid gzip header`. Export with `podman save --format oci-archive` and pass `--source-imgref oci-archive:/src.tar`.
- `--source-imgref containers-storage:...` prints `does not resolve to an image ID`. The inner skopeo cannot read the outer store. Use the OCI archive.
- `podman save` fills `/var/tmp`. It stages there by default. Set `TMPDIR` to a directory on the big filesystem, or use `oci-archive` and watch the space.
- `ostree` fails with `min-free-space-percent '3%' would be exceeded`. The target root partition is too small. Use 20 GiB or more, or a smaller image.
- Rootless `podman` starts failing with `chown ... operation not permitted` after a rootful command touched the store. Fix ownership with `sudo chown -R ubuntu:ubuntu ~/.local/share/containers/storage /run/user/1000/containers`, including `overlay/l`.
- Files in the booted guest are owned by `ubuntu`. Uid 1000 matches the test user, so this is expected and harmless. Do not "fix" it with a recursive `chown`.
- The login helper steals or ignores serial input, and the console looks dead. This happens when a stale `oo7-pam.sock` or a helper from a previous login is still around. Reboot the guest for a clean state before you trust a PAM result.
- `pkill -f "qemu-system-x86_64 -machine q35"` kills your own shell, because the pattern matches the command line. Use `tmux send-keys C-a x` or `pkill -f build/vm/meja-trial.raw`.
- `pgrep` fails for names longer than 15 characters. Use `pgrep -f oo7-daemon-login`.
- `systemctl is-enabled` inside the container does not match a real boot. Only trust the booted guest for enablement.
- The greeter capture needs the greeter's own runtime directory, not root's: `sudo -u greeter env XDG_RUNTIME_DIR=/run/user/977 WAYLAND_DISPLAY=wayland-0 grim /tmp/greeter.png`. The uid is the `greeter` account (977 on this image). Copy the PNG out through the disk mount or a base64 round trip; a bare `grim` as root finds no socket.
- A stale `login.keyring.migrated` marker or a `v1/` directory makes the next daemon report `No keyrings discovered` or skip migration. Remove them before a migration test.
- oo7 automatic unlock fails when the daemon starts after the `pam_oo7` session hook. This is the known 0.7.0 beta helper ordering defect, not your change. To prove the path works, start `oo7-daemon-login` with the password on stdin first, then start the daemon, then read with `oo7-cli` and no password.

## Checklist for an oo7 boot test

- [ ] The image under test is the rebuilt image, not a stale tag. Check the image ID before the export.
- [ ] Wrong password is rejected and the prompt returns.
- [ ] Correct password logs in, and the audit line shows `pam_oo7` in auth and session.
- [ ] `oo7-cli -s PASSWORD store` and `lookup` return the secret.
- [ ] `oo7-cli -s PASSWORD migrate login.keyring` prints `Migrated v0 keyring`.
- [ ] A wrong keyring secret returns `Incorrect secret or corrupted keyring data`.
- [ ] `oo7-portal` owns `org.freedesktop.impl.portal.desktop.oo7`.
- [ ] A no-password lookup is recorded as a known failure unless the helper was started first.
