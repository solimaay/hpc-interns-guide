#!/usr/bin/env bash
# inject-fault.sh - plant a practice problem on this machine, from the Linux course (days 1 to 5).
#
# One stand-alone file: copy it into the VM (for example to your home folder) and run it with bash.
# The problem is planted WITH sudo. You then investigate and fix it WITHOUT sudo, as your normal
# user: the problems live in your own files, processes and cron jobs. Exercises that really need
# sudo for the fix are marked [needs sudo] in the list and say so in their ticket.
#
#   sudo bash inject-fault.sh random      plant a random one that needs NO sudo to fix (name hidden)
#   sudo bash inject-fault.sh <name>      plant a named one (see: bash inject-fault.sh list)
#   bash inject-fault.sh list             the exercises, by course day              (no sudo)
#
#   bash inject-fault.sh --ticket         show the complaint again                  (no sudo)
#   bash inject-fault.sh --hint           a nudge in the right direction            (no sudo)
#   bash inject-fault.sh --check          is it fixed? exit 0 yes, 1 no, 2 none     (no sudo)
#   sudo bash inject-fault.sh --reveal    the cause and the fix (the answer key)
#   sudo bash inject-fault.sh --revert    undo the problem and clean up
#
# Works on Rocky/RHEL and Ubuntu/Debian VMs. Run it from your own account (sudo remembers who that is),
# on a throw-away VM only. It may install a missing helper package (acl, cron, chrony): internet needed.
# One problem at a time. Your work area is ~/fault-lab/<name>/.
set -u
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"   # started with 'sh script'? run it with bash

STATE="${HPC_LAB_STATE:-/var/lib/hpc-lab/fault}"
SELF="$(readlink -f "$0")"; CMD="bash $SELF"   # how to call this script again, from any folder
# Remember where the caller stands, then leave: if their folder was deleted (a reverted work
# area) every child process would print "getcwd: cannot access parent directories".
ORIG_PWD="${PWD:-}"; cd / 2>/dev/null
IS_ROOT=0; [ "$(id -u)" -eq 0 ] && IS_ROOT=1
# HPC_LAB_TEST is only for testing the script itself without root.
[ "$IS_ROOT" -eq 1 ] || [ -n "${HPC_LAB_TEST:-}" ] && CAN_PLANT=1 || CAN_PLANT=0

# Rocky/RHEL (dnf) or Ubuntu/Debian (apt): the package tool and service names differ.
if command -v apt-get >/dev/null 2>&1; then
  OS_FAMILY=debian; SVC_TIME=chrony;  SVC_CRON=cron;  TIME_CONF=/etc/chrony/chrony.conf
else
  OS_FAMILY=rhel;   SVC_TIME=chronyd; SVC_CRON=crond; TIME_CONF=/etc/chrony.conf
fi
pkg_installed() { if [ "$OS_FAMILY" = debian ]; then dpkg -s "$1" >/dev/null 2>&1; else rpm -q "$1" >/dev/null 2>&1; fi; }
pkg_remove()    { if [ "$OS_FAMILY" = debian ]; then DEBIAN_FRONTEND=noninteractive apt-get -y remove "$1" >/dev/null 2>&1; else dnf -y remove "$1" >/dev/null 2>&1; fi; }
pkg_install()   { if [ "$OS_FAMILY" = debian ]; then DEBIAN_FRONTEND=noninteractive apt-get -y install "$1" >/dev/null 2>&1; else dnf -y install "$1" >/dev/null 2>&1; fi; }
if [ "$OS_FAMILY" = debian ]; then PKG_HOW="sudo apt install tree; dpkg -s tree and dpkg -L tree to confirm"; PKG_TOOL="apt"
else PKG_HOW="sudo dnf install tree; rpm -q tree and rpm -ql tree to confirm"; PKG_TOOL="dnf"; fi

# name | day | chapters | needs sudo for the fix
SCENARIOS="
lost-errors|1|1|no
hidden-bloat|1|1|no
disk-full|1|1|no
dangling-link|1|2|no
too-many-files|1|2|no
log-hunt|2|3|no
bulk-sed|2|3|no
group-access|2|4|yes
locked-user|2|4|yes
exec-denied|3|5|no
open-777|3|5|no
acl-leak|3|5|no
ssh-modes|3|3 and 5|no
missing-tool|3|6|yes
cpu-hog|4|7|no
runaway-cron|4|7|no
crlf-script|4|8|no
unset-guard|4|8|no
service-failed|4|8|yes
"
names()  { echo "$SCENARIOS" | awk -F'|' 'NF==4 {print $1}'; }
field()  { echo "$SCENARIOS" | awk -F'|' -v n="$1" -v f="$2" '$1==n {print $f}'; }
exists() { names | grep -qx "$1"; }
fn()     { echo "${1//-/_}"; }
active() { cat "$STATE/active" 2>/dev/null; }

