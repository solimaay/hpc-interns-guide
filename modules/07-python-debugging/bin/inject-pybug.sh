#!/usr/bin/env bash
# inject-pybug.sh - plant a Python practice problem (a bug to find and fix), from the Python course.
#
# One stand-alone file: copy it into the VM (for example to your home folder) and run it with bash.
# The problem is planted WITH sudo. You then debug and fix it WITHOUT sudo, as your normal user:
# the bugs live in small Python programs in your own work area, ~/py-lab/<name>/.
# Every exercise belongs to a chapter of the Python course: work on the chapter you are on now.
#
#   bash inject-pybug.sh list                 the exercises, by chapter               (no sudo)
#   bash inject-pybug.sh list --chapter 3     only the exercises of chapter 3         (no sudo)
#   sudo bash inject-pybug.sh random --chapter 3    plant a random one of chapter 3 (name hidden)
#   sudo bash inject-pybug.sh random --upto 4       a random one from chapters 2 to 4 (all so far)
#   sudo bash inject-pybug.sh <name>          plant a named exercise
#
#   bash inject-pybug.sh --ticket             show the complaint again                (no sudo)
#   bash inject-pybug.sh --hint               a nudge in the right direction          (no sudo)
#   bash inject-pybug.sh --check              is it fixed? exit 0 yes, 1 no, 2 none   (no sudo)
#   sudo bash inject-pybug.sh --reveal        the cause and the fix (the answer key)
#   sudo bash inject-pybug.sh --revert        undo the problem and clean up
#
# Works on Rocky/RHEL and Ubuntu/Debian VMs. Run it from your own account (sudo remembers who that
# is), on a throw-away VM only. It may install python3 (and python3-venv on Ubuntu): internet needed.
# One problem at a time. The check runs your fixed program on a SECOND, different data set too, so
# the answer must be a real fix: writing the expected output into the program does not pass.
set -u
[ -n "${BASH_VERSION:-}" ] || exec bash "$0" "$@"   # started with 'sh script'? run it with bash

STATE="${HPC_LAB_STATE:-/var/lib/hpc-lab/pybug}"
SELF="$(readlink -f "$0")"; CMD="bash $SELF"   # how to call this script again, from any folder
# Remember where the caller stands, then leave: if their folder was deleted (a reverted work
# area) every child process would print "getcwd: cannot access parent directories".
ORIG_PWD="${PWD:-}"; cd / 2>/dev/null
IS_ROOT=0; [ "$(id -u)" -eq 0 ] && IS_ROOT=1
# HPC_LAB_TEST is only for testing the script itself without root.
[ "$IS_ROOT" -eq 1 ] || [ -n "${HPC_LAB_TEST:-}" ] && CAN_PLANT=1 || CAN_PLANT=0

if command -v apt-get >/dev/null 2>&1; then OS_FAMILY=debian; else OS_FAMILY=rhel; fi
pkg_install() { if [ "$OS_FAMILY" = debian ]; then DEBIAN_FRONTEND=noninteractive apt-get -y install "$1" >/dev/null 2>&1; else dnf -y install "$1" >/dev/null 2>&1; fi; }

# name | chapter | the program you fix | topic (the idea behind it, not the answer)
SCENARIOS="
scaling-pdb|2|scaling.py|debugging with pdb
leftover-breakpoint|2|job_stats.py|programs in batch jobs
job-no-env|2|run.sh|virtual environments in job scripts
shadowed-module|3|scores.py|imports and file names
string-math|3|add_pairs.py|data types
slice-off-by-one|3|report.py|indexing and slicing
list-alias|3|scale.py|lists are shared, not copied
no-return|3|convert.py|functions and return values
mutable-default|3|queue_report.py|function arguments
builtin-shadow|3|runtimes.py|names and built-ins
dict-keyerror|3|wordcount.py|dictionaries
indent-syntax|3|classify.py|syntax and indentation
traceback-read|4|main.py|reading a traceback
cwd-path|4|summarize.py|where a program runs from
log-overwrite|4|track.py|file modes
file-perms|4|report.py|files and permissions
encoding-bom|4|scores.py|text encodings
with-close|4|export.py|closing files
exc-swallow|4|failures.py|exception handling
csv-delim|5|grades.py|the csv module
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
names()  { echo "$SCENARIOS" | awk -F'|' 'NF==4 {print $1}'; }
field()  { echo "$SCENARIOS" | awk -F'|' -v n="$1" -v f="$2" '$1==n {print $f}'; }
exists() { names | grep -qx "$1"; }
fn()     { echo "${1//-/_}"; }
active() { cat "$STATE/active" 2>/dev/null; }

