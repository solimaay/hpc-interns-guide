# Combined Linux + Python answer key

> **Spoilers.** This file names the cause and the fix of every exercise in `inject-combo.sh`. Interns should try the exercise first: `--hint`, then `sudo bash inject-combo.sh --reveal` (same content as below).
>
> The exercises are readable in the script on every node, so treat them as practice, not an assessment. The check also runs the intern's program on a second data set, so hard-coding the output fails.

All exercises are planted with `sudo` and fixed **without** `sudo`. The work area is `~/combo-lab/<name>/`. `/home/USER` in the tickets stands for the intern's home folder.

## Overview

| Exercise | Linux day | Python chapter | Program | Topic |
|---|---|---|---|---|
| `output-streams` | 1 | 3 | `compute.py` | redirection and print |
| `disk-filler` | 1 | 4 | `collector.py` | disk space and temporary files |
| `broken-data-link` | 1 | 4 | `report.py` | symbolic links and file paths |
| `stdin-pipe` | 2 | 4 | `mean.py` | pipes and standard input |
| `log-report` | 2 | 4 | `logreport.py` | grep and Counter (build it) |
| `output-perms` | 3 | 4 | `report.py` | permissions and the os module |
| `cron-env` | 4 | 2 | `nightly.sh` | cron and virtual environments |
| `shebang-python` | 4 | 2 | `tool.py` | executable scripts |
| `cpu-hog` | 4 | 3 | `spin.py` | processes and loops |
| `too-many-files-open` | 4 | 4 | `collect.py` | open-file limits |
| `memory-hog` | 4 | 3 | `stats.py` | memory limits and lists |
| `env-not-exported` | 4 | 4 | `job.sh` | environment variables |

## `output-streams` (Linux day 1, Python chapter 3)

**Ticket:** The monitoring team greps errors.txt for problems. I run 'python3 compute.py > results.txt 2> errors.txt' in /home/USER/combo-lab/output-streams, but errors.txt stays EMPTY and the ERROR lines end up inside results.txt. Fix compute.py so the ERROR lines go to the error stream (stream 2) and only the RESULT lines go to the normal output (stream 1).

**Hint:** print() writes to stdout unless you tell it otherwise: look at its file= option and at the sys module. Test with: python3 compute.py > /dev/null  (you should then still SEE the errors).

**Answer:**

```text
Cause: The error messages were printed to stdout, so '2>' never saw them. Python's print() needs file=sys.stderr for stream 2.
Fix:   in compute.py
         change:
           )
         into:
           , file=sys.stderr)
```

## `disk-filler` (Linux day 1, Python chapter 4)

**Ticket:** My project folder /home/USER/combo-lab/disk-filler is limited to 2 MB for the spool/ folder, and it holds about 30 MB of old temporary files (tmp-*.dat) because collector.py never cleans up after itself. Two jobs: (1) free the space in spool/, (2) fix collector.py so it removes each temporary file when it is done with it. After a run, spool/ must hold no files.

**Hint:** du -sh spool shows the size, ls spool | head shows the files. In Python, the os module can delete a file: look at what the loop does with 'tmp' after using it.

**Answer:**

```text
Cause: The program creates a temp file for every input line and never removes it, so the spool grows with every run. Add os.remove(tmp) after the file is used, and delete the old leftovers.
Fix:   in collector.py
         delete:
               os.remove(tmp)
           
```

## `broken-data-link` (Linux day 1, Python chapter 4)

**Ticket:** report.py (/home/USER/combo-lab/broken-data-link) reads latest/data/readings.txt, where 'latest' should always be a link to the NEWEST run folder under runs/. Now it stops with FileNotFoundError, although runs/ holds data. The newest run (run-3) was purged, so 'latest' must point to the newest run that still exists. Fix it without changing report.py.

**Hint:** ls -l shows where the link points. Does that target exist? ls runs/ shows what does. ln -sfn target linkname replaces a link.

**Answer:**

```text
Cause: 'latest' is a symbolic link to runs/run-3, which was deleted, so it dangles. Point it at runs/run-2.
Fix:   ln -sfn runs/run-2 latest   (check: ls -l latest; python3 report.py)
```

