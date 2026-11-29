#!/usr/bin/env bash
# Disposable CI runner only: exercise real password authentication over local connection.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]] || { echo 'Only run on disposable GitHub Actions VM'; exit 1; }
ansible_bin=$(command -v ansible-playbook)
test_dir=$(mktemp -d)
test_user=ansiblelabcheck
cleanup() {
  sudo rm -f /etc/sudoers.d/ansible-lab-password-test
  sudo userdel -r "$test_user" 2>/dev/null || true
  rm -rf "$test_dir"
}
trap cleanup EXIT
sudo useradd --create-home --shell /bin/bash "$test_user"
password=$(openssl rand -hex 24)
printf '%s:%s\n' "$test_user" "$password" | sudo chpasswd
printf '%s ALL=(ALL:ALL) ALL\n' "$test_user" | sudo tee /etc/sudoers.d/ansible-lab-password-test >/dev/null
sudo chmod 0440 /etc/sudoers.d/ansible-lab-password-test
sudo visudo -cf /etc/sudoers.d/ansible-lab-password-test
chmod 0755 "$test_dir"
cp tasks/become.yml "$test_dir/become.yml"
cat > "$test_dir/test.yml" <<'YAML'
---
- name: Verify password-based sudo detection on Ubuntu 26
  hosts: localhost
  connection: local
  gather_facts: false
  become: true
  vars:
    ansible_become_password: "{{ lookup('ansible.builtin.env', 'LAB_SUDO_PASSWORD') }}"
    ansible_python_interpreter: /usr/bin/python3
  tasks:
    - name: Select compatible sudo before privileged commands
      ansible.builtin.import_tasks: become.yml
    - name: Require classic sudo on Ubuntu 26 test VM
      ansible.builtin.assert:
        that: ansible_become_exe == '/usr/bin/sudo.ws'
    - name: Read effective UID through password-protected sudo
      ansible.builtin.command: /usr/bin/id -u
      register: lab_uid
      changed_when: false
    - name: Require root privileges
      ansible.builtin.assert:
        that: lab_uid.stdout == '0'
YAML
chmod 0644 "$test_dir/"*.yml
cd "$test_dir"
sudo -u "$test_user" env LAB_SUDO_PASSWORD="$password" "$ansible_bin" -i localhost, test.yml
echo 'PASS: classic sudo detected and password authentication succeeded'