die()  { echo "inject-pybug: $*" >&2; exit 1; }
ensure_cmd() { command -v "$1" >/dev/null 2>&1 && return 0; echo "installing $2 ..." >&2; pkg_install "$2"; command -v "$1" >/dev/null 2>&1 || { echo "inject-pybug: $1 is missing and could not be installed ($2). Check the internet connection and DNS, then plant the exercise again." >&2; return 1; }; }
# Never delete anything unless the work area is exactly <home>/py-lab/<name>.
safe_area() {
  case "$D" in *..*|*//*) return 1 ;; /?*/py-lab/?*) [ -n "$UHOME" ] && [ "$UHOME" != / ] ;; *) return 1 ;; esac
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
WORK="$UHOME/py-lab"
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
else:
    sys.exit("pygen: unknown kind " + kind)
PY
}
gen() { files_for "$1" "$2"; [ "$IS_ROOT" -eq 1 ] && chown -R "$LAB_USER": "$1" 2>/dev/null; return 0; }
files_for() { if declare -F "files_$K" >/dev/null; then "files_$K" "$1" "$2"; fi; }

# ---- Chapter 2: tools and environment --------------------------------------------------------
ticket_scaling_pdb() { echo "My scaling study ($D/scaling.py) prints a parallel-efficiency table, but the efficiency is far above 1.0 for 8 and 16 cores, which cannot be right (efficiency = speedup / cores, never more than about 1). Find the bug using the debugger (python3 -m pdb scaling.py, with 'n', 'p variable', 'c') and fix it."; }
hint_scaling_pdb()   { echo "Stop inside the loop and print speedup and efficiency for one row, then do the arithmetic by hand. Which of the two formulas gives a different number than you expect?"; }
why_scaling_pdb()    { echo "efficiency was computed with '*' instead of '/'. Speedup is T1 / Tp and efficiency is speedup / cores."; }
files_scaling_pdb()  { pygen "$1" "$2" timings; }
good_scaling_pdb() {
  cat > "$1/scaling.py" <<'EOF'
"""Parallel efficiency from measured run times.
speedup = T(1) / T(p)        efficiency = speedup / p
"""
rows = []
with open('timings.csv') as f:
    next(f)                      # skip the header line
    for line in f:
        cores, secs = line.strip().split(',')
        rows.append((int(cores), float(secs)))

t1 = rows[0][1]
print(f"{'cores':>5} {'seconds':>8} {'speedup':>8} {'efficiency':>10}")
for cores, secs in rows:
    speedup = t1 / secs
    efficiency = speedup / cores
    print(f"{cores:>5} {secs:>8.1f} {speedup:>8.2f} {efficiency:>10.2f}")
EOF
}
bug_scaling_pdb() { BUGFILE=scaling.py; BUG_OLD=('efficiency = speedup / cores'); BUG_NEW=('efficiency = speedup * cores'); }

ticket_leftover_breakpoint() { echo "My job script runs python3 job_stats.py ($D) inside a Slurm batch job. Interactively the program stops at a '(Pdb)' prompt; in the batch job it dies with 'bdb.BdbQuit' and no result, because there is nobody to type at the prompt. Fix the program so it runs by itself and prints the summary."; }
hint_leftover_breakpoint()   { echo "Somebody was debugging and left a call in the code that opens the debugger. grep -n breakpoint job_stats.py"; }
why_leftover_breakpoint()    { echo "A forgotten breakpoint() call. A batch job has no terminal, so the debugger cannot be answered: remove debugging calls before submitting."; }
files_leftover_breakpoint()  { pygen "$1" "$2" runtimes; }
good_leftover_breakpoint() {
  cat > "$1/job_stats.py" <<'EOF'
times = [float(t) for t in open('runtimes.txt').read().split()]
total = sum(times)
mean = total / len(times)
print(f"runs={len(times)} mean={mean:.2f} max={max(times):.2f}")
EOF
}
bug_leftover_breakpoint() { BUGFILE=job_stats.py; BUG_OLD=('mean = total / len(times)'); BUG_NEW=($'breakpoint()   # debugging, remember to remove\nmean = total / len(times)'); }

ticket_job_no_env() { echo "My job script $D/run.sh fails with \"ModuleNotFoundError: No module named 'labstats'\". The same program works when I activate the project's virtual environment (.venv) by hand first and then run it, but a job script starts with a clean shell. Fix run.sh so the job works. Test it the way Slurm would: bash run.sh (from any folder)."; }
hint_job_no_env()   { echo "Look at what is inside .venv/bin. A job script has to do by itself everything you do by hand before running the program."; }
why_job_no_env()    { echo "run.sh never activated the virtual environment, so python3 was the system Python without the labstats package."; }
solution_job_no_env() { echo "In run.sh, before the python3 line, add:  source .venv/bin/activate   (or call .venv/bin/python3 analyze.py directly). Keep the cd to the script's own folder."; }
inject_job_no_env() {
  ensure_cmd python3 python3 || return 1
  python3 -c 'import venv, ensurepip' 2>/dev/null || pkg_install python3-venv
  as_user mkdir -p "$D" || return 1
  as_user python3 -m venv --without-pip "$D/.venv" || { echo "inject-pybug: could not create a virtual environment (python3-venv missing?)" >&2; return 1; }
  local sp; sp="$(as_user "$D/.venv/bin/python3" -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')" || return 1
  cat > "$sp/labstats.py" <<'EOF'
def summarize(values):
    return f"n={len(values)} mean={sum(values) / len(values):.2f}"
EOF
  pygen "$D" 1 runtimes
  cat > "$D/analyze.py" <<'EOF'
from labstats import summarize

values = [float(x) for x in open('runtimes.txt').read().split()]
print(summarize(values))
EOF
  cat > "$D/run.sh" <<'EOF'
#!/bin/bash
#SBATCH --job-name=analyze
#SBATCH --time=00:05:00
cd "$(dirname "$0")"
python3 analyze.py
EOF
  chmod +x "$D/run.sh"
}
check_job_no_env() {
  [ -f "$D/.venv/pyvenv.cfg" ] && grep -q '\.venv' "$D/run.sh" || { CHECK_NOTE="run.sh does not use the .venv environment yet."; return 1; }
  local want got
  want="$(python3 -c 'import sys; v=[float(x) for x in open(sys.argv[1]).read().split()]; print(f"n={len(v)} mean={sum(v)/len(v):.2f}")' "$D/runtimes.txt")"
  got="$(cd / && as_user timeout 20 bash "$D/run.sh" </dev/null 2>&1)"
  [ "$got" = "$want" ] || { CHECK_NOTE="bash run.sh printed: $(echo "$got" | tail -n 1)"; return 1; }
}

