#!/usr/bin/env bash
# inject-combo.sh - plant a practice problem that needs BOTH courses: Linux and Python.
#
# One stand-alone file: copy it into the VM (for example to your home folder) and run it with bash.
# A Python program misbehaves because of something on the Linux side (cron, permissions, limits,
# links, pipes, processes ...), or a Linux problem is only solved by fixing the Python code. The
# problem is planted WITH sudo. You investigate and fix it WITHOUT sudo, as your normal user, in
# your own work area ~/combo-lab/<name>/. Every exercise says which Linux day and which Python
# chapter it needs: tell the script how far you are and it only gives you exercises you are ready for.
#
#   bash inject-combo.sh list                            all exercises, with the day + chapter each needs
#   bash inject-combo.sh list --linux 4 --python 3       only those open to you after Linux day 4, Python chapter 3
#   sudo bash inject-combo.sh random --linux 4 --python 3   plant a random one open to you (name hidden)
#   sudo bash inject-combo.sh <name>                     plant a named exercise
#
#   bash inject-combo.sh --ticket             show the complaint again                (no sudo)
#   bash inject-combo.sh --hint               a nudge in the right direction          (no sudo)
#   bash inject-combo.sh --check              is it fixed? exit 0 yes, 1 no, 2 none   (no sudo)
#   sudo bash inject-combo.sh --reveal        the cause and the fix (the answer key)
#   sudo bash inject-combo.sh --revert        undo the problem and clean up
#
# Works on Rocky/RHEL and Ubuntu/Debian VMs. Run it from your own account (sudo remembers who that
# is), on a throw-away VM only. It may install python3 (and python3-venv on Ubuntu): internet needed.
# One problem at a time. The check runs your fixed program on a SECOND, different data set too, so
# the answer must be a real fix: writing the expected output into the program does not pass.
set -u
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"   # started with 'sh script'? run it with bash

STATE="${HPC_LAB_STATE:-/var/lib/hpc-lab/combo}"
SELF="$(readlink -f "$0")"; CMD="bash $SELF"   # how to call this script again, from any folder
# Remember where the caller stands, then leave: if their folder was deleted (a reverted work
# area) every child process would print "getcwd: cannot access parent directories".
ORIG_PWD="${PWD:-}"; cd / 2>/dev/null
IS_ROOT=0; [ "$(id -u)" -eq 0 ] && IS_ROOT=1
# HPC_LAB_TEST is only for testing the script itself without root.
[ "$IS_ROOT" -eq 1 ] || [ -n "${HPC_LAB_TEST:-}" ] && CAN_PLANT=1 || CAN_PLANT=0

if command -v apt-get >/dev/null 2>&1; then OS_FAMILY=debian; else OS_FAMILY=rhel; fi
pkg_install() { if [ "$OS_FAMILY" = debian ]; then DEBIAN_FRONTEND=noninteractive apt-get -y install "$1" >/dev/null 2>&1; else dnf -y install "$1" >/dev/null 2>&1; fi; }

# name | Linux day | Python chapter | the program you fix | topic (the idea, not the answer)
SCENARIOS="
output-streams|1|3|compute.py|redirection and print
disk-filler|1|4|collector.py|disk space and temporary files
broken-data-link|1|4|report.py|symbolic links and file paths
stdin-pipe|2|4|mean.py|pipes and standard input
log-report|2|4|logreport.py|grep and Counter (build it)
output-perms|3|4|report.py|permissions and the os module
cron-env|4|2|nightly.sh|cron and virtual environments
shebang-python|4|2|tool.py|executable scripts
cpu-hog|4|3|spin.py|processes and loops
too-many-files-open|4|4|collect.py|open-file limits
memory-hog|4|3|stats.py|memory limits and lists
env-not-exported|4|4|job.sh|environment variables
"
chapter_title() {
  case "$1" in
    1) echo "Introduction to Python" ;;
    2) echo "Python tools and environment" ;;
    3) echo "Python basics and data handling" ;;
    4) echo "File handling, error handling and debugging" ;;
    5) echo "Introduction to libraries" ;;
    6) echo "Data analysis and visualization" ;;
    7) echo "HPC applications (parallel Python)" ;;
    *) echo "chapter $1" ;;
  esac
}
names()  { echo "$SCENARIOS" | awk -F'|' 'NF==5 {print $1}'; }
field()  { echo "$SCENARIOS" | awk -F'|' -v n="$1" -v f="$2" '$1==n {print $f}'; }
exists() { names | grep -qx "$1"; }
fn()     { echo "${1//-/_}"; }
active() { cat "$STATE/active" 2>/dev/null; }

die()  { echo "inject-combo: $*" >&2; exit 1; }
ensure_cmd() { command -v "$1" >/dev/null 2>&1 && return 0; echo "installing $2 ..." >&2; pkg_install "$2"; command -v "$1" >/dev/null 2>&1 || { echo "inject-combo: $1 is missing and could not be installed ($2). Check the internet connection and DNS, then plant the exercise again." >&2; return 1; }; }
# Never delete anything unless the work area is exactly <home>/combo-lab/<name>.
safe_area() {
  case "$D" in *..*|*//*) return 1 ;; /?*/combo-lab/?*) [ -n "$UHOME" ] && [ "$UHOME" != / ] ;; *) return 1 ;; esac
}
# On a real (non-virtual) machine, ask before changing it: this tool is for throw-away VMs.
confirm_vm() {
  [ -n "${HPC_LAB_YES:-}" ] && return 0
  command -v systemd-detect-virt >/dev/null 2>&1 || return 0
  systemd-detect-virt -q 2>/dev/null && return 0
  echo "WARNING: this does not look like a virtual machine or container." >&2
  echo "This tool changes the machine on purpose (files, and python3 packages). Use a throw-away" >&2
  echo "practice VM, never a real computer." >&2
  printf 'Type "yes" to go on anyway: ' >&2
  local a=""; read -r a || true
  [ "$a" = yes ] || die "cancelled. Nothing was changed."
}
none() { echo "No problem is planted on this node."; }

