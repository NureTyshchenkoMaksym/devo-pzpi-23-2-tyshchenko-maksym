#!/usr/bin/env bash
# Run only against a dedicated Debian 13 VM.
set -Eeuo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
inventory="${LAB4_INVENTORY:-inventory.ini}"
for cmd in ansible ansible-playbook; do
  command -v "$cmd" >/dev/null || { echo "$cmd not installed"; exit 1; }
done
export ANSIBLE_NOCOLOR=1 ANSIBLE_STDOUT_CALLBACK=default
mkdir -p evidence-local
run() {
  local log=$1; shift
  printf '\n$ '; printf '%q ' "$@"; printf '\n'
  "$@" 2>&1 | tee "evidence-local/$log.txt"
}
run ping ansible all -i "$inventory" -m ping
run disk ansible webservers -i "$inventory" -m command -a "df -h"
run kernel ansible webservers -i "$inventory" -m command -a "uname -r"
run syntax ansible-playbook -i "$inventory" site.yml --syntax-check
run dry-run ansible-playbook -i "$inventory" site.yml --check --diff "$@"
run apply-first ansible-playbook -i "$inventory" site.yml "$@"
run apply-second ansible-playbook -i "$inventory" site.yml "$@"
# Check per-host PLAY RECAP in the second real run, not fabricated counts.
awk '
  /PLAY RECAP/ { recap=1; next }
  recap && /changed=[0-9]+/ {
    n++
    if ($0 !~ /changed=0([[:space:]]|$)/ ||
        $0 !~ /unreachable=0([[:space:]]|$)/ ||
        $0 !~ /failed=0([[:space:]]|$)/) bad=1
  }
  END {
    if (!n || bad) {
      print "FAIL: second run did not prove changed=0 for all hosts."
      exit 1
    }
    print "PASS: second PLAY RECAP shows changed=0 for all hosts."
  }
' evidence-local/apply-second.txt