# ---- Chapter 3: Python basics ------------------------------------------------------------------
ticket_shadowed_module() { echo "scores.py ($D) reads scores.csv with the standard 'csv' module. It worked yesterday, today it stops with \"AttributeError: module 'csv' has no attribute 'reader'\", though I changed nothing in scores.py. Python's own csv module has a reader. Fix it without changing what scores.py prints."; }
hint_shadowed_module()   { echo "Python looks for 'import csv' first in the program's own folder. What else is in this folder? (ls)"; }
why_shadowed_module()    { echo "A file called csv.py in the same folder hides Python's standard csv module. Never name your own files after standard modules (csv, random, json, os ...)."; }
solution_shadowed_module() { echo "Rename the helper file csv.py to something else (mv csv.py csv_helpers.py), and remove the stale cache: rm -r __pycache__"; }
files_shadowed_module()  { pygen "$1" "$2" scorescsv; }
good_shadowed_module() {
  cat > "$1/scores.py" <<'EOF'
import csv

with open('scores.csv', newline='') as f:
    rows = list(csv.reader(f))
header, data = rows[0], rows[1:]
best = max(data, key=lambda r: float(r[1]))
print(f"{len(data)} students, best: {best[0]} ({best[1]})")
EOF
}
bug_shadowed_module() { BUGFILE=; }
extra_shadowed_module() {
  cat > "$1/csv.py" <<'EOF'
# my own helper functions for cleaning up csv files
def clean(row):
    return [cell.strip() for cell in row]
EOF
}

ticket_string_math() { echo "add_pairs.py ($D) should add the two numbers on each line of pairs.txt, but 10 + 5 prints 105, not 15. No error message, just wrong answers. Fix it."; }
hint_string_math()   { echo "print(type(a)). What does line.split() give you: numbers or text? And what does + do to two pieces of text?"; }
why_string_math()    { echo "Text read from a file is a string; + on two strings joins them. Convert with int() (or float()) before doing arithmetic."; }
files_string_math()  { pygen "$1" "$2" pairs; }
good_string_math() {
  cat > "$1/add_pairs.py" <<'EOF'
for line in open('pairs.txt'):
    a, b = (int(x) for x in line.split())
    print(f"{a} + {b} = {a + b}")
EOF
}
bug_string_math() { BUGFILE=add_pairs.py; BUG_OLD=('a, b = (int(x) for x in line.split())'); BUG_NEW=('a, b = line.split()'); }

ticket_slice_off_by_one() { echo "report.py ($D) prints the first 3 and the last 5 results from results.txt, but it shows only 2 values for 'first 3' and the 'last 5' list is missing the final result, so the mean is wrong. Fix both."; }
hint_slice_off_by_one()   { echo "A slice a[start:stop] includes start and EXCLUDES stop. Counting starts at 0. Try the slices by hand in python3 with a list of 10 numbers."; }
why_slice_off_by_one()    { echo "Two slice boundaries were off by one: [1:3] starts at the second item, and [-5:-1] stops before the last one. Use [:3] and [-5:]."; }
files_slice_off_by_one()  { pygen "$1" "$2" results; }
good_slice_off_by_one() {
  cat > "$1/report.py" <<'EOF'
results = [float(x) for x in open('results.txt').read().split()]
first = results[:3]
last = results[-5:]
print("first 3:", first)
print("last 5:", last)
print(f"mean of last 5: {sum(last) / len(last):.2f}")
EOF
}
bug_slice_off_by_one() { BUGFILE=report.py; BUG_OLD=('first = results[:3]' 'last = results[-5:]'); BUG_NEW=('first = results[1:3]' 'last = results[-5:-1]'); }