die()  { echo "inject-fault: $*" >&2; exit 1; }
# Make sure a command exists; install its package (as root) if it does not.
ensure_cmd() { command -v "$1" >/dev/null 2>&1 && return 0; echo "installing $2 ..." >&2; pkg_install "$2"; command -v "$1" >/dev/null 2>&1 || { echo "inject-fault: $1 is missing and could not be installed ($2). Check the internet connection and DNS (try: sudo apt-get update  or  sudo dnf makecache), then plant the exercise again." >&2; return 1; }; }
# Never delete anything unless the work area is exactly <home>/fault-lab/<name>.
safe_area() {
  case "$D" in *..*|*//*) return 1 ;; /?*/fault-lab/?*) [ -n "$UHOME" ] && [ "$UHOME" != / ] ;; *) return 1 ;; esac
}
# On a real (non-virtual) machine, ask before changing it: this tool is for throw-away VMs.
confirm_vm() {
  [ -n "${HPC_LAB_YES:-}" ] && return 0
  command -v systemd-detect-virt >/dev/null 2>&1 || return 0
  systemd-detect-virt -q 2>/dev/null && return 0
  echo "WARNING: this does not look like a virtual machine or container." >&2
  echo "This tool changes the machine on purpose (files, cron jobs, processes, and for some" >&2
  echo "exercises users, packages and services). Use a throw-away practice VM, never a real computer." >&2
  printf 'Type "yes" to go on anyway: ' >&2
  local a=""; read -r a || true
  [ "$a" = yes ] || die "cancelled. Nothing was changed."
}
none() { echo "No problem is planted on this node."; }

# ---- who is the learner, and where is their work area -----------------------
if [ -f "$STATE/user" ]; then LAB_USER="$(cat "$STATE/user")"; else LAB_USER="${HPC_LAB_USER:-${SUDO_USER:-}}"; fi
UHOME="${HPC_LAB_HOME:-}"; [ -z "$UHOME" ] && [ -n "$LAB_USER" ] && UHOME="$(getent passwd "$LAB_USER" | cut -d: -f6)"
WORK="$UHOME/fault-lab"
D=""   # the current scenario's folder, set by with_scenario

as_user() { if [ "$IS_ROOT" -eq 1 ]; then runuser -u "$LAB_USER" -- "$@"; else "$@"; fi; }
priv()    { if [ "$IS_ROOT" -eq 1 ]; then "$@"; else sudo -n "$@"; fi; }   # for checks that need root
with_scenario() { D="$WORK/$1"; }

# ============================================================================
# Each exercise has: ticket_X (the complaint), hint_X, solution_X, inject_X (as root),
# check_X (works without sudo), revert_X (extra cleanup; the work folder is removed anyway).
# ============================================================================

# ---- Day 1, chapter 1: redirection --------------------------------------------
ticket_lost_errors()   { echo "Overnight run: I ran ./run-sim.sh > results.txt in $D. The results are there, but the error messages scrolled past and are gone. Run it again so that the errors are saved too (in results.txt, or in a file errors.txt)."; }
hint_lost_errors()     { echo "Two output streams are numbered 1 and 2. '>' only redirects one of them."; }
solution_lost_errors() { echo "stderr (2) was not redirected. Run './run-sim.sh > results.txt 2>&1' (both in one file) or './run-sim.sh > results.txt 2> errors.txt'. Order matters: '2>&1' must come after '> file'."; }
inject_lost_errors() {
  mkdir -p "$D"
  cat > "$D/run-sim.sh" <<'EOF'
#!/bin/bash
echo "RESULT: step 1 converged"
echo "ERROR: step 2 failed to converge (code 3)" >&2
echo "RESULT: step 3 converged"
echo "ERROR: step 4 ran out of iterations (code 7)" >&2
EOF
  chmod +x "$D/run-sim.sh"
  "$D/run-sim.sh" > "$D/results.txt" 2>/dev/null
}
check_lost_errors() {
  [ "$D/results.txt" -nt "$STATE/planted" ] || return 1
  grep -q '^RESULT:' "$D/results.txt" || return 1
  grep -q '^ERROR:' "$D/results.txt" || { [ -s "$D/errors.txt" ] && grep -q '^ERROR:' "$D/errors.txt"; }
}

# ---- Day 1, chapter 1: what fills a folder ----------------------------------
ticket_hidden_bloat()   { echo "My project folder $D is limited to 20 MB and I cannot save any more files. 'ls' shows only a few small files. Please free the space, but do NOT delete data.csv or notes.txt."; }
hint_hidden_bloat()     { echo "ls hides names that start with a dot. du -sh with a sort shows where the megabytes are."; }
solution_hidden_bloat() { echo "Hidden folders .cache and .conda hold about 80 MB. Find them with 'du -sh .[!.]* * | sort -h' (or 'ls -la'), delete the cache files, keep data.csv and notes.txt."; }
inject_hidden_bloat() {
  mkdir -p "$D/.cache/pip" "$D/.conda/pkgs"
  echo "sample,1,2,3" > "$D/data.csv"; echo "my notes" > "$D/notes.txt"
  fallocate -l 45M "$D/.cache/pip/wheels.bin"; fallocate -l 35M "$D/.conda/pkgs/old-env.bin"
}
check_hidden_bloat() {
  [ -f "$D/data.csv" ] && [ -f "$D/notes.txt" ] && [ "$(du -sm "$D" | cut -f1)" -le 20 ]
}