## `stdin-pipe` (Linux day 2, Python chapter 4)

**Ticket:** pipe.sh (/home/USER/combo-lab/stdin-pipe) sorts data.txt and pipes it into mean.py: 'sort -n data.txt | python3 mean.py'. It should print the count and the mean, but mean.py dies with an IndexError. Fix mean.py so it works as the last step of a pipeline. Do not change pipe.sh.

**Hint:** A program at the end of a pipe gets its data on standard input, not as a file name. In Python, standard input is sys.stdin, and you can loop over it like a file.

**Answer:**

```text
Cause: mean.py tried to open sys.argv[1] (a file name argument that the pipe never supplies). Read from sys.stdin instead.
Fix:   in mean.py
         change:
           for line in open(sys.argv[1])
         into:
           for line in sys.stdin
```

## `log-report` (Linux day 2, Python chapter 4)

**Ticket:** Build exercise. /home/USER/combo-lab/log-report/logs holds the job logs of a parameter sweep. Write logreport.py (a stub is there) that, run from /home/USER/combo-lab/log-report, prints exactly two lines:  crashed=<number of logs containing 'CUDA out of memory'>  and  top_error=<the ERROR line that appears most often over all logs, as it appears in the logs>. Cross-check your numbers with the shell: grep -l ... | wc -l  and  grep -h ERROR ... | sort | uniq -c | sort -rn | head -1. The check runs your program on a second set of logs, too.

**Hint:** In Python: glob.glob('logs/*.out') lists the files, 'text in line' tests a substring, collections.Counter counts and most_common(1) gives the top one.

**Answer:**

```text
Cause: Same task as the Linux log-hunt exercise, solved with Python: glob, read each file, count with a Counter.
Fix:   One possible logreport.py:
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
```

## `output-perms` (Linux day 3, Python chapter 4)

**Ticket:** Security audit: report.py (/home/USER/combo-lab/output-perms) writes out/report.txt, and the audit found both out/ and out/report.txt writable by EVERYONE (ls -ld out; ls -l out). Required: nobody outside the owner's group may access them at all (no permissions for 'others'), and group members may only read. Fix the existing folder and file now, AND fix report.py so it never creates them that way again.

**Hint:** chmod fixes what exists. In Python, os.makedirs(path, mode=0o750) and os.chmod(path, 0o640) set permissions: they are the same octal numbers you use with chmod.

**Answer:**

```text
Cause: report.py asked for mode 0o777 (folder) and 0o666 (file): everyone may write. Use 0o750 and 0o640, and chmod the existing items too.
Fix:   chmod 750 out; chmod 640 out/report.txt; in report.py change 0o777 to 0o750 and 0o666 to 0o640.
```

## `cron-env` (Linux day 4, Python chapter 2)

**Ticket:** The nightly job (/home/USER/combo-lab/cron-env/nightly.sh) works when I run it by hand, but cron's run fails: see cron.log. crontab.txt holds the line I put into crontab -e. Cron starts jobs from my HOME folder with only PATH=/usr/bin:/bin and no activated environment. Make the job work when started that way. (The check simulates cron with exactly that environment, so you do not need to wait for it.)

**Hint:** cat cron.log. Then ask: which folder is the job in when cron starts it, and which python3 does it find? The program needs the packages of the .venv here.

**Answer:**

```text
Cause: cron runs with the HOME folder as current folder and a minimal environment: the script's relative paths do not resolve and python3 is the system one, without the labstats package from .venv.
Fix:   In nightly.sh: cd "$(dirname "$0")" and source .venv/bin/activate (or call .venv/bin/python3 summarize.py) before python3 summarize.py. Test it like cron: env -i HOME=$HOME PATH=/usr/bin:/bin /bin/sh -c 'cd; <full path to>/nightly.sh'.
```

## `shebang-python` (Linux day 4, Python chapter 2)

**Ticket:** tool.py (/home/USER/combo-lab/shebang-python) is meant to be started like a command: ./tool.py (it prints the count and the total of numbers.txt). It does not start. Fix it step by step, reading each message, until './tool.py' works. Do not just run it with 'python3 tool.py': the point is that it runs as a program.