ticket_list_alias() { echo "scale.py ($D) should print the baseline values and a scaled copy (doubled). The scaled list is right, but the baseline list is changed too: both show doubled numbers. The baseline must stay as it was read. Fix it."; }
hint_list_alias()   { echo "After b = a, are there two lists or one list with two names? Check with 'a is b', or change b[0] and print a."; }
why_list_alias()    { echo "scaled = baseline does not copy the list; both names point to the same list. Use baseline.copy() (or list(baseline), or baseline[:])."; }
files_list_alias()  { pygen "$1" "$2" baseline; }
good_list_alias() {
  cat > "$1/scale.py" <<'EOF'
baseline = [float(x) for x in open('baseline.txt').read().split()]
scaled = baseline.copy()
for i in range(len(scaled)):
    scaled[i] = scaled[i] * 2
print("baseline:", baseline)
print("scaled:  ", scaled)
EOF
}
bug_list_alias() { BUGFILE=scale.py; BUG_OLD=('scaled = baseline.copy()'); BUG_NEW=('scaled = baseline'); }

ticket_no_return() { echo "convert.py ($D) converts the temperatures in temps.txt from Fahrenheit to Celsius with a function, but stops with: TypeError: unsupported format string passed to NoneType.__format__. The calculation inside the function is correct. Fix it."; }
hint_no_return()   { echo "'NoneType' means a value is None. What does a Python function give back when it has no return statement?"; }
why_no_return()    { echo "to_celsius() computed the value but never returned it, so the caller received None. Add 'return'."; }
files_no_return()  { pygen "$1" "$2" temps; }
good_no_return() {
  cat > "$1/convert.py" <<'EOF'
def to_celsius(f):
    return (f - 32) * 5 / 9

for line in open('temps.txt'):
    f = float(line)
    print(f"{f:.1f} F = {to_celsius(f):.1f} C")
EOF
}
bug_no_return() { BUGFILE=convert.py; BUG_OLD=('    return (f - 32) * 5 / 9'); BUG_NEW=('    celsius = (f - 32) * 5 / 9'); }

ticket_mutable_default() { echo "queue_report.py ($D) prints each user and a list holding ONLY that user's job, one call per line of users.txt. But from the second line on the list also contains the jobs of the earlier users. Each call starts without a list, so this should not happen. Fix it."; }
hint_mutable_default()   { echo "Look at the def line. When is a default value like jobs=[] created: on every call, or once when the function is defined? Call the function twice and print the result."; }
why_mutable_default()    { echo "A mutable default argument (jobs=[]) is created once and shared by all calls. Use jobs=None and create the list inside the function."; }
files_mutable_default()  { pygen "$1" "$2" users; }
good_mutable_default() {
  cat > "$1/queue_report.py" <<'EOF'
def add_job(job, jobs=None):
    if jobs is None:
        jobs = []
    jobs.append(job)
    return jobs

for line in open('users.txt'):
    user, job = line.split()
    print(user, add_job(job))
EOF
}
bug_mutable_default() { BUGFILE=queue_report.py; BUG_OLD=($'def add_job(job, jobs=None):\n    if jobs is None:\n        jobs = []'); BUG_NEW=('def add_job(job, jobs=[]):'); }

ticket_builtin_shadow() { echo "runtimes.py ($D) summarises the run times in runtimes.txt. It stops with \"TypeError: 'int' object is not callable\" on the line total = sum(values), and sum(values) is perfectly valid Python. Find out why it fails and fix it, keeping the program's output."; }
hint_builtin_shadow()   { echo "The error says something called 'sum' is an int. Search the whole file for the word sum: grep -n sum runtimes.py"; }
why_builtin_shadow()    { echo "A variable named sum replaced Python's built-in function sum(). Never reuse names of built-ins (sum, list, max, min, len, input ...) for variables."; }
files_builtin_shadow()  { pygen "$1" "$2" runtimes; }
good_builtin_shadow() {
  cat > "$1/runtimes.py" <<'EOF'
def stats(values):
    total = sum(values)
    return total, total / len(values)

values = [float(x) for x in open('runtimes.txt').read().split()]
total, mean = stats(values)
print(f"jobs={len(values)} total={total:.1f} mean={mean:.2f}")
EOF
}
bug_builtin_shadow() { BUGFILE=runtimes.py; BUG_OLD=('def stats(values):'); BUG_NEW=($'sum = 0   # running total\n\ndef stats(values):'); }

ticket_dict_keyerror() { echo "wordcount.py ($D) counts how often each word appears in words.txt and prints the three most frequent. It dies with a KeyError on the very first word. Fix it so it prints the top 3."; }
hint_dict_keyerror()   { echo "Reading counts[word] for a word you have not stored yet is an error. dict.get(key, default) gives a default instead."; }
why_dict_keyerror()    { echo "counts[word] + 1 fails for a word not yet in the dictionary. Use counts.get(word, 0) + 1 (or collections.Counter)."; }
files_dict_keyerror()  { pygen "$1" "$2" words; }
good_dict_keyerror() {
  cat > "$1/wordcount.py" <<'EOF'
counts = {}
for word in open('words.txt').read().split():
    word = word.lower()
    counts[word] = counts.get(word, 0) + 1
for word, n in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[:3]:
    print(word, n)
EOF
}
bug_dict_keyerror() { BUGFILE=wordcount.py; BUG_OLD=('counts[word] = counts.get(word, 0) + 1'); BUG_NEW=('counts[word] = counts[word] + 1'); }