# ---- Day 1, chapter 1: a full filesystem (a small disk is mounted at /data/app) ----
ticket_disk_full()   { echo "The analysis application cannot save its results: it reports 'No space left on device'. Nobody deleted anything. It writes under /data/app. (That disk is yours to clean: the files belong to you.)"; }
hint_disk_full()     { echo "df tells you which filesystem is full, du tells you where inside it. Look in the subfolders."; }
solution_disk_full() { echo "A large leftover file fills /data/app. 'df -h /data/app', then 'du -sh /data/app/*' and into logs/. Remove or truncate core.dump.tmp, confirm free space. The disk disappears at reboot."; }
inject_disk_full() {
  mkdir -p /data/app
  dd if=/dev/zero of="$STATE/diskfull.img" bs=1M count=64 status=none || return 1
  chmod 600 "$STATE/diskfull.img"
  mkfs.ext4 -q -F -m 0 "$STATE/diskfull.img" || return 1
  mount -o loop "$STATE/diskfull.img" /data/app || return 1
  mkdir -p /data/app/logs
  echo "mode: batch" > /data/app/config.yml
  fallocate -l 12M /data/app/logs/app-2026.log
  dd if=/dev/zero of=/data/app/logs/core.dump.tmp bs=1M status=none 2>/dev/null   # fills the rest
  chown -R "$LAB_USER": /data/app
}
check_disk_full()  { mountpoint -q /data/app && [ "$(df -Pk /data/app | awk 'NR==2{print $4}')" -gt 10240 ]; }
revert_disk_full() { umount /data/app 2>/dev/null; rmdir /data/app 2>/dev/null; rm -f "$STATE/diskfull.img"; }

# ---- Day 1, chapter 2: links --------------------------------------------------
ticket_dangling_link()   { echo "I cannot enter my scratch folder: 'cd $D/scratch' says 'No such file or directory', yet 'ls' still lists scratch. It worked last week, before the weekend clean-up."; }
hint_dangling_link()     { echo "ls -l shows what scratch really is, and what it points at. Does that target still exist?"; }
solution_dangling_link() { echo "scratch is a symbolic link whose target (purged/noura) was deleted. 'ls -l scratch' shows the target. Recreate it with 'mkdir -p purged/noura' (or replace the link with 'ln -sfn <real folder> scratch')."; }
inject_dangling_link() {
  mkdir -p "$D/purged/noura"
  touch "$D/purged/noura/run1.dat"
  ln -s purged/noura "$D/scratch"
  rm -rf "$D/purged/noura"
}
check_dangling_link() { [ -d "$D/scratch" ]; }

# ---- Day 1, chapter 2: many small files, archives ---------------------------
ticket_too_many_files()   { echo "The storage team complains that $D/spool holds thousands of tiny files and is using up the file (inode) quota. Pack the whole spool folder into one compressed archive called spool.tar.gz in $D, then remove the small files."; }
hint_too_many_files()     { echo "tar can create and compress in one step (c, z, f). Check the archive with tar -tzf before deleting anything."; }
solution_too_many_files() { echo "cd $D && tar -czf spool.tar.gz spool, verify with 'tar -tzf spool.tar.gz | wc -l', then 'rm -r spool' (or remove the files). df -i shows inode use."; }
inject_too_many_files() {
  mkdir -p "$D/spool"
  ( cd "$D/spool" && seq -w 1 3000 | sed 's/^/f/; s/$/.dat/' | xargs -n 500 touch )
}
check_too_many_files() {
  [ -s "$D/spool.tar.gz" ] || return 1
  [ "$(tar -tzf "$D/spool.tar.gz" 2>/dev/null | grep -c 'f[0-9]*\.dat$')" -ge 3000 ] || return 1
  [ "$(find "$D/spool" -type f 2>/dev/null | wc -l)" -lt 10 ]
}

