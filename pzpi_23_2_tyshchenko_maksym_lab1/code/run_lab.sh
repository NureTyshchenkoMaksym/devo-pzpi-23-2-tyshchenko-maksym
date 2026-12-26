#!/usr/bin/env bash
# Laboratory 1: use only on a disposable Debian 12 VM or container.
set -Eeuo pipefail
export LC_ALL=C
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
usage() {
    cat <<'HELP'
Usage: run_lab.sh [--demo] [--lab-dir PATH] [--output PATH]
  Default: full mode (root/sudo required), LAB_DIR is the invoking user's ~/devops_lab.
  --demo: unprivileged CLI demonstration; skips system user/group and chown.
  --lab-dir: absolute path to a NEW lab directory (must not already exist).
  --output: directory for text evidence (default ./evidence-local).
HELP
}
demo=0
lab_dir=
output_dir="$PWD/evidence-local"
while (($#)); do
    case "$1" in
        --demo) demo=1; shift ;;
        --lab-dir) lab_dir=${2:?Missing path}; shift 2 ;;
        --output) output_dir=${2:?Missing path}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
if (( !demo && EUID != 0 )); then
    echo "Full mode needs root: sudo bash code/run_lab.sh" >&2
    exit 1
fi
if [[ -z $lab_dir ]]; then
    if (( demo )); then
        lab_dir="$(mktemp -d)/devops_lab"
    else
        caller_home=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
        [[ -n $caller_home ]] || { echo "Could not resolve caller home" >&2; exit 1; }
        lab_dir="$caller_home/devops_lab"
    fi