ticket_indent_syntax() { echo "classify.py ($D) labels each run time in durations.txt as short, medium or long, but Python will not even start it: it reports a syntax error. Fix it. After you fix one error a second one may appear: read each message carefully, including the line number and the caret (^)."; }
hint_indent_syntax()   { echo "Python reports the line where it noticed the problem, which can be the line after the real mistake. Check each if/elif/else line, and that blocks are indented consistently."; }
why_indent_syntax()    { echo "Two classic errors: a missing ':' at the end of the 'if' line (SyntaxError) and a block that is not indented under its 'elif' (IndentationError)."; }
files_indent_syntax()  { pygen "$1" "$2" durations; }
good_indent_syntax() {
  cat > "$1/classify.py" <<'EOF'
def classify(seconds):
    if seconds < 60:
        return "short"
    elif seconds < 3600:
        return "medium"
    else:
        return "long"

for line in open('durations.txt'):
    s = int(line)
    print(s, classify(s))
EOF
}
bug_indent_syntax() { BUGFILE=classify.py; BUG_OLD=('    if seconds < 60:' '        return "medium"'); BUG_NEW=('    if seconds < 60' '    return "medium"'); }

# ---- Chapter 4: files, errors, debugging -------------------------------------------------------
ticket_traceback_read() { echo "Running 'python3 main.py' in $D dies with a long traceback (three of my files are listed). It should print one summary line about the jobs in jobs.log. Read the traceback from the BOTTOM: what is the error, which line caused it, and what in the data triggers it? Fix the program so it prints the summary."; }
hint_traceback_read()   { echo "The last line of a traceback names the error; the frame just above it is where it happened; the frames above that are who called it. Open jobs.log and look at the line the program choked on."; }
why_traceback_read()    { echo "The data has a comment line and a blank line that parse_line() cannot handle. report.py used to skip them; that check was removed. Lines like these must be skipped before they are parsed."; }
files_traceback_read()  { pygen "$1" "$2" joblog; }
good_traceback_read() {
  cat > "$1/main.py" <<'EOF'
from report import build

build('jobs.log')
EOF
  cat > "$1/report.py" <<'EOF'
from joblog import parse_line


def build(path):
    n = failed = total = 0
    with open(path) as f:
        for line in f:
            if not line.strip() or line.startswith('#'):
                continue
            job = parse_line(line)
            n += 1
            total += job['secs']
            if job['state'] == 'FAILED':
                failed += 1
    print(f"jobs={n} failed={failed} total_secs={total}")
EOF
  cat > "$1/joblog.py" <<'EOF'
def parse_line(line):
    fields = line.split()
    return {"job": fields[0], "state": fields[1], "secs": int(fields[2])}
EOF
}
bug_traceback_read() { BUGFILE=report.py; BUG_OLD=($'            if not line.strip() or line.startswith(\'#\'):\n                continue\n'); BUG_NEW=(''); }

ticket_cwd_path() { echo "summarize.py ($D) works when I run it from its own folder, but the job script runs it from my home folder with python3 $D/summarize.py and it fails with FileNotFoundError. The data file is in the data/ folder next to the program. Make it work from any folder. (Test: cd ~ and run it with the full path.)"; }
hint_cwd_path()   { echo "A relative path like 'data/readings.txt' is relative to the folder you RUN from, not to the program. Python gives you the program's own location in __file__."; }
why_cwd_path()    { echo "The program opened 'data/readings.txt' relative to the current folder. Build the path from the program's location: Path(__file__).resolve().parent / 'data' / 'readings.txt'."; }
elsewhere_cwd_path() { :; }
files_cwd_path()  { pygen "$1" "$2" readings; }
good_cwd_path() {
  cat > "$1/summarize.py" <<'EOF'
from pathlib import Path

data_file = Path(__file__).resolve().parent / 'data' / 'readings.txt'
values = [float(x) for x in data_file.read_text().split()]
print(f"{len(values)} readings, mean {sum(values) / len(values):.2f}")
EOF
}
bug_cwd_path() { BUGFILE=summarize.py; BUG_OLD=("Path(__file__).resolve().parent / 'data' / 'readings.txt'"); BUG_NEW=("Path('data/readings.txt')"); }

ticket_log_overwrite() { echo "track.py ($D) adds a line to history.log each time it runs and prints how many runs are recorded. history.log already holds earlier runs, but after running the program the count is always 1: the old history is gone. The history must be kept, and the new run added to it. Fix it. (Careful: the program damages history.log each time you run it; that is how you see the bug.)"; }
hint_log_overwrite()   { echo "open(name, mode): which mode adds to the end of a file, and which one empties it first?"; }
why_log_overwrite()    { echo "Mode 'w' truncates the file when it is opened. Use 'a' (append) to add to the end."; }
files_log_overwrite()  { pygen "$1" "$2" history; }
good_log_overwrite() {
  cat > "$1/track.py" <<'EOF'
with open('history.log', 'a') as log:
    log.write('run\n')
with open('history.log') as log:
    print('runs recorded:', len(log.readlines()))
EOF
}
bug_log_overwrite() { BUGFILE=track.py; BUG_OLD=("open('history.log', 'a')"); BUG_NEW=("open('history.log', 'w')"); }