# ---- who is the learner, and where is their work area -----------------------
if [ -f "$STATE/user" ]; then LAB_USER="$(cat "$STATE/user")"; else LAB_USER="${HPC_LAB_USER:-${SUDO_USER:-}}"; fi
UHOME="${HPC_LAB_HOME:-}"; [ -z "$UHOME" ] && [ -n "$LAB_USER" ] && UHOME="$(getent passwd "$LAB_USER" | cut -d: -f6)"
WORK="$UHOME/combo-lab"
D=""   # the current exercise's folder
K=""   # the current exercise's function suffix (name with _ instead of -)

as_user() { if [ "$IS_ROOT" -eq 1 ]; then runuser -u "$LAB_USER" -- "$@"; else "$@"; fi; }
with_scenario() { D="$WORK/$1"; K="$(fn "$1")"; }

# ============================================================================
# How an exercise is built
#   good_X DIR     write the WORKING program (and helper files) into DIR
#   bug_X          set BUGFILE and BUG_OLD/BUG_NEW (text replaced to break it), or BUG_NEWFILE
#   files_X DIR V  write the DATA files for data set V (1 = yours, 2 = the check's second set)
#   ticket_ hint_ why_  the complaint, a nudge, and the cause
# The check copies your work folder, loads data set 1 and 2, runs your program and the working
# program on both, and compares the output. Exercises with special needs define their own
# inject_X / check_X instead.
# ============================================================================

# ---- test data: one small deterministic generator for every kind of input ----
pygen() {  # pygen DIR VARIANT KIND
  python3 - "$1" "$2" "$3" <<'PY'
import os, random, sys
d, v, kind = sys.argv[1], int(sys.argv[2]), sys.argv[3]
r = random.Random(1000 + v)
def w(name, text, enc="utf-8"):
    p = os.path.join(d, name)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding=enc, newline="") as f:
        f.write(text)
def floats(n, lo, hi): return [round(r.uniform(lo, hi), 1) for _ in range(n)]
def lines(xs): return "".join(str(x) + "\n" for x in xs)
if kind == "timings":
    t1 = 100 + 40 * v
    rows = ["cores,seconds"]
    for p in (1, 2, 4, 8, 16):
        rows.append("%d,%.1f" % (p, t1 if p == 1 else t1 / p * (1 + 0.05 * (p - 1))))
    w("timings.csv", "\n".join(rows) + "\n")
elif kind == "runtimes":  w("runtimes.txt", lines(floats(10 + 2 * v, 20, 400)))
elif kind == "results":   w("results.txt", lines(floats(12 + v, 1, 99)))
elif kind == "baseline":  w("baseline.txt", lines(floats(5 + v, 1, 50)))
elif kind == "temps":     w("temps.txt", lines(floats(5 + v, 30, 105)))
elif kind == "pairs":     w("pairs.txt", "".join("%d %d\n" % (r.randint(1, 99), r.randint(1, 99)) for _ in range(5 + v)))
elif kind == "numbers":   w("numbers.txt", lines([r.randint(1, 500) for _ in range(30 + 10 * v)]))
elif kind == "data":      w("data.txt", lines([r.randint(1, 500) for _ in range(8 + v)]))
elif kind == "durations": w("durations.txt", lines([r.choice([5, 45, 59, 60, 900, 3599, 3600, 90000]) for _ in range(8 + v)]))
elif kind == "readings":  w("data/readings.txt", lines(floats(9 + v, 10, 40)))
elif kind == "history":   w("history.log", "run\n" * (2 + v))
elif kind == "users":
    names = ["alice", "bob", "carol", "dina", "emad", "farah"]
    jobs = ["sim", "train", "post", "mesh"]
    w("users.txt", "".join("%s %s%d\n" % (names[i], r.choice(jobs), r.randint(1, 9)) for i in range(3 + v)))
elif kind == "words":
    pool = "node queue job slurm node cpu node queue gpu job node mpi".split()
    w("words.txt", " ".join(r.choice(pool) for _ in range(60 + 10 * v)) + "\n")
elif kind == "jobs_txt":
    states = ["COMPLETED", "FAILED", "COMPLETED", "FAILED", "TIMEOUT", "FAILED"]
    rows = ["%d %s" % (2000 + i, states[(i + v) % len(states)]) for i in range(9 + v)]
    rows.insert(3, "")                      # a blank line in the middle
    rows[-1] = "%d FAILED" % (2000 + 9 + v) # and a failure after it
    w("jobs.txt", "\n".join(rows) + "\n")
elif kind == "joblog":
    states = ["COMPLETED", "FAILED", "COMPLETED", "TIMEOUT"]
    rows = ["# generated by the scheduler"]
    for i in range(6 + v):
        rows.append("%d %s %d" % (1000 + i, states[(i + v) % 4], r.randint(5, 900)))
    rows.insert(4, "")
    w("jobs.log", "\n".join(rows) + "\n")
elif kind == "students":
    names = ["Zo\u00eb", "\u00c5sa", "Omar", "Li", "Noura", "Ren\u00e9", "Hana"]
    rows = ["name,score"] + ["%s,%d" % (names[i], r.randint(50, 100)) for i in range(4 + v)]
    w("students.csv", "\ufeff" + "\n".join(rows) + "\n")
elif kind == "scorescsv":
    names = ["Ali", "Mona", "Sam", "Laila", "Tariq", "Dana", "Yusuf"]
    rows = ["name,score"] + ["%s,%d" % (names[i], r.randint(40, 100)) for i in range(4 + v)]
    w("scores.csv", "\n".join(rows) + "\n")
elif kind == "grades":
    courses = ["linux", "python", "slurm"]
    names = ["Ali", "Mona", "Sam", "Laila", "Tariq", "Dana"]
    rows = ["name;course;grade"] + ["%s;%s;%d" % (names[i % 6], courses[(i + v) % 3], r.randint(50, 100)) for i in range(8 + 2 * v)]
    w("grades.csv", "\n".join(rows) + "\n")
elif kind == "joblimit":
    rows = ["job%02d %d" % (i, r.randint(300, 3000)) for i in range(10 + v)]
    for i in (2, 5, 7 + v): rows[i] = "job%02d %d" % (i, r.randint(4000, 9000))
    w("jobs.txt", "\n".join(rows) + "\n")
elif kind == "manyfiles":
    n = 100 + 30 * v
    names = ["f%03d.txt" % i for i in range(n)]
    w("files.txt", "\n".join(names) + "\n")
    for nm in names: w("data/" + nm, "x" * r.randint(50, 200))