fi
[[ $lab_dir = /* ]] || { echo "--lab-dir must be absolute" >&2; exit 2; }
[[ ! -e $lab_dir && ! -L $lab_dir ]] || { echo "Refusing to overwrite existing $lab_dir" >&2; exit 1; }
mkdir -p "$output_dir"
output_dir=$(realpath "$output_dir")
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill -TERM "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
run() {
    printf '$'; printf ' %q' "$@"; printf '\n'
    "$@"
}
section() { printf '\n=== %s ===\n' "$1"; }

{
    section "Environment"
    run grep -E '^(PRETTY_NAME|VERSION_CODENAME)=' /etc/os-release
    run id
    printf 'Mode: %s\n' "$([[ $demo == 1 ]] && echo 'unprivileged demonstration' || echo 'full')"
    section "1. File system and text"
    run mkdir -p "$lab_dir"/{app,logs,config}
    printf '$ cat > %s/config/app.conf <<EOF\n' "$lab_dir"
    cat > "$lab_dir/config/app.conf" <<'CONF'
ENVIRONMENT=production
PORT=8080
LOG_LEVEL=debug
MAX_CONNECTIONS=100
CONF
    run cat "$lab_dir/config/app.conf"
    run grep -E 'debug|production' "$lab_dir/config/app.conf"
    run cp "$lab_dir/config/app.conf" "$lab_dir/app/app.conf.bak"
    run touch "$lab_dir/logs/app.log" "$lab_dir/logs/timestamp.log"
    run ln -s "$lab_dir/logs/app.log" "$lab_dir/app.log"
    run ls -l "$lab_dir"
    run readlink "$lab_dir/app.log"
    run cmp "$lab_dir/config/app.conf" "$lab_dir/app/app.conf.bak"
    [[ -L $lab_dir/app.log && -f $lab_dir/app.log ]]
    echo "Backup and symlink: PASS"
} 2>&1 | tee "$output_dir/01-files.txt"

{
    section "2. Users, groups and permissions"
    if (( demo )); then
        echo "SKIPPED: groupadd, useradd, usermod, chown require root."
        echo "Testing chmod on the current user's own directory."
    else
        if ! getent group devops_team >/dev/null; then
            run groupadd --system devops_team
        else
            echo "Group devops_team already exists."
        fi
        if ! id devuser >/dev/null 2>&1; then
            run useradd -m -s /bin/bash devuser
        else
            echo "User devuser already exists; verify it belongs to the lab."
        fi
        run usermod -aG devops_team devuser
        run id devuser
        run getent passwd devuser
        run chown -R devuser:devops_team "$lab_dir"
        [[ $(stat -c '%U:%G' "$lab_dir") == devuser:devops_team ]]
    fi
    run chmod 750 "$lab_dir"
    run stat -c '%A %a %U:%G %n' "$lab_dir"
    run chmod u=rwx,g=rx,o= "$lab_dir"
    run stat -c '%A %a %U:%G %n' "$lab_dir"
    [[ $(stat -c '%a' "$lab_dir") == 750 ]]
    echo "Numeric and symbolic permissions: PASS"
} 2>&1 | tee "$output_dir/02-permissions.txt"

# Keep the PID in the main shell, not inside a piped subshell.
section "3. Processes"
bash "$script_dir/timestamp.sh" "$lab_dir/logs/timestamp.log" &
pid=$!
{
    printf '$ bash code/timestamp.sh "%s/logs/timestamp.log" &\n' "$lab_dir"
    printf '$ echo $!\n%s\n' "$pid"
    printf '$ ps aux | awk -v pid=%s '\''NR==1 || $2==pid'\''\n' "$pid"
    ps aux | awk -v pid="$pid" 'NR==1 || $2==pid'
    sleep 11
    run cat "$lab_dir/logs/timestamp.log"
    [[ $(wc -l < "$lab_dir/logs/timestamp.log") -ge 3 ]]
    printf '$ top -b -n 1 -o %%MEM -w 100\n'
    top -b -n 1 -o %MEM -w 100 > "$output_dir/top.txt"
    sed -n '1,18p' "$output_dir/top.txt"
} 2>&1 | tee "$output_dir/03-processes.txt"
{
    run kill -TERM "$pid"
    wait "$pid" 2>/dev/null || true
    if ps -p "$pid" -o pid= >/dev/null; then
        printf 'Process still exists; inspect before using SIGKILL.\n' >&2
        exit 1
    fi
    printf 'Process %s stopped after SIGTERM: PASS\n' "$pid"
} > "$output_dir/04-stop.txt" 2>&1
cat "$output_dir/04-stop.txt"
pid=

{
    section "4. System logs and pipelines"
    printf '$ { journalctl -u ssh.service --no-pager -o short-iso;\n'
    printf '    journalctl -p err --no-pager -o short-iso; } | sort -u | tail -n 20\n'
    if command -v journalctl >/dev/null; then
        if { journalctl -u ssh.service --no-pager -o short-iso; journalctl -p err --no-pager -o short-iso; } 2>"$output_dir/journal-errors.txt" |
            sed '/^-- No entries --$/d' | sort -u | tail -n 20 > "$output_dir/journal.txt"; then
            if [[ -s "$output_dir/journal.txt" ]]; then
                cat "$output_dir/journal.txt"
            else
                echo "No matching entries available to this session."
            fi
        else
            echo "Journal query failed or was not accessible."
        fi
        if [[ -s "$output_dir/journal-errors.txt" ]]; then
            cat "$output_dir/journal-errors.txt"
        fi
    else
        echo "journalctl not installed; use a Debian 12 VM with systemd."
    fi
    printf '$ find /etc -type f -name '\''*.conf'\'' | wc -l\n'
    if find /etc -type f -name '*.conf' 2>"$output_dir/find-errors.txt" | wc -l; then
        echo "Count complete for accessible /etc tree."
    else
        echo "Count is partial because find reported errors:"
        cat "$output_dir/find-errors.txt"
    fi
} 2>&1 | tee "$output_dir/05-logs.txt"
printf '\nEvidence: %s\nLab directory: %s\n' "$output_dir" "$lab_dir"