ticket_file_perms() { echo "report.py ($D) writes out/report.txt from data.txt. Since last night's job it stops with PermissionError: [Errno 13] Permission denied: 'out/report.txt'. The program is fine and you own the folder. Make 'python3 report.py' work again, as your normal user (no sudo)."; }
hint_file_perms()   { echo "ls -l out/ : who owns report.txt? And who owns the folder out/ itself? What may the owner of a folder do with the files inside it?"; }
why_file_perms()    { echo "A job run as root left out/report.txt owned by root, so the normal user may not overwrite it."; }
solution_file_perms() { echo "ls -l out/ shows report.txt owned by root. You cannot chmod it, but you own the folder, so you may delete or rename the file: rm out/report.txt (then run python3 report.py)."; }
files_file_perms()  { pygen "$1" "$2" data; }
good_file_perms() {
  cat > "$1/report.py" <<'EOF'
import os

values = [int(x) for x in open('data.txt').read().split()]
os.makedirs('out', exist_ok=True)
with open('out/report.txt', 'w') as f:
    f.write(f"count={len(values)} total={sum(values)}\n")
print('report written')
EOF
}
inject_file_perms() {
  ensure_cmd python3 python3 || return 1
  mkdir -p "$D/out"; good_file_perms "$D"; pygen "$D" 1 data
  echo "old report (written by a job that ran as root)" > "$D/out/report.txt"
  chown "$LAB_USER": "$D" "$D/out" "$D/report.py" "$D/data.txt"
  chown root:root "$D/out/report.txt"; chmod 644 "$D/out/report.txt"
}
check_file_perms() {
  local o ref ok=1
  o="$(as_user bash -c 'cd "$1" && timeout 20 python3 report.py </dev/null 2>&1' _ "$D")"
  [ "$o" = "report written" ] || { CHECK_NOTE="python3 report.py printed: $(echo "$o" | tail -n 1)"; return 1; }
  ref="$(as_user mktemp -d)"; good_file_perms "$ref"; pygen "$ref" 1 data
  [ "$IS_ROOT" -eq 1 ] && chown -R "$LAB_USER": "$ref"
  as_user bash -c 'cd "$1" && python3 report.py >/dev/null 2>&1' _ "$ref"
  cmp -s "$ref/out/report.txt" "$D/out/report.txt" || ok=0
  [ "$(stat -c %U "$D/out/report.txt" 2>/dev/null)" = "$LAB_USER" ] || ok=0
  as_user rm -rf "$ref"
  [ "$ok" -eq 1 ] || { CHECK_NOTE="out/report.txt is not the new report, or it is not owned by you."; return 1; }
}

ticket_encoding_bom() { echo "scores.py ($D) reads students.csv (exported from Excel) with csv.DictReader and prints the number of students and the best one. It stops with KeyError: 'name', but the header line clearly says name,score when I open the file. Fix the program (not by editing the data file: new exports will look the same)."; }
hint_encoding_bom()   { echo "print(rows[0].keys()) and look closely at the first key; or: head -c 20 students.csv | od -c . Some programs put an invisible mark at the start of a UTF-8 file."; }
why_encoding_bom()    { echo "Excel writes a byte-order mark (BOM) at the start of the file; read as plain UTF-8 it becomes an invisible character glued to the first header, so the key is '\\ufeffname'. Open with encoding='utf-8-sig'."; }
files_encoding_bom()  { pygen "$1" "$2" students; }
good_encoding_bom() {
  cat > "$1/scores.py" <<'EOF'
import csv

with open('students.csv', newline='', encoding='utf-8-sig') as f:
    rows = list(csv.DictReader(f))
best = max(rows, key=lambda r: float(r['score']))
print(f"{len(rows)} students, best: {best['name']} ({best['score']})")
EOF
}
bug_encoding_bom() { BUGFILE=scores.py; BUG_OLD=(", encoding='utf-8-sig'"); BUG_NEW=(''); }

ticket_with_close() { echo "export.py ($D) writes the squares of the numbers in numbers.txt to results.txt and then reads the file back to report how many lines it wrote. It always says 'lines written: 0', yet when the program has ended results.txt is full. Fix it so the count is right."; }
hint_with_close()   { echo "Python buffers writes and only pushes them to the file when it is closed (or flushed). When is f closed in this program? Chapter 4 shows a form of open that closes the file for you."; }
why_with_close()    { echo "The file was never closed before it was read back, so the written data was still in the buffer. Use 'with open(...) as f:' (or f.close())."; }
files_with_close()  { pygen "$1" "$2" numbers; }
good_with_close() {
  cat > "$1/export.py" <<'EOF'
values = [int(x) for x in open('numbers.txt').read().split()]
with open('results.txt', 'w') as f:
    for v in values:
        print(v * v, file=f)
with open('results.txt') as back:
    print('lines written:', len(back.readlines()))
EOF
}
bug_with_close() { BUGFILE=export.py; BUG_OLD=($'with open(\'results.txt\', \'w\') as f:\n    for v in values:\n        print(v * v, file=f)'); BUG_NEW=($'f = open(\'results.txt\', \'w\')\nfor v in values:\n    print(v * v, file=f)'); }