**Hint:** Three separate things can stop a script: the permission to execute (ls -l), invisible Windows line endings (cat -A tool.py), and the program named on the first line (#!). Python 2 is long gone: the program is called python3.

**Answer:**

```text
Cause: tool.py has no execute permission, Windows (CR+LF) line endings, and a #! line that names python2, which does not exist here.
Fix:   chmod u+x tool.py; sed -i 's/\r$//' tool.py (or dos2unix); change the first line to #!/usr/bin/env python3. Then ./tool.py works.
```

## `cpu-hog` (Linux day 4, Python chapter 3)

**Ticket:** This machine has become slow: the load is high. Something of mine is burning a CPU core. Find the process (top or ps), stop it, then find out WHY it never ends by reading its program, spin.py in /home/USER/combo-lab/cpu-hog, and fix the program so that it finishes by itself and prints its result. (The check wants: no such process running, and a program that finishes.)

**Hint:** top (press q to leave) or ps aux --sort=-%cpu | head. kill PID stops it politely. Then read the while condition in spin.py: can n ever be exactly 100 when it grows by 3?

**Answer:**

```text
Cause: 'while n != 100' with n growing by 3 skips 100 (99, 102 ...) and never stops. The right condition is n < 100.
Fix:   in spin.py
         change:
           while n != 100:
         into:
           while n < 100:
```

## `too-many-files-open` (Linux day 4, Python chapter 4)

**Ticket:** run.sh (/home/USER/combo-lab/too-many-files-open) starts collect.py, which adds up the sizes of the files listed in files.txt. It stops with "OSError: [Errno 24] Too many open files". The limit of 50 open files per process is set by run.sh on purpose (the cluster has such a limit), so do NOT raise it. Fix collect.py instead. (bash run.sh to test.)

**Hint:** 'ulimit -n' shows the limit. Look at what the loop does with every file it opens: does anything ever close them? The 'with' statement closes a file for you.

**Answer:**

```text
Cause: The program keeps every opened file in a list and never closes them, so it hits the per-process limit of 50 open files. Use 'with open(...)' so each file is closed after reading.
Fix:   in collect.py
         change:
           total = 0
           handles = []
         into:
           total = 0
         change:
               f = open('data/' + name)
               handles.append(f)
               total += len(f.read())
         into:
               with open('data/' + name) as f:
                   total += len(f.read())
```

## `memory-hog` (Linux day 4, Python chapter 3)

**Ticket:** run.sh (/home/USER/combo-lab/memory-hog) runs stats.py with a memory limit of 250 MB (ulimit -v 250000, set by the cluster: do NOT raise it). stats.py adds up the squares of the numbers 0 to n-1 (n is in size.txt) and dies with MemoryError. The machine has plenty of memory, so the program is wasting it. Fix stats.py so it fits in the limit and prints the same result. (bash run.sh to test; free -m and ps can show memory use.)

**Hint:** A list of nine million numbers keeps every number in memory at once. Does sum() really need the list, or can it take the numbers one at a time (a generator expression, without square brackets)?

**Answer:**

```text
Cause: The program builds a list of all n squares before adding them up. sum() can consume a generator expression: no list, almost no memory.
Fix:   in stats.py
         change:
           squares = [i * i for i in range(n)]
           total = sum(squares)
         into:
           total = sum(i * i for i in range(n))
```

## `env-not-exported` (Linux day 4, Python chapter 4)

**Ticket:** job.sh (/home/USER/combo-lab/env-not-exported) sets DATA_DIR and starts analyze.py, which reads its data from $DATA_DIR. The program fails with KeyError: 'DATA_DIR', although job.sh clearly sets it. Fix it. (bash job.sh to test.)

**Hint:** A shell variable belongs to the shell only. What must you do so that programs started by the shell (like python3) also see it? Compare: env | grep DATA_DIR.

**Answer:**

```text
Cause: DATA_DIR was set but not exported, so the child process python3 did not inherit it. Use 'export DATA_DIR=...'.
Fix:   in job.sh
         change:
           DATA_DIR=
         into:
           export DATA_DIR=
```

