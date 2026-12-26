#!/usr/bin/env bash
set -Eeuo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
bash -n code/run-ansible.sh
echo "Bash syntax: PASS"
python="${LAB4_PYTHON:-/usr/bin/python3}"
"$python" tests/test_config.py
if command -v ansible-playbook >/dev/null; then
  ansible-playbook -i inventory.ini site.yml --syntax-check
else
  echo "Ansible CLI absent: native syntax-check not executed."
fi
if command -v terraform >/dev/null; then
  terraform -chdir=terraform fmt -check
  echo "Terraform fmt: PASS; init/validate/plan/apply not run by this script."
else
  echo "Terraform CLI absent: native fmt/validate not executed."
fi
if ! command -v nginx >/dev/null; then
  echo "Nginx binary absent: nginx -t and actual service tests not executed."
fi
if ! command -v docker >/dev/null; then
  echo "Docker CLI absent: Docker provisioning not executed."
fi