ticket_exc_swallow() { echo "failures.py ($D) counts the FAILED jobs in jobs.txt. It reports 'failed jobs: 1', but I can see more FAILED lines in the file (grep -c FAILED jobs.txt). The program never shows an error. Find out why the count is wrong and fix it."; }
hint_exc_swallow()   { echo "A bare 'except: pass' hides every error. Remove the try/except temporarily and run again: what error appears, and on which line of the data?"; }
why_exc_swallow()    { echo "A bare 'except' ended the loop silently at the first blank line (IndexError), so the later lines were never counted. Handle the expected case (skip blank lines) and do not swallow all errors."; }
solution_exc_swallow() { echo "Remove 'try/except: pass'. Run it: IndexError on the blank line. Skip lines with fewer than 2 fields (if len(parts) < 2: continue) inside the loop, and count the rest."; }
files_exc_swallow()  { pygen "$1" "$2" jobs_txt; }
good_exc_swallow() {
  cat > "$1/failures.py" <<'EOF'
failed = 0
for line in open('jobs.txt'):
    parts = line.split()
    if len(parts) < 2:
        continue
    if parts[1] == 'FAILED':
        failed += 1
print('failed jobs:', failed)
EOF
}
bug_exc_swallow() {
  BUGFILE=failures.py
  BUG_NEWFILE="$(cat <<'EOF'
failed = 0
try:
    for line in open('jobs.txt'):
        parts = line.split()
        if parts[1] == 'FAILED':
            failed += 1
except:
    pass
print('failed jobs:', failed)
EOF
)"
}

# ---- Chapter 5: libraries ------------------------------------------------------------------------
ticket_csv_delim() { echo "grades.py ($D) prints the average grade per course from grades.csv (columns: name, course, grade). It stops with KeyError: 'course'. The file opens fine in a spreadsheet. Fix the program."; }
hint_csv_delim()   { echo "Look at the raw file with 'head grades.csv'. What character separates the columns? What does csv.DictReader assume by default?"; }
why_csv_delim()    { echo "The file is separated by semicolons (a common export from European spreadsheets); csv assumes commas, so each line was one big column. Pass delimiter=';'."; }
files_csv_delim()  { pygen "$1" "$2" grades; }
good_csv_delim() {
  cat > "$1/grades.py" <<'EOF'
import csv
from collections import defaultdict

totals = defaultdict(list)
with open('grades.csv', newline='') as f:
    for row in csv.DictReader(f, delimiter=';'):
        totals[row['course']].append(float(row['grade']))
for course in sorted(totals):
    grades = totals[course]
    print(f"{course}: {sum(grades) / len(grades):.1f} ({len(grades)} students)")
EOF
}
bug_csv_delim() { BUGFILE=grades.py; BUG_OLD=("csv.DictReader(f, delimiter=';')"); BUG_NEW=('csv.DictReader(f)'); }

# ============================================================================
# the generic machinery
# ============================================================================

# Write the broken program: working program, then the planted bug.
load_bug() { BUGFILE=; BUG_OLD=(); BUG_NEW=(); BUG_NEWFILE=; "bug_$K"; }
apply_bug() {  # apply_bug DIR
  load_bug || return 1
  [ -n "$BUGFILE" ] || return 0
  local f="$1/$BUGFILE" s i
  if [ -n "$BUG_NEWFILE" ]; then printf '%s\n' "$BUG_NEWFILE" > "$f"; return 0; fi
  s="$(cat "$f")"
  for i in "${!BUG_OLD[@]}"; do
    case "$s" in *"${BUG_OLD[$i]}"*) ;; *) echo "inject-pybug: internal error, bug text not found in $BUGFILE" >&2; return 1 ;; esac
    s="${s/"${BUG_OLD[$i]}"/"${BUG_NEW[$i]}"}"
  done
  printf '%s\n' "$s" > "$f"
}

inject_generic() {
  ensure_cmd python3 python3 || return 1
  mkdir -p "$D"
  "good_$K" "$D" && apply_bug "$D" && files_for "$D" 1 || return 1
  if declare -F "extra_$K" >/dev/null; then "extra_$K" "$D"; fi
}

# Run a program as the learner, with a time limit and no keyboard; print its output and exit code.
RUNNER='cd "$1" || exit 99; shift
out=$(timeout 20 env PYTHONIOENCODING=utf-8 PYTHONDONTWRITEBYTECODE=1 python3 "$@" </dev/null 2>/dev/null); rc=$?
printf "%s\nrc=%s\n" "$out" "$rc"'
run_main() {  # run_main DIR  (from the folder, or from / for exercises about the current folder)
  local main; main="$(field "$name_" 3)"
  if declare -F "elsewhere_$K" >/dev/null; then as_user bash -c "$RUNNER" _ / "$1/$main"
  else as_user bash -c "$RUNNER" _ "$1" "$main"; fi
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
    as_user rm -rf "$T" "$R"
    if [ "$got" != "$want" ]; then
      if [ "$v" = 1 ]; then
        CHECK_NOTE="your program printed:
$(echo "$got" | head -n 8 | sed 's/^/    /')
  it should print something like (your data may differ in the numbers):
$(echo "$want" | head -n 8 | sed 's/^/    /')"
      else
        CHECK_NOTE="it works on your data but not on a second, different data set: fix the logic itself, do not hard-code the answer."
      fi
      return 1
    fi
  done
  case "$want" in *rc=0) ;; *) CHECK_NOTE="internal error: the reference program failed"; return 1 ;; esac
  return 0
}