# ---- Day 2, chapter 3: grep, sort, uniq -------------------------------------
ticket_log_hunt() {
  echo "A parameter sweep wrote 80 job logs to $D/logs. Some runs crashed with 'CUDA out of memory'. Find out (1) how many logs contain that message and (2) which ERROR line appears most often over all logs. Write both into $D/answers.txt, like this:"
  echo "    crashed=<number>"
  echo "    top_error=<the most frequent ERROR line, as it appears in the logs>"
}
hint_log_hunt()     { echo "grep -l lists files, wc -l counts lines. For frequency: grep | sort | uniq -c | sort -rn | head."; }
solution_log_hunt() { echo "crashed: grep -l 'CUDA out of memory' logs/*.out | wc -l.  top error: grep -h ERROR logs/*.out | sort | uniq -c | sort -rn | head -1."; }
inject_log_hunt() {
  mkdir -p "$D/logs"
  local i r t
  for i in $(seq -w 1 80); do
    {
      echo "job $i started"
      for t in 1 2 3 4; do
        r=$((RANDOM % 100))
        if   [ $r -lt 45 ]; then echo "ERROR: checkpoint write is slow"
        elif [ $r -lt 70 ]; then echo "ERROR: retrying connection to license server"
        elif [ $r -lt 85 ]; then echo "ERROR: input file has a trailing comma"
        else echo "ERROR: could not open /tmp/lockfile"; fi
        echo "step $t done"
      done
      [ $((RANDOM % 5)) -eq 0 ] && echo "RuntimeError: CUDA out of memory (tried to allocate 2.00 GiB)"
      echo "job $i finished"
    } > "$D/logs/job-$i.out"
  done
  printf 'crashed=\ntop_error=\n' > "$D/answers.txt"
}
check_log_hunt() {
  local n top got_n got_top
  n=$(grep -l 'CUDA out of memory' "$D"/logs/*.out | wc -l)
  top=$(grep -h '^ERROR' "$D"/logs/*.out | sort | uniq -c | sort -rn | head -1 | sed -E 's/^ *[0-9]+ //')
  got_n=$(sed -n 's/^crashed= *//p' "$D/answers.txt" 2>/dev/null | head -1 | tr -d ' ')
  got_top=$(sed -n 's/^top_error= *//p' "$D/answers.txt" 2>/dev/null | head -1)
  [ "$got_n" = "$n" ] && [ "$got_top" = "$top" ]
}

# ---- Day 2, chapter 3: sed for bulk edits -----------------------------------
ticket_bulk_sed()   { echo "Walltime must go from 24:00:00 to 48:00:00 in every job_*.sbatch in $D/jobs, today. Keep a .bak backup of every file you edit, and make sure no file still says 24:00:00 when you are done (a few were written differently)."; }
hint_bulk_sed()     { echo "sed -i.bak edits in place and keeps a copy. grep -l (or -L) lists the files that do (or do not) match."; }
solution_bulk_sed() { echo "sed -i.bak 's/--time=24:00:00/--time=48:00:00/' jobs/*.sbatch, then 'grep -l 24:00:00 jobs/*.sbatch' finds the files written as '-t 24:00:00'; fix those with sed too."; }
inject_bulk_sed() {
  mkdir -p "$D/jobs"
  local i f
  for i in $(seq -w 1 30); do
    f="$D/jobs/job_$i.sbatch"
    { echo "#!/bin/bash"; echo "#SBATCH --job-name=sweep-$i"
      case "$i" in 07|19|26) echo "#SBATCH -t 24:00:00";; *) echo "#SBATCH --time=24:00:00";; esac
      echo "srun ./model --seed $i"; } > "$f"
  done
}
check_bulk_sed() {
  ! grep -q '24:00:00' "$D"/jobs/*.sbatch 2>/dev/null || return 1
  [ "$(grep -l '48:00:00' "$D"/jobs/*.sbatch 2>/dev/null | wc -l)" -eq 30 ] || return 1
  [ "$(ls "$D"/jobs/*.bak 2>/dev/null | wc -l)" -ge 27 ]
}

# ---- Day 2, chapter 4: groups (needs sudo) ----------------------------------
ticket_group_access()   { echo "Sara joined the climate project today. Her account works, but 'ls /projects/climate' says 'Permission denied'. Fix her access without removing her from her other groups. NOTE: this exercise needs sudo."; }
hint_group_access()     { echo "Project access is group membership. Look at the folder's group, then at 'id sara'. One option letter keeps her other groups."; }
solution_group_access() { echo "sudo usermod -aG climate sara   (-a appends; without it her other groups would be replaced). She must log in again to get the new group."; }
inject_group_access() {
  getent group climate >/dev/null || groupadd climate
  getent group labteam >/dev/null || { groupadd labteam; touch "$STATE/labteam_created"; }
  id sara >/dev/null 2>&1 || useradd -m -G labteam sara
  mkdir -p /projects/climate
  chown root:climate /projects/climate; chmod 2770 /projects/climate
  echo "temperature series" > /projects/climate/readme.txt; chown root:climate /projects/climate/readme.txt
}
check_group_access() { id -nG sara 2>/dev/null | grep -qw climate && id -nG sara | grep -qw labteam; }
revert_group_access() { userdel -r sara 2>/dev/null; groupdel climate 2>/dev/null; [ -e "$STATE/labteam_created" ] && groupdel labteam 2>/dev/null; rm -rf /projects/climate; rmdir /projects 2>/dev/null; true; }

# ---- Day 2, chapter 4: locked account (needs sudo) --------------------------
ticket_locked_user()   { echo "bob cannot log in on this node, although he is sure his password is correct. NOTE: this exercise needs sudo."; }
hint_locked_user()     { echo "passwd -S bob and chage -l bob show the state of the account."; }
solution_locked_user() { echo "bob's account is locked and expired. 'sudo passwd -S bob' and 'sudo chage -l bob', then 'sudo usermod -U bob' and clear the expiry: 'sudo usermod -e \"\" bob'."; }
inject_locked_user() {
  if ! id bob >/dev/null 2>&1; then useradd -m bob && echo 'bob:Lab-Passw0rd' | chpasswd && touch "$STATE/bob_created"; fi
  usermod -L -e 1 bob
}
check_locked_user() {
  case "$(priv passwd -S bob 2>/dev/null | awk '{print $2}')" in PS|P) ;; *) return 1;; esac   # PS on Rocky, P on Ubuntu
   priv chage -l bob 2>/dev/null | grep 'Account expires' | grep -qi never
}
revert_locked_user() { if [ -e "$STATE/bob_created" ]; then userdel -r bob 2>/dev/null; else usermod -U -e "" bob; fi; }

# ---- Day 3, chapter 5: modes ------------------------------------------------
ticket_exec_denied()   { echo "My job script does not start: in $D, './run-job.sh' says 'Permission denied'. When I got past that, it complained that it could not read data.csv."; }
hint_exec_denied()     { echo "ls -l shows the mode of both files. chmod changes it: u+x adds execute for the owner."; }
solution_exec_denied() { echo "run-job.sh lacks the execute bit and data.csv has mode 000. 'chmod u+x run-job.sh' and 'chmod u+r data.csv' (or 640)."; }
inject_exec_denied() {
  mkdir -p "$D"
  cat > "$D/run-job.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
[ -r data.csv ] || { echo "cannot read data.csv"; exit 1; }
echo "job ok: $(wc -l < data.csv) rows"
EOF
  printf 'a,1\nb,2\nc,3\n' > "$D/data.csv"
  chmod 644 "$D/run-job.sh"; chmod 000 "$D/data.csv"
}
check_exec_denied() { as_user bash -c 'cd "$1" && ./run-job.sh' _ "$D" 2>/dev/null | grep -q '^job ok'; }

ticket_open_777()   { echo "Security audit: everybody on this node can read, change and delete the files in $D/project (somebody ran chmod 777). Close it so only the owner and the group have access, and so that new files created inside inherit the folder's group."; }
hint_open_777()     { echo "Three digits are owner, group, others. 'chmod -R o-rwx' removes everything for others. A special bit on a directory passes its group to new files."; }
solution_open_777() { echo "chmod -R o-rwx project   and   chmod 2770 project   (the 2 is the setgid bit). Verify with 'ls -ld project' (drwxrws---) and 'find project -perm /007'."; }
inject_open_777() {
  mkdir -p "$D/project/results"
  echo "a" > "$D/project/a.txt"; echo "b" > "$D/project/results/b.txt"
  chgrp -R "$(id -gn "$LAB_USER")" "$D/project"
  chmod -R 777 "$D/project"
}
check_open_777() {
  [ -d "$D/project" ] && [ -g "$D/project" ] || return 1
  [ -z "$(find "$D/project" -perm /007 2>/dev/null)" ] || return 1
  local m; m="$(stat -c %a "$D/project")"
  [ "${m: -2:1}" = 7 ]   # the group keeps read, write, enter
}

ticket_acl_leak()   { echo "An access review found that an external collaborator can read $D/results.h5 although he is not in the file's group. Remove his access (the file owner keeps access). Collaborator: $(cat "$STATE/collab" 2>/dev/null)."; }
hint_acl_leak()     { echo "A '+' at the end of the mode in ls -l means the file has an ACL. getfacl shows it; setfacl -x removes one entry, -b removes all."; }
solution_acl_leak() { echo "getfacl results.h5 shows 'user:<collaborator>:r--'. Remove it with 'setfacl -x u:<collaborator> results.h5' (or 'setfacl -b results.h5')."; }
inject_acl_leak() {
  ensure_cmd setfacl acl || return 1
  local c u; c=""
  for u in alice bob carol; do [ "$u" != "$LAB_USER" ] && id "$u" >/dev/null 2>&1 && { c="$u"; break; }; done
  [ -n "$c" ] || c=nobody   # no other lab account on this node
  echo "$c" > "$STATE/collab"; chmod 644 "$STATE/collab"
  mkdir -p "$D"
  head -c 1048576 /dev/urandom > "$D/results.h5"
  chown "$LAB_USER": "$D/results.h5"; chmod 640 "$D/results.h5"
  setfacl -m "u:$c:r" "$D/results.h5"
}
check_acl_leak() { ! getfacl -p "$D/results.h5" 2>/dev/null | grep -q "^user:$(cat "$STATE/collab"):"; }

ticket_ssh_modes()   { echo "Key-based login from the training folder $D (treat it as a home directory with a .ssh inside) is silently ignored: sshd says 'bad ownership or modes'. Fix the permissions so sshd would accept the keys. Do not recreate the keys."; }
hint_ssh_modes()     { echo "sshd wants the .ssh folder private (700), the private key and authorized_keys private (600), and a home that others cannot write to."; }
solution_ssh_modes() { echo "chmod 700 .ssh; chmod 600 .ssh/id_ed25519 .ssh/authorized_keys; chmod go-w <the home folder itself>."; }
inject_ssh_modes() {
  mkdir -p "$D/.ssh"
  ssh-keygen -q -t ed25519 -N '' -C fault-lab -f "$D/.ssh/id_ed25519"
  cp "$D/.ssh/id_ed25519.pub" "$D/.ssh/authorized_keys"
  chmod 777 "$D" "$D/.ssh"; chmod 666 "$D/.ssh/id_ed25519" "$D/.ssh/authorized_keys"
}
check_ssh_modes() {
  [ "$(stat -c %a "$D/.ssh")" = 700 ] && [ "$(stat -c %a "$D/.ssh/id_ed25519")" = 600 ] || return 1
  [ -z "$(find "$D/.ssh/authorized_keys" "$D" -maxdepth 0 -perm /022)" ]
}

# ---- Day 3, chapter 6: software (needs sudo) --------------------------------
ticket_missing_tool()   { echo "carol says the 'tree' command has disappeared from this node ('command not found'). Put it back. NOTE: this exercise needs sudo (and internet access for the package repository)."; }
hint_missing_tool()     { echo "Ask the package database whether it is installed ($PKG_TOOL has search and install commands)."; }
solution_missing_tool() { echo "The package was removed. $PKG_HOW."; }
inject_missing_tool() { command -v tree >/dev/null || pkg_install tree; pkg_remove tree; ! command -v tree >/dev/null; }
check_missing_tool()  { command -v tree >/dev/null && pkg_installed tree; }
revert_missing_tool() { command -v tree >/dev/null || pkg_install tree; }

# ---- Day 4, chapter 7: processes and cron -----------------------------------
ticket_cpu_hog()   { echo "This node has become very slow. Somebody (it may be you) left a worker running: its script is called sim-worker.sh. Find it with the process tools and stop it. A plain 'kill' may not be enough."; }
hint_cpu_hog()     { echo "ps aux --sort=-%cpu | head, or top. kill sends signal 15 (polite) by default; signal 9 cannot be ignored."; }
solution_cpu_hog() { echo "'ps aux --sort=-%cpu | head -5' shows sim-worker.sh at the top. The script ignores SIGTERM, so 'kill <PID>' does nothing; 'kill -9 <PID>' stops it."; }
inject_cpu_hog() {
  mkdir -p "$D"
  printf '#!/bin/bash\ntrap "" TERM\nwhile :; do :; done\n' > "$D/sim-worker.sh"
  chmod +x "$D/sim-worker.sh"
  as_user bash -c 'setsid nohup "$1" >/dev/null 2>&1 </dev/null &' _ "$D/sim-worker.sh"
  sleep 1; pgrep -f "$D/sim-worker.sh" >/dev/null
}
check_cpu_hog()  { ! pgrep -f "$D/sim-worker.sh" >/dev/null; }
revert_cpu_hog() { pkill -KILL -f "$D/sim-worker.sh" 2>/dev/null; true; }

CRON_TAG="# hpc-lab fault"
ticket_runaway_cron()   { echo "The file $D/tick.log keeps growing: a new line appears every minute, and nobody remembers setting that up. Stop it for good, so it does not come back, and leave any other scheduled jobs alone."; }
hint_runaway_cron()     { echo "Scheduled jobs for your user are listed by crontab -l and edited with crontab -e."; }
solution_runaway_cron() { echo "'crontab -l' shows the line that appends to tick.log every minute. Remove just that line with 'crontab -e' (not 'crontab -r' if other jobs exist)."; }
inject_runaway_cron() {
  ensure_cmd crontab "$([ "$OS_FAMILY" = debian ] && echo cron || echo cronie)" || return 1
  systemctl is-active --quiet "$SVC_CRON" || systemctl enable --now "$SVC_CRON" >/dev/null 2>&1
  mkdir -p "$D"
  { crontab -u "$LAB_USER" -l 2>/dev/null
    echo "* * * * * echo \"tick \$(date)\" >> $D/tick.log $CRON_TAG"; } | crontab -u "$LAB_USER" -
}
check_runaway_cron() {
  local cur
  if [ "$IS_ROOT" -eq 1 ]; then cur="$(crontab -u "$LAB_USER" -l 2>/dev/null)"; else cur="$(crontab -l 2>/dev/null)"; fi
  ! echo "$cur" | grep -q "fault-lab/runaway-cron/tick.log"
}
revert_runaway_cron() { crontab -u "$LAB_USER" -l 2>/dev/null | grep -vF "$CRON_TAG" | crontab -u "$LAB_USER" - 2>/dev/null; true; }

# ---- Day 4, chapter 8: scripts ----------------------------------------------
ticket_crlf_script()   { echo "The backup script was written on a Windows laptop and copied here. In $D, './backup.sh' fails with '/bin/bash^M: bad interpreter: No such file or directory'. Make it run (do not rewrite it from scratch)."; }
hint_crlf_script()     { echo "'cat -A backup.sh' shows invisible characters: lines should end with \$, not ^M\$. sed can delete the carriage return."; }
solution_crlf_script() { echo "Windows line endings (CR+LF). Convert with: sed -i 's/\\r\$//' backup.sh   (or dos2unix if installed). Then ./backup.sh prints 'backup ok'."; }
inject_crlf_script() {
  mkdir -p "$D"
  printf '#!/bin/bash\r\n# nightly backup\r\necho "backup ok"\r\n' > "$D/backup.sh"
  chmod +x "$D/backup.sh"
}
check_crlf_script() { ! grep -q $'\r' "$D/backup.sh" && as_user bash -c 'cd "$1" && ./backup.sh' _ "$D" 2>/dev/null | grep -q '^backup ok'; }

ticket_unset_guard()   { echo "Review request: $D/cleanup.sh runs before every job and contains 'rm -rf \"\$OUTDIR\"/*'. One day OUTDIR was not set. Change the script so it stops with an error when OUTDIR is empty or unset, but still cleans \$OUTDIR/* when it is set. Do NOT test it by running it with OUTDIR unset."; }
hint_unset_guard()     { echo "Expand the line by hand with an empty OUTDIR. Bash has a form of \${VAR...} that fails when VAR is empty, and a set option that makes unset variables errors."; }
solution_unset_guard() { echo "With OUTDIR empty the line becomes rm -rf /* . Use: rm -rf \"\${OUTDIR:?OUTDIR is not set}\"/*   or add 'set -u' near the top (or test with [ -n \"\$OUTDIR\" ] || exit 1)."; }
inject_unset_guard() {
  mkdir -p "$D"
  printf '#!/bin/bash\n# remove old results before a new run\nrm -rf "$OUTDIR"/*\necho "cleanup done"\n' > "$D/cleanup.sh"
  chmod +x "$D/cleanup.sh"
}
check_unset_guard() {
  # Safe: rm is replaced by a function that only prints its arguments.
  local unset_out set_out
  unset_out=$(as_user env -u OUTDIR bash -c 'rm(){ echo "RM $*"; }; export -f rm; bash "$1" 2>&1; echo "rc=$?"' _ "$D/cleanup.sh")
  set_out=$(as_user env OUTDIR=/tmp/fault-lab-demo bash -c 'rm(){ echo "RM $*"; }; export -f rm; bash "$1" 2>&1' _ "$D/cleanup.sh")
  echo "$unset_out" | grep -q '^RM ' && return 1
  echo "$unset_out" | grep -q '^rc=[1-9]' || return 1
  echo "$set_out" | grep -q '^RM -rf /tmp/fault-lab-demo/\*$'
}

# ---- Day 4, chapter 8: services and logs (needs sudo) -----------------------
ticket_service_failed()   { echo "This node's clock is drifting and time synchronization looks broken: 'chronyc' cannot talk to the daemon, and the service ($SVC_TIME) will not stay up. NOTE: this exercise needs sudo."; }
hint_service_failed()     { echo "systemctl status $SVC_TIME and journalctl -u $SVC_TIME say why it stops. The answer is a line in its configuration file."; }
solution_service_failed() { echo "$SVC_TIME fails on a configuration error. 'systemctl status $SVC_TIME' / 'journalctl -u $SVC_TIME' name the bad line in $TIME_CONF ('driftfle' should be 'driftfile'); fix it and 'sudo systemctl restart $SVC_TIME'."; }
inject_service_failed() {
  ensure_cmd chronyc chrony || return 1
  [ -f "$TIME_CONF" ] || { echo "inject-fault: $TIME_CONF not found" >&2; return 1; }
  cp -a "$TIME_CONF" "$STATE/chrony.conf.orig" || return 1
  systemctl enable --now "$SVC_TIME" >/dev/null 2>&1
  sed -i 's/^driftfile/driftfle/' "$TIME_CONF"
  grep -q '^driftfle' "$TIME_CONF" || return 1
  systemctl restart "$SVC_TIME" >/dev/null 2>&1
  return 0
}
check_service_failed()  { systemctl is-active --quiet "$SVC_TIME" && ! grep -q '^driftfle' "$TIME_CONF"; }
revert_service_failed() { cp -a "$STATE/chrony.conf.orig" "$TIME_CONF" && systemctl restart "$SVC_TIME"; }

# ============================================================================
# commands
# ============================================================================

show_list() {
  printf 'Exercises (Linux course). Plant one with: sudo %s <name>\n\n' "$CMD"
  printf '  %-15s %-4s %-9s %s\n' NAME DAY CHAPTER "FIX NEEDS SUDO?"
  local line n d c s
  while IFS='|' read -r n d c s; do
    [ -n "$n" ] || continue
    printf '  %-15s %-4s %-9s %s\n' "$n" "$d" "$c" "$([ "$s" = yes ] && echo 'YES - [needs sudo]' || echo 'no')"
  done <<< "$SCENARIOS"
  printf '\n"sudo %s random" picks one of the exercises that need no sudo to fix.\n' "$CMD"
}

need_active() { s="$(active)"; [ -n "$s" ] || { none; exit 2; }; with_scenario "$s"; }

case "${1:-}" in
  list|--list) show_list ;;

  --ticket)
    need_active
    echo "Ticket (your work area: $D)"; "ticket_$(fn "$s")" | fold -s -w 96 | sed 's/^/  | /'
    [ "$(field "$s" 4)" = yes ] && echo "  (this one needs sudo for the fix)" || echo "  (you can fix this without sudo)" ;;

  --hint)
    need_active; echo "Hint: $("hint_$(fn "$s")")" ;;

  --check)
    need_active
    if "check_$(fn "$s")"; then echo "FIXED: the problem is resolved."; exit 0; fi
    echo "NOT FIXED YET: the problem is still there."
    [ "$(field "$s" 4)" = no ] && [ "$IS_ROOT" -eq 1 ] && echo "(you ran this as root: the exercise is meant to be fixed as your normal user, without sudo)"
    [ "$(field "$s" 4)" = yes ] && [ "$IS_ROOT" -eq 0 ] && echo "(this check may need sudo: if it keeps failing, run: sudo $CMD --check)"
    exit 1 ;;

  --reveal)
    [ "$IS_ROOT" -eq 1 ] || die "the answer key needs sudo: sudo $CMD --reveal (try --hint first)"
    need_active
    echo "Planted problem: $s (course day $(field "$s" 2), chapter $(field "$s" 3))"
    echo "Needs sudo to fix: $(field "$s" 4)"
    echo "How to fix it:   $("solution_$(fn "$s")")" ;;

  --revert)
    [ "$CAN_PLANT" -eq 1 ] || die "reverting needs sudo: sudo $CMD --revert"
    s="$(active)"; [ -n "$s" ] || { none; exit 0; }
    with_scenario "$s"
    safe_area || die "refusing to clean up: the work area '$D' looks wrong. Check $STATE/user, then remove $STATE by hand if needed"
    if declare -F "revert_$(fn "$s")" >/dev/null; then "revert_$(fn "$s")" >/dev/null 2>&1; fi
    rm -rf "$D"; rmdir "$WORK" 2>/dev/null
    rm -rf "$STATE"
    echo "The node is back to normal."
    case "$ORIG_PWD/" in
      "$WORK"/*|"$D"/*) echo "Your terminal was inside the removed work area. Run:  cd ~" ;;
    esac ;;

  ""|-h|--help) sed -n '2,/^set -u/p' "$SELF" | sed '$d' ;;

  *)
    name="${1:-}"
    case "$name" in -*) die "unknown option '$name'. Help: $CMD --help" ;; esac
    [ "$#" -le 1 ] || die "give one exercise name only (or 'random'). List: $CMD list"
    [ "$name" = random ] || exists "$name" || die "unknown exercise '$name'. See: $CMD list"
    [ "$CAN_PLANT" -eq 1 ] || die "planting a problem needs sudo: sudo $CMD <name>   (list: $CMD list)"
    [ -n "$LAB_USER" ] && [ "$LAB_USER" != root ] && [ -n "$UHOME" ] \
      || die "run it from the learner's own account with sudo (not from a root shell), so I know whose files to use"
    [ -z "$(active)" ] || die "a problem is already planted. Fix it, or run: sudo $CMD --revert"
    if [ "$name" = random ]; then
      pool=(); for n in $(names); do [ "$(field "$n" 4)" = no ] && pool+=("$n"); done
      name="${pool[RANDOM % ${#pool[@]}]}"
    fi
    s="$name"; with_scenario "$s"
    safe_area || die "unsafe work area '$D'; the account's home folder looks wrong"
    confirm_vm
    mkdir -p "$STATE"; chmod 755 "$STATE"
    echo "$s" > "$STATE/active"; echo "$LAB_USER" > "$STATE/user"
    mkdir -p "$WORK"; chown "$LAB_USER": "$WORK" 2>/dev/null
    if ! "inject_$(fn "$s")" || ! touch "$STATE/planted"; then
      if declare -F "revert_$(fn "$s")" >/dev/null; then "revert_$(fn "$s")" >/dev/null 2>&1; fi
      rm -rf "$D" "$STATE"; die "could not plant the problem; the node was restored"
    fi
    chown -R "$LAB_USER": "$D" 2>/dev/null
    "ticket_$(fn "$s")" > "$STATE/ticket"; "hint_$(fn "$s")" > "$STATE/hint"
    "solution_$(fn "$s")" > "$STATE/solution"
    chmod 644 "$STATE/active" "$STATE/user" "$STATE/ticket" "$STATE/hint"; chmod 600 "$STATE/solution"
    echo "A problem has been planted. Here is the ticket you received:"
    echo
    "ticket_$(fn "$s")" | fold -s -w 96 | sed 's/^/  | /'
    echo
    if [ "$(field "$s" 4)" = yes ]; then
      echo "NOTE: this exercise needs sudo for the fix."
    else
      echo "You do NOT need sudo to fix this one. Work as your normal user."
    fi
    echo "Work area: $D   (go there:  cd $D)"
    echo "Check your progress (no sudo):  $CMD --check"
    echo "A nudge:                       $CMD --hint"
    echo "The ticket again:              $CMD --ticket" ;;
esac