elif kind == "size":      w("size.txt", "%d\n" % (9000000 + 1000000 * (v - 1)))
elif kind == "logs":
    n = 40 + 10 * v
    idx = list(range(n)); r.shuffle(idx)
    ncuda = 8 + 2 * v                      # a different number of crashes in each data set
    cuda, heavy, light = set(idx[:ncuda]), set(idx[ncuda:ncuda + 8]), set(idx[ncuda + 8:ncuda + 12])
    top, other = (("ERROR: license server timeout", "ERROR: input file missing") if v == 1
                  else ("ERROR: input file missing", "ERROR: license server timeout"))
    for i in range(n):
        L = ["INFO job %d started" % i, "INFO step 1 ok", "INFO step 2 ok"]
        if i in cuda: L.append("ERROR: CUDA out of memory")
        if i in heavy: L += [top] * 3                       # 24 lines: clearly the most frequent
        if i in light: L.append(other)
        L.append("INFO job %d finished" % i)
        w("logs/job-%02d.out" % i, "\n".join(L) + "\n")
else:
    sys.exit("pygen: unknown kind " + kind)
PY
}
gen() { files_for "$1" "$2"; [ "$IS_ROOT" -eq 1 ] && chown -R "$LAB_USER": "$1" 2>/dev/null; return 0; }
files_for() { if declare -F "files_$K" >/dev/null; then "files_$K" "$1" "$2"; fi; }

# ---- Linux day 1 / Python chapter 3: redirection meets print --------------------------------
ticket_output_streams() { echo "The monitoring team greps errors.txt for problems. I run 'python3 compute.py > results.txt 2> errors.txt' in $D, but errors.txt stays EMPTY and the ERROR lines end up inside results.txt. Fix compute.py so the ERROR lines go to the error stream (stream 2) and only the RESULT lines go to the normal output (stream 1)."; }
hint_output_streams()   { echo "print() writes to stdout unless you tell it otherwise: look at its file= option and at the sys module. Test with: python3 compute.py > /dev/null  (you should then still SEE the errors)."; }
why_output_streams()    { echo "The error messages were printed to stdout, so '2>' never saw them. Python's print() needs file=sys.stderr for stream 2."; }
showerr_output_streams() { :; }
files_output_streams()  { pygen "$1" "$2" joblimit; }
good_output_streams() {
  cat > "$1/compute.py" <<'EOF'
import sys

for line in open('jobs.txt'):
    job, secs = line.split()
    if int(secs) > 3600:
        print(f"ERROR: job {job} ran {secs}s, over the 3600s limit", file=sys.stderr)
    else:
        print(f"RESULT: job {job} ok ({secs}s)")
EOF
}
bug_output_streams() { BUGFILE=compute.py; BUG_OLD=(', file=sys.stderr)'); BUG_NEW=(')'); }

# ---- Linux day 1 / Python chapter 4: disk space meets file handling ---------------------------
ticket_disk_filler() { echo "My project folder $D is limited to 2 MB for the spool/ folder, and it holds about 30 MB of old temporary files (tmp-*.dat) because collector.py never cleans up after itself. Two jobs: (1) free the space in spool/, (2) fix collector.py so it removes each temporary file when it is done with it. After a run, spool/ must hold no files."; }
hint_disk_filler()   { echo "du -sh spool shows the size, ls spool | head shows the files. In Python, the os module can delete a file: look at what the loop does with 'tmp' after using it."; }
why_disk_filler()    { echo "The program creates a temp file for every input line and never removes it, so the spool grows with every run. Add os.remove(tmp) after the file is used, and delete the old leftovers."; }
files_disk_filler()  { pygen "$1" "$2" numbers; rm -rf "$1/spool"; }
extra_disk_filler()  { mkdir -p "$1/spool"; local i; for i in $(seq 1 30); do head -c 1048576 /dev/zero > "$1/spool/tmp-old-$i.dat"; done; }
good_disk_filler() {
  cat > "$1/collector.py" <<'EOF'
import os

os.makedirs('spool', exist_ok=True)
total = 0
for line in open('numbers.txt'):
    tmp = os.path.join('spool', 'tmp-' + line.strip() + '.dat')
    with open(tmp, 'w') as f:
        f.write(line * 1000)
    total += os.path.getsize(tmp)
    os.remove(tmp)
print('processed bytes:', total)
EOF
}
bug_disk_filler() { BUGFILE=collector.py; BUG_OLD=($'    os.remove(tmp)\n'); BUG_NEW=(''); }
check_disk_filler() {
  local mb; mb="$(du -sm "$D/spool" 2>/dev/null | cut -f1)"
  [ "${mb:-99}" -le 2 ] || { CHECK_NOTE="spool/ still holds ${mb:-?} MB (limit 2 MB): free the old tmp files first."; return 1; }
  check_generic
}
after_disk_filler() { [ "$(find "$1/spool" -type f 2>/dev/null | wc -l)" -eq 0 ] || { CHECK_NOTE="the program leaves temporary files in spool/ after it runs."; return 1; }; }

# ---- Linux day 1 / Python chapter 4: links meet file paths ------------------------------------
ticket_broken_data_link() { echo "report.py ($D) reads latest/data/readings.txt, where 'latest' should always be a link to the NEWEST run folder under runs/. Now it stops with FileNotFoundError, although runs/ holds data. The newest run (run-3) was purged, so 'latest' must point to the newest run that still exists. Fix it without changing report.py."; }
hint_broken_data_link()   { echo "ls -l shows where the link points. Does that target exist? ls runs/ shows what does. ln -sfn target linkname replaces a link."; }
why_broken_data_link()    { echo "'latest' is a symbolic link to runs/run-3, which was deleted, so it dangles. Point it at runs/run-2."; }
solution_broken_data_link() { echo "ln -sfn runs/run-2 latest   (check: ls -l latest; python3 report.py)"; }
inject_broken_data_link() {
  ensure_cmd python3 python3 || return 1
  mkdir -p "$D/runs"
  pygen "$D/runs/run-1" 1 readings; pygen "$D/runs/run-2" 2 readings
  ln -s runs/run-3 "$D/latest"
  cat > "$D/report.py" <<'EOF'
values = [float(x) for x in open('latest/data/readings.txt').read().split()]
print(f"latest run: {len(values)} readings, mean {sum(values) / len(values):.2f}")
EOF
}
check_broken_data_link() {
  [ "$(readlink -f "$D/latest")" = "$D/runs/run-2" ] || { CHECK_NOTE="'latest' does not point to the newest run that exists (runs/run-2)."; return 1; }
  local got want
  got="$(as_user bash -c 'cd "$1" && timeout 20 python3 report.py </dev/null 2>&1' _ "$D")"
  want="$(python3 -c 'import sys; v=[float(x) for x in open(sys.argv[1]).read().split()]; print(f"latest run: {len(v)} readings, mean {sum(v)/len(v):.2f}")' "$D/runs/run-2/data/readings.txt")"
  [ "$got" = "$want" ] || { CHECK_NOTE="python3 report.py printed: $(echo "$got" | tail -n 1)"; return 1; }
}