run_inject() { if declare -F "inject_$K" >/dev/null; then "inject_$K"; else inject_generic; fi; }
run_check()  { CHECK_NOTE=""; if declare -F "check_$K" >/dev/null; then "check_$K"; else check_generic; fi; }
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
FILTER=""; FILTER_N=""
parse_filter() {  # parse_filter ARGS...  (--chapter N | --upto N)
  FILTER=""; FILTER_N=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --chapter|--upto)
        [ "$#" -ge 2 ] || die "$1 needs a chapter number, for example: $1 3"
        case "$2" in ''|*[!0-9]*) die "$1 needs a chapter number, for example: $1 3" ;; esac
        FILTER="$1"; FILTER_N="$2"; shift 2 ;;
      *) die "unknown option '$1'. Use --chapter N or --upto N" ;;
    esac
  done
}
in_filter() {  # in_filter NAME
  local c; c="$(field "$1" 2)"
  case "$FILTER" in
    --chapter) [ "$c" -eq "$FILTER_N" ] ;;
    --upto)    [ "$c" -le "$FILTER_N" ] ;;
    *) true ;;
  esac
}
filtered_names() { local n; for n in $(names); do in_filter "$n" && echo "$n"; done; }

show_list() {
  printf 'Python exercises. Plant one with: sudo %s <name>   (or: sudo %s random --chapter N)\n' "$CMD" "$CMD"
  local c n shown=0
  for c in 1 2 3 4 5 6 7; do
    local first=1
    for n in $(filtered_names); do
      [ "$(field "$n" 2)" = "$c" ] || continue
      [ "$first" = 1 ] && { printf '\nChapter %s - %s\n' "$c" "$(chapter_title "$c")"; first=0; }
      printf '  %-20s %-17s %s\n' "$n" "$(field "$n" 3)" "$(field "$n" 4)"
      shown=$((shown + 1))
    done
  done
  [ "$shown" -gt 0 ] || echo "(no exercises for that chapter yet. Chapters with exercises: $(for n in $(names); do field "$n" 2; done | sort -un | tr '\n' ' '))"
  printf '\nAll of them are fixed without sudo. "sudo %s random --chapter 3" plants a surprise from chapter 3.\n' "$CMD"
}

need_active() { s="$(active)"; [ -n "$s" ] || { none; exit 2; }; with_scenario "$s"; }

case "${1:-}" in
  list|--list) shift; parse_filter "$@"; show_list ;;

  --ticket)
    need_active
    echo "Ticket - Python course, chapter $(field "$s" 2): $(chapter_title "$(field "$s" 2)")"
    echo "(topic: $(field "$s" 4); your work area: $D)"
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
    echo "Planted problem: $s (Python course chapter $(field "$s" 2): $(chapter_title "$(field "$s" 2)"))"
    show_solution ;;

  --revert)
    [ "$CAN_PLANT" -eq 1 ] || die "reverting needs sudo: sudo $CMD --revert"
    s="$(active)"; [ -n "$s" ] || { none; exit 0; }
    with_scenario "$s"
    safe_area || die "refusing to clean up: the work area '$D' looks wrong. Check $STATE/user, then remove $STATE by hand if needed"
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
      [ "${#pool[@]}" -gt 0 ] || die "no exercises for that chapter yet. See: $CMD list"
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
      rm -rf "$D" "$STATE"; die "could not plant the problem; the node was restored"
    fi
    chown -R "$LAB_USER": "$D" 2>/dev/null
    # (file-perms keeps one file owned by root on purpose)
    if declare -F "inject_$K" >/dev/null && [ "$K" = file_perms ]; then chown root:root "$D/out/report.txt"; fi
    "ticket_$K" > "$STATE/ticket"; "hint_$K" > "$STATE/hint"
    chmod 644 "$STATE/active" "$STATE/user" "$STATE/ticket" "$STATE/hint"
    echo "A problem has been planted. Here is the ticket you received:"
    echo
    echo "  Python course, chapter $(field "$s" 2): $(chapter_title "$(field "$s" 2)")"
    "ticket_$K" | fold -s -w 96 | sed 's/^/  | /'
    echo
    echo "You do NOT need sudo to fix this one. Work as your normal user."
    echo "Work area: $D   (go there:  cd $D)"
    echo "Check your progress (no sudo):  $CMD --check"
    echo "A nudge:                       $CMD --hint"
    echo "The ticket again:              $CMD --ticket" ;;
esac
