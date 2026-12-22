#!/bin/sh
# Run as the desktop user, just like the GigaAM client playbook.
set -eu

if ! command -v whispers >/dev/null; then
    if ! command -v yay >/dev/null; then
        echo 'Install yay or whispers-bin, then rerun desktop-sync -u.' >&2
        exit 1
    fi
    yay -S --needed --noconfirm --answerdiff=None --answeredit=None whispers-bin
fi

# Whispers pastes with a virtual keyboard. Grant only this UID access to
# uinput, not the input group (which can also read physical keyboards).
if [ ! -r /dev/uinput ] || [ ! -w /dev/uinput ]; then
    uid=$(id -u)
    echo "Enabling Whispers paste via /dev/uinput for UID $uid"
    sudo modprobe uinput
    echo uinput | sudo tee /etc/modules-load.d/whispers-uinput.conf >/dev/null
    printf 'ACTION=="add|change", SUBSYSTEM=="misc", KERNEL=="uinput", RUN+="/usr/bin/setfacl -m u:%s:rw /dev/uinput"\n' "$uid" |
        sudo tee "/etc/udev/rules.d/91-whispers-$uid.rules" >/dev/null
    sudo udevadm control --reload-rules
    sudo udevadm trigger --action=change --subsystem-match=misc --sysname-match=uinput --settle
    if [ ! -r /dev/uinput ] || [ ! -w /dev/uinput ]; then
        echo 'Whispers cannot access /dev/uinput after reloading udev rules.' >&2
        exit 1
    fi
fi

repo="$HOME/Documents/ansible-playbooks"
for file in playbooks/gigaam/client.yaml hosts .ansible_pass; do
    if [ ! -f "$repo/$file" ]; then
        echo "Skipping remote dictation: missing $repo/$file. Restore it and rerun desktop-sync -u." >&2
        exit 0
    fi
done
cd "$repo"
ansible-playbook -i hosts --vault-password-file=.ansible_pass playbooks/gigaam/client.yaml
