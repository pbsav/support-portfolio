#!/usr/bin/env bash
# Execute from the lab root; optional inventory and extra ansible-playbook args.
set -euo pipefail
inventory="${1:-inventories/local/hosts.yml}"
if (( $# > 0 )); then shift; fi
mkdir -p artifacts
ansible-playbook -i "$inventory" playbook.yml "$@" | tee artifacts/converge.log
ANSIBLE_STDOUT_CALLBACK=ansible.posix.json \
  ansible-playbook -i "$inventory" playbook.yml "$@" > artifacts/second-run.json
python3 scripts/check-idempotency.py artifacts/second-run.json
ansible-playbook -i "$inventory" verify.yml "$@" | tee artifacts/verify.log