# ---- Linux day 2 / Python chapter 4: pipes meet sys.stdin ---------------------------------------
ticket_stdin_pipe() { echo "pipe.sh ($D) sorts data.txt and pipes it into mean.py: 'sort -n data.txt | python3 mean.py'. It should print the count and the mean, but mean.py dies with an IndexError. Fix mean.py so it works as the last step of a pipeline. Do not change pipe.sh."; }
hint_stdin_pipe()   { echo "A program at the end of a pipe gets its data on standard input, not as a file name. In Python, standard input is sys.stdin, and you can loop over it like a file."; }
why_stdin_pipe()    { echo "mean.py tried to open sys.argv[1] (a file name argument that the pipe never supplies). Read from sys.stdin instead."; }
files_stdin_pipe()  { pygen "$1" "$2" data; }
cmd_stdin_pipe()    { echo "bash pipe.sh"; }
good_stdin_pipe() {
  cat > "$1/pipe.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
sort -n data.txt | python3 mean.py
EOF
  cat > "$1/mean.py" <<'EOF'
import sys

values = [float(line) for line in sys.stdin]
print(f"count={len(values)} mean={sum(values) / len(values):.2f}")
EOF
}
bug_stdin_pipe() { BUGFILE=mean.py; BUG_OLD=('for line in sys.stdin'); BUG_NEW=('for line in open(sys.argv[1])'); }

# ---- Linux day 2 / Python chapter 4: grep meets Python (build it yourself) ------------------------
ticket_log_report() { echo "Build exercise. $D/logs holds the job logs of a parameter sweep. Write logreport.py (a stub is there) that, run from $D, prints exactly two lines:  crashed=<number of logs containing 'CUDA out of memory'>  and  top_error=<the ERROR line that appears most often over all logs, as it appears in the logs>. Cross-check your numbers with the shell: grep -l ... | wc -l  and  grep -h ERROR ... | sort | uniq -c | sort -rn | head -1. The check runs your program on a second set of logs, too."; }
hint_log_report()   { echo "In Python: glob.glob('logs/*.out') lists the files, 'text in line' tests a substring, collections.Counter counts and most_common(1) gives the top one."; }
why_log_report()    { echo "Same task as the Linux log-hunt exercise, solved with Python: glob, read each file, count with a Counter."; }
files_log_report()  { pygen "$1" "$2" logs; }
good_log_report() {
  cat > "$1/logreport.py" <<'EOF'
import glob
from collections import Counter

crashed = 0
errors = Counter()
for path in sorted(glob.glob('logs/*.out')):
    text = open(path).read()
    if 'CUDA out of memory' in text:
        crashed += 1
    for line in text.splitlines():
        if line.startswith('ERROR'):
            errors[line] += 1
print(f"crashed={crashed}")
print(f"top_error={errors.most_common(1)[0][0]}")
EOF
}
bug_log_report() {
  BUGFILE=logreport.py
  BUG_NEWFILE="$(cat <<'EOF'
# TODO: print two lines:
#   crashed=<number of logs that contain 'CUDA out of memory'>
#   top_error=<the ERROR line that appears most often over all logs>
print("not implemented yet")
EOF
)"
}
solution_log_report() { local t; t="$(mktemp -d)"; good_log_report "$t"; echo "One possible logreport.py:"; sed 's/^/           /' "$t/logreport.py"; rm -rf "$t"; }

# ---- Linux day 3 / Python chapter 4: permissions meet the os module -------------------------------
ticket_output_perms() { echo "Security audit: report.py ($D) writes out/report.txt, and the audit found both out/ and out/report.txt writable by EVERYONE (ls -ld out; ls -l out). Required: nobody outside the owner's group may access them at all (no permissions for 'others'), and group members may only read. Fix the existing folder and file now, AND fix report.py so it never creates them that way again."; }
hint_output_perms()   { echo "chmod fixes what exists. In Python, os.makedirs(path, mode=0o750) and os.chmod(path, 0o640) set permissions: they are the same octal numbers you use with chmod."; }
why_output_perms()    { echo "report.py asked for mode 0o777 (folder) and 0o666 (file): everyone may write. Use 0o750 and 0o640, and chmod the existing items too."; }
solution_output_perms() { echo "chmod 750 out; chmod 640 out/report.txt; in report.py change 0o777 to 0o750 and 0o666 to 0o640."; }
files_output_perms()  { pygen "$1" "$2" data; }
good_output_perms() {
  cat > "$1/report.py" <<'EOF'
import os

values = [int(x) for x in open('data.txt').read().split()]
os.makedirs('out', mode=0o750, exist_ok=True)
path = 'out/report.txt'
with open(path, 'w') as f:
    f.write(f"count={len(values)} total={sum(values)}\n")
os.chmod(path, 0o640)
print('report written')
EOF
}
bug_output_perms() { BUGFILE=report.py; BUG_OLD=('mode=0o750' '0o640'); BUG_NEW=('mode=0o777' '0o666'); }
extra_output_perms() { mkdir -p "$1/out"; echo "old report" > "$1/out/report.txt"; chmod 777 "$1/out"; chmod 666 "$1/out/report.txt"; }
check_output_perms() {
  local p m
  for p in "$D/out" "$D/out/report.txt"; do
    m="$(stat -c %a "$p" 2>/dev/null)" || { CHECK_NOTE="$p is missing: run the program once."; return 1; }
    [ $((8#$m & 7)) -eq 0 ] && [ $((8#$m & 8#020)) -eq 0 ] || { CHECK_NOTE="$p has mode $m: others must have no access and the group may only read (for example 750 and 640)."; return 1; }
  done
  check_generic
}
after_output_perms() {  # the program, started from a clean folder, must create safe permissions itself
  rm -rf "$1/out" 2>/dev/null; run_main "$1" >/dev/null
  local p m
  for p in "$1/out" "$1/out/report.txt"; do
    m="$(stat -c %a "$p" 2>/dev/null)" || { CHECK_NOTE="the program did not create $p."; return 1; }
    [ $((8#$m & 7)) -eq 0 ] && [ $((8#$m & 8#020)) -eq 0 ] || { CHECK_NOTE="a fresh run of the program still creates $p with mode $m. Fix the program, not only the files."; return 1; }
  done
}

# ---- Linux day 4 / Python chapter 2: cron meets virtual environments -----------------------------
ticket_cron_env() { echo "The nightly job ($D/nightly.sh) works when I run it by hand, but cron's run fails: see cron.log. crontab.txt holds the line I put into crontab -e. Cron starts jobs from my HOME folder with only PATH=/usr/bin:/bin and no activated environment. Make the job work when started that way. (The check simulates cron with exactly that environment, so you do not need to wait for it.)"; }
hint_cron_env()   { echo "cat cron.log. Then ask: which folder is the job in when cron starts it, and which python3 does it find? The program needs the packages of the .venv here."; }
why_cron_env()    { echo "cron runs with the HOME folder as current folder and a minimal environment: the script's relative paths do not resolve and python3 is the system one, without the labstats package from .venv."; }
solution_cron_env() { echo "In nightly.sh: cd \"\$(dirname \"\$0\")\" and source .venv/bin/activate (or call .venv/bin/python3 summarize.py) before python3 summarize.py. Test it like cron: env -i HOME=\$HOME PATH=/usr/bin:/bin /bin/sh -c 'cd; <full path to>/nightly.sh'."; }
cron_run() {  # cron_run COMMAND: run a crontab command the way cron does (HOME as folder, minimal environment)
  as_user env -i HOME="$UHOME" LOGNAME="$LAB_USER" SHELL=/bin/sh PATH=/usr/bin:/bin \
    /bin/sh -c 'cd "$HOME" && timeout 30 /bin/sh -c "$1" </dev/null' _ "$1"
}
inject_cron_env() {
  ensure_cmd python3 python3 || return 1
  python3 -c 'import venv, ensurepip' 2>/dev/null || pkg_install python3-venv
  as_user mkdir -p "$D" || return 1
  as_user python3 -m venv --without-pip "$D/.venv" || { echo "inject-combo: could not create a virtual environment (python3-venv missing?)" >&2; return 1; }
  local sp; sp="$(as_user "$D/.venv/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')" || return 1
  cat > "$sp/labstats.py" <<'EOF'
def summarize(values):
    return f"n={len(values)} mean={sum(values) / len(values):.2f}"
EOF
  pygen "$D" 1 runtimes
  cat > "$D/summarize.py" <<'EOF'
import os
from labstats import summarize

values = [float(x) for x in open('runtimes.txt').read().split()]
os.makedirs('out', exist_ok=True)
with open('out/summary.txt', 'w') as f:
    f.write(summarize(values) + "\n")
EOF
  printf '#!/bin/bash\npython3 summarize.py\n' > "$D/nightly.sh"; chmod +x "$D/nightly.sh"
  echo "0 2 * * * $D/nightly.sh >> $D/cron.log 2>&1" > "$D/crontab.txt"
  chown -R "$LAB_USER": "$D"
  cron_run "$(cut -d' ' -f6- "$D/crontab.txt")" >/dev/null 2>&1   # leaves the real error in cron.log
  return 0
}
check_cron_env() {
  local cmd want
  cmd="$(grep -v '^#' "$D/crontab.txt" | head -n 1 | cut -d' ' -f6-)"
  [ -n "$cmd" ] || { CHECK_NOTE="crontab.txt has no job line any more."; return 1; }
  rm -f "$D/out/summary.txt"
  cron_run "$cmd" >/dev/null 2>&1
  want="$(python3 -c 'import sys; v=[float(x) for x in open(sys.argv[1]).read().split()]; print(f"n={len(v)} mean={sum(v)/len(v):.2f}")' "$D/runtimes.txt")"
  [ "$(cat "$D/out/summary.txt" 2>/dev/null)" = "$want" ] || { CHECK_NOTE="started the way cron starts it, the job still does not write out/summary.txt correctly. Look at the end of cron.log (it is appended to on every run)."; return 1; }
}

# ---- Linux day 4 / Python chapter 2: executable scripts ---------------------------------------------
ticket_shebang_python() { echo "tool.py ($D) is meant to be started like a command: ./tool.py (it prints the count and the total of numbers.txt). It does not start. Fix it step by step, reading each message, until './tool.py' works. Do not just run it with 'python3 tool.py': the point is that it runs as a program."; }
hint_shebang_python()   { echo "Three separate things can stop a script: the permission to execute (ls -l), invisible Windows line endings (cat -A tool.py), and the program named on the first line (#!). Python 2 is long gone: the program is called python3."; }
why_shebang_python()    { echo "tool.py has no execute permission, Windows (CR+LF) line endings, and a #! line that names python2, which does not exist here."; }
solution_shebang_python() { echo "chmod u+x tool.py; sed -i 's/\\r\$//' tool.py (or dos2unix); change the first line to #!/usr/bin/env python3. Then ./tool.py works."; }
files_shebang_python()  { pygen "$1" "$2" numbers; }
cmd_shebang_python()    { echo "./tool.py"; }
good_shebang_python() {
  cat > "$1/tool.py" <<'EOF'
#!/usr/bin/env python3
numbers = [int(x) for x in open('numbers.txt').read().split()]
print(f"count={len(numbers)} total={sum(numbers)}")
EOF
  chmod +x "$1/tool.py"
}
bug_shebang_python() { BUGFILE=tool.py; BUG_OLD=('#!/usr/bin/env python3'); BUG_NEW=('#!/usr/bin/env python2'); }
postbug_shebang_python() { sed -i 's/$/\r/' "$1/tool.py"; chmod 644 "$1/tool.py"; }

# ---- Linux day 4 / Python chapter 3: processes meet loops ---------------------------------------------
ticket_cpu_hog() { echo "This machine has become slow: the load is high. Something of mine is burning a CPU core. Find the process (top or ps), stop it, then find out WHY it never ends by reading its program, spin.py in $D, and fix the program so that it finishes by itself and prints its result. (The check wants: no such process running, and a program that finishes.)"; }
hint_cpu_hog()   { echo "top (press q to leave) or ps aux --sort=-%cpu | head. kill PID stops it politely. Then read the while condition in spin.py: can n ever be exactly 100 when it grows by 3?"; }
why_cpu_hog()    { echo "'while n != 100' with n growing by 3 skips 100 (99, 102 ...) and never stops. The right condition is n < 100."; }
files_cpu_hog()  { :; }
good_cpu_hog() {
  cat > "$1/spin.py" <<'EOF'
n = 0
steps = 0
while n < 100:
    n += 3
    steps += 1
print(f"reached {n} in {steps} steps")
EOF
}
bug_cpu_hog() { BUGFILE=spin.py; BUG_OLD=('while n < 100:'); BUG_NEW=('while n != 100:'); }
extra_cpu_hog() {
  chown -R "$LAB_USER": "$1"
  # the outer redirections matter: the background shell must not keep our output pipe open
  as_user bash -c 'cd "$1" && nohup setsid python3 spin.py >/dev/null 2>&1 </dev/null &' _ "$1" >/dev/null 2>&1 </dev/null
  sleep 1
}
revert_cpu_hog() { pkill -u "$LAB_USER" -f 'python3 spin\.py' 2>/dev/null; return 0; }
check_cpu_hog() {
  if pgrep -u "$LAB_USER" -f 'python3 spin\.py' >/dev/null 2>&1; then CHECK_NOTE="the runaway process is still running (find it with top or ps, then kill it)."; return 1; fi
  RUN_TMO=5; check_generic
}

# ---- Linux day 4 / Python chapter 4: limits meet closing files --------------------------------------------
ticket_too_many_files_open() { echo "run.sh ($D) starts collect.py, which adds up the sizes of the files listed in files.txt. It stops with \"OSError: [Errno 24] Too many open files\". The limit of 50 open files per process is set by run.sh on purpose (the cluster has such a limit), so do NOT raise it. Fix collect.py instead. (bash run.sh to test.)"; }
hint_too_many_files_open()   { echo "'ulimit -n' shows the limit. Look at what the loop does with every file it opens: does anything ever close them? The 'with' statement closes a file for you."; }
why_too_many_files_open()    { echo "The program keeps every opened file in a list and never closes them, so it hits the per-process limit of 50 open files. Use 'with open(...)' so each file is closed after reading."; }
files_too_many_files_open()  { pygen "$1" "$2" manyfiles; }
cmd_too_many_files_open()    { echo "bash run.sh"; }
good_too_many_files_open() {
  cat > "$1/collect.py" <<'EOF'
total = 0
for name in open('files.txt').read().split():
    with open('data/' + name) as f:
        total += len(f.read())
print('total characters:', total)
EOF
  cat > "$1/run.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
ulimit -n 50
python3 collect.py
EOF
}
bug_too_many_files_open() {
  BUGFILE=collect.py
  BUG_OLD=('total = 0' $'    with open(\'data/\' + name) as f:\n        total += len(f.read())')
  BUG_NEW=($'total = 0\nhandles = []' $'    f = open(\'data/\' + name)\n    handles.append(f)\n    total += len(f.read())')
}
check_too_many_files_open() { grep -q 'ulimit -n 50' "$D/run.sh" 2>/dev/null || { CHECK_NOTE="run.sh must keep its 'ulimit -n 50' line: fix the program, not the limit."; return 1; }; check_generic; }

# ---- Linux day 4 / Python chapter 3: memory meets lists ---------------------------------------------------
ticket_memory_hog() { echo "run.sh ($D) runs stats.py with a memory limit of 250 MB (ulimit -v 250000, set by the cluster: do NOT raise it). stats.py adds up the squares of the numbers 0 to n-1 (n is in size.txt) and dies with MemoryError. The machine has plenty of memory, so the program is wasting it. Fix stats.py so it fits in the limit and prints the same result. (bash run.sh to test; free -m and ps can show memory use.)"; }
hint_memory_hog()   { echo "A list of nine million numbers keeps every number in memory at once. Does sum() really need the list, or can it take the numbers one at a time (a generator expression, without square brackets)?"; }
why_memory_hog()    { echo "The program builds a list of all n squares before adding them up. sum() can consume a generator expression: no list, almost no memory."; }
files_memory_hog()  { pygen "$1" "$2" size; }
cmd_memory_hog()    { echo "bash run.sh"; }
good_memory_hog() {
  cat > "$1/stats.py" <<'EOF'
n = int(open('size.txt').read())
total = sum(i * i for i in range(n))
print(f"n={n} sum of squares={total}")
EOF
  cat > "$1/run.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
ulimit -v 250000
python3 stats.py
EOF
}
bug_memory_hog() { BUGFILE=stats.py; BUG_OLD=('total = sum(i * i for i in range(n))'); BUG_NEW=($'squares = [i * i for i in range(n)]\ntotal = sum(squares)'); }
check_memory_hog() { grep -q 'ulimit -v 250000' "$D/run.sh" 2>/dev/null || { CHECK_NOTE="run.sh must keep its 'ulimit -v 250000' line: fix the program, not the limit."; return 1; }; check_generic; }

# ---- Linux day 4 / Python chapter 4: shell variables meet os.environ ---------------------------------------
ticket_env_not_exported() { echo "job.sh ($D) sets DATA_DIR and starts analyze.py, which reads its data from \$DATA_DIR. The program fails with KeyError: 'DATA_DIR', although job.sh clearly sets it. Fix it. (bash job.sh to test.)"; }
hint_env_not_exported()   { echo "A shell variable belongs to the shell only. What must you do so that programs started by the shell (like python3) also see it? Compare: env | grep DATA_DIR."; }
why_env_not_exported()    { echo "DATA_DIR was set but not exported, so the child process python3 did not inherit it. Use 'export DATA_DIR=...'."; }
files_env_not_exported()  { pygen "$1" "$2" readings; }
cmd_env_not_exported()    { echo "bash job.sh"; }
good_env_not_exported() {
  cat > "$1/job.sh" <<'EOF'
#!/bin/bash
cd "$(dirname "$0")"
export DATA_DIR="$PWD/data"
python3 analyze.py
EOF
  cat > "$1/analyze.py" <<'EOF'
import os

path = os.path.join(os.environ['DATA_DIR'], 'readings.txt')
values = [float(x) for x in open(path).read().split()]
print(f"{len(values)} readings, mean {sum(values) / len(values):.2f}")
EOF
}
bug_env_not_exported() { BUGFILE=job.sh; BUG_OLD=('export DATA_DIR='); BUG_NEW=('DATA_DIR='); }

# ============================================================================
# the generic machinery
# ============================================================================
RUN_TMO=20

load_bug() { BUGFILE=; BUG_OLD=(); BUG_NEW=(); BUG_NEWFILE=; if declare -F "bug_$K" >/dev/null; then "bug_$K"; fi; return 0; }
# Write the broken program: working program, then the planted bug.
apply_bug() {  # apply_bug DIR
  load_bug || return 1
  [ -n "$BUGFILE" ] || return 0
  local f="$1/$BUGFILE" s i
  if [ -n "$BUG_NEWFILE" ]; then printf '%s\n' "$BUG_NEWFILE" > "$f"; return 0; fi
  s="$(cat "$f")"
  for i in "${!BUG_OLD[@]}"; do
    case "$s" in *"${BUG_OLD[$i]}"*) ;; *) echo "inject-combo: internal error, bug text not found in $BUGFILE" >&2; return 1 ;; esac
    s="${s/"${BUG_OLD[$i]}"/"${BUG_NEW[$i]}"}"
  done
  printf '%s\n' "$s" > "$f"
}

inject_generic() {
  ensure_cmd python3 python3 || return 1
  mkdir -p "$D"
  "good_$K" "$D" && apply_bug "$D" || return 1
  if declare -F "postbug_$K" >/dev/null; then "postbug_$K" "$D" || return 1; fi
  files_for "$D" 1 || return 1
  if declare -F "extra_$K" >/dev/null; then "extra_$K" "$D" || return 1; fi
  return 0
}

# Run a command as the learner, with a time limit and no keyboard; print its output and exit code.
RUNNER='cd "$1" || exit 99; shift
ef=$(mktemp); out=$(timeout "${TMO:-20}" env PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1 "$@" </dev/null 2>"$ef"); rc=$?
printf "%s\nrc=%s\n" "$out" "$rc"
[ -n "$SHOWERR" ] && { echo "--- stderr ---"; cat "$ef"; }
rm -f "$ef"'
run_main() {  # run_main DIR
  local cmd se=""
  if declare -F "cmd_$K" >/dev/null; then cmd="$("cmd_$K")"; else cmd="python3 $(field "$name_" 4)"; fi
  declare -F "showerr_$K" >/dev/null && se=1
  as_user env SHOWERR="$se" TMO="$RUN_TMO" bash -c "$RUNNER" _ "$1" $cmd
}

check_generic() {
  local v T R got want
  for v in 1 2; do
    T="$(as_user mktemp -d)" || return 1; R="$(as_user mktemp -d)" || return 1
    as_user cp -a "$D/." "$T/"
    gen "$T" "$v"
    "good_$K" "$R"; gen "$R" "$v"
    [ "$IS_ROOT" -eq 1 ] && chown -R "$LAB_USER": "$R"
    got="$(run_main "$T")"; want="$(run_main "$R")"
    if [ "$got" != "$want" ]; then
      if [ "$v" = 1 ]; then
        CHECK_NOTE="your program gave:
$(echo "$got" | head -n 8 | sed 's/^/    /')
  it should give something like this (your data may differ in the numbers):
$(echo "$want" | head -n 8 | sed 's/^/    /')"
      else
        CHECK_NOTE="it works on your data but not on a second, different data set: fix the logic itself, do not hard-code the answer."
      fi
      as_user rm -rf "$T" "$R"; return 1
    fi
    case "$want" in *rc=0*) ;; *) CHECK_NOTE="internal error: the reference program failed"; as_user rm -rf "$T" "$R"; return 1 ;; esac
    if declare -F "after_$K" >/dev/null && ! "after_$K" "$T" "$R"; then as_user rm -rf "$T" "$R"; return 1; fi
    as_user rm -rf "$T" "$R"
  done
  return 0
}

run_inject() { if declare -F "inject_$K" >/dev/null; then "inject_$K"; else inject_generic; fi; }
run_check()  { CHECK_NOTE=""; RUN_TMO=20; if declare -F "check_$K" >/dev/null; then "check_$K"; else check_generic; fi; }
run_revert() { if declare -F "revert_$K" >/dev/null; then "revert_$K" >/dev/null 2>&1; fi; return 0; }
show_solution() {
  echo "Cause: $("why_$K")"
  if declare -F "solution_$K" >/dev/null; then echo "Fix:   $("solution_$K")"; return; fi
  load_bug
  if [ -n "$BUGFILE" ] && [ -z "$BUG_NEWFILE" ]; then
    local i; echo "Fix:   in $BUGFILE"
    for i in "${!BUG_OLD[@]}"; do
      if [ -z "${BUG_NEW[$i]}" ]; then echo "         delete:"; echo "${BUG_OLD[$i]}" | sed 's/^/           /'
      else echo "         change:"; echo "${BUG_NEW[$i]}" | sed 's/^/           /'; echo "         into:"; echo "${BUG_OLD[$i]}" | sed 's/^/           /'; fi
    done
  fi
}

# ============================================================================
# commands
# ============================================================================
FL=""; FP=""
parse_filter() {  # parse_filter ARGS...  (--linux DAY, --python CHAPTER: what you have learned so far)
  FL=""; FP=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --linux|--python)
        [ "$#" -ge 2 ] || die "$1 needs a number, for example: $1 3"
        case "$2" in ''|*[!0-9]*) die "$1 needs a number, for example: $1 3" ;; esac
        if [ "$1" = --linux ]; then FL="$2"; else FP="$2"; fi; shift 2 ;;
      *) die "unknown option '$1'. Use --linux DAY and/or --python CHAPTER (what you have covered so far)" ;;
    esac
  done
}
in_filter() {  # an exercise is open to you when you have reached its Linux day AND its Python chapter
  if [ -n "$FL" ] && [ "$(field "$1" 2)" -gt "$FL" ]; then return 1; fi
  if [ -n "$FP" ] && [ "$(field "$1" 3)" -gt "$FP" ]; then return 1; fi
  return 0
}
filtered_names() { local n; for n in $(names); do in_filter "$n" && echo "$n"; done; }

show_list() {
  printf 'Combined Linux + Python exercises. Each needs a Linux day AND a Python chapter.\n'
  printf 'Plant one with: sudo %s <name>\n\n' "$CMD"
  printf '  %-21s %-9s %-9s %-15s %s\n' NAME "LINUX-DAY" "PY-CHAPTER" PROGRAM TOPIC
  local n shown=0
  for n in $(filtered_names); do
    printf '  %-21s %-9s %-9s %-15s %s\n' "$n" "$(field "$n" 2)" "$(field "$n" 3)" "$(field "$n" 4)" "$(field "$n" 5)"
    shown=$((shown + 1))
  done
  [ "$shown" -gt 0 ] || echo "  (nothing is open yet for that Linux day and Python chapter)"
  printf '\nAll of them are fixed without sudo. Example: "sudo %s random --linux 4 --python 3" plants a random one that you have the skills for.\n' "$CMD"
}

need_active() { s="$(active)"; [ -n "$s" ] || { none; exit 2; }; with_scenario "$s"; }
needs_line() { echo "needs: Linux day $(field "$1" 2), Python chapter $(field "$1" 3) ($(chapter_title "$(field "$1" 3)"))"; }

case "${1:-}" in
  list|--list) shift; parse_filter "$@"; show_list ;;

  --ticket)
    need_active
    echo "Ticket - $(needs_line "$s")"
    echo "(topic: $(field "$s" 5); your work area: $D)"
    "ticket_$K" | fold -s -w 96 | sed 's/^/  | /'
    echo "  (you fix this without sudo)" ;;

  --hint)
    need_active; echo "Hint: $("hint_$K")" ;;

  --check)
    need_active; name_="$s"
    if run_check; then echo "FIXED: the problem is resolved."; exit 0; fi
    echo "NOT FIXED YET."
    [ -n "$CHECK_NOTE" ] && echo "  $CHECK_NOTE"
    [ "$IS_ROOT" -eq 1 ] && echo "(you ran this as root: the exercise is meant to be fixed as your normal user, without sudo)"
    exit 1 ;;

  --reveal)
    [ "$IS_ROOT" -eq 1 ] || die "the answer key needs sudo: sudo $CMD --reveal (try --hint first)"
    need_active
    echo "Planted problem: $s ($(needs_line "$s"))"
    show_solution ;;

  --revert)
    [ "$CAN_PLANT" -eq 1 ] || die "reverting needs sudo: sudo $CMD --revert"
    s="$(active)"; [ -n "$s" ] || { none; exit 0; }
    with_scenario "$s"
    safe_area || die "refusing to clean up: the work area '$D' looks wrong. Check $STATE/user, then remove $STATE by hand if needed"
    run_revert
    rm -rf "$D"; rmdir "$WORK" 2>/dev/null
    rm -rf "$STATE"
    echo "The node is back to normal."
    case "$ORIG_PWD/" in
      "$WORK"/*|"$D"/*) echo "Your terminal was inside the removed work area. Run:  cd ~" ;;
    esac ;;

  ""|-h|--help) sed -n '2,/^set -u/p' "$SELF" | sed '$d' ;;

  *)
    name="${1:-}"; shift
    case "$name" in -*) die "unknown option '$name'. Help: $CMD --help" ;; esac
    if [ "$name" = random ]; then parse_filter "$@"
    else
      [ "$#" -eq 0 ] || die "give one exercise name only (or 'random'). List: $CMD list"
      exists "$name" || die "unknown exercise '$name'. See: $CMD list"
    fi
    [ "$CAN_PLANT" -eq 1 ] || die "planting a problem needs sudo: sudo $CMD <name>   (list: $CMD list)"
    [ -n "$LAB_USER" ] && [ "$LAB_USER" != root ] && [ -n "$UHOME" ] \
      || die "run it from the learner's own account with sudo (not from a root shell), so I know whose files to use"
    [ -z "$(active)" ] || die "a problem is already planted. Fix it, or run: sudo $CMD --revert"
    if [ "$name" = random ]; then
      pool=($(filtered_names))
      [ "${#pool[@]}" -gt 0 ] || die "nothing is open for that Linux day and Python chapter yet. See: $CMD list"
      name="${pool[RANDOM % ${#pool[@]}]}"
    fi
    s="$name"; with_scenario "$s"
    safe_area || die "unsafe work area '$D'; the account's home folder looks wrong"
    confirm_vm
    mkdir -p "$STATE"; chmod 755 "$STATE"
    echo "$s" > "$STATE/active"; echo "$LAB_USER" > "$STATE/user"
    mkdir -p "$WORK"; chown "$LAB_USER": "$WORK" 2>/dev/null
    name_="$s"
    if ! run_inject || ! touch "$STATE/planted"; then
      run_revert; rm -rf "$D" "$STATE"; die "could not plant the problem; the node was restored"
    fi
    chown -R "$LAB_USER": "$D" 2>/dev/null
    "ticket_$K" > "$STATE/ticket"; "hint_$K" > "$STATE/hint"
    chmod 644 "$STATE/active" "$STATE/user" "$STATE/ticket" "$STATE/hint"
    echo "A problem has been planted. Here is the ticket you received:"
    echo
    echo "  $(needs_line "$s")"
    "ticket_$K" | fold -s -w 96 | sed 's/^/  | /'
    echo
    echo "You do NOT need sudo to fix this one. Work as your normal user."
    echo "Work area: $D   (go there:  cd $D)"
    echo "Check your progress (no sudo):  $CMD --check"
    echo "A nudge:                       $CMD --hint"
    echo "The ticket again:              $CMD --ticket" ;;
esac
