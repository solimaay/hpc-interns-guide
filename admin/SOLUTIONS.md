# Troubleshooting answer key

> **Spoilers.** This file names the cause and the fix of every planted problem in module [02-troubleshooting](../modules/02-troubleshooting/README.md). Learners should not read it before they have tried the exercise: `sudo inject-fault --reveal` is the gentler hint.
>
> The scenarios are readable in `inject-fault.sh` on every node, so treat the exercises as practice, not as an assessment. For an exam, keep a private variant of the script with different scenarios.

For how the fault system works, how to hand out problems and how to recover, see the [admin guide](README.md).

## What is planted

"After chapter" says when a learner has the skills for that problem; chapter 6 is the practice chapter that uses all of them.

| Scenario | Runs on | Symptom the user reports | Skill practiced | After chapter |
|---|---|---|---|---|
| `lost-errors` | no | Errors scrolled past, `results.txt` has only results | `>`, `2>&1`, `2>` | 1 |
| `hidden-bloat` | no | Project folder over its size limit, `ls` shows little | `du -sh .[!.]* *`, hidden files | 1 |
| `disk-full` | no (plant needs sudo) | Application cannot save: "No space left on device" | `df`, `du`, finding large files | 1, 6 |
| `dangling-link` | no | `cd scratch` fails but `ls` lists it | `ls -l`, symbolic links | 2 |
| `too-many-files` | no | Thousands of small files, inode quota | `tar -czf`, `df -i` | 2 |
| `log-hunt` | no | 80 logs: how many crashed, which error is most common | `grep -l`, `sort`, `uniq -c` | 3 |
| `bulk-sed` | no | Change walltime in 30 job scripts, keep backups | `sed -i.bak`, `grep -L` | 3 |
| `group-access` | **yes** | Sara gets "Permission denied" on a project folder | `id`, `usermod -aG` | 4 |
| `locked-user` | **yes** | bob cannot log in | `passwd -S`, `chage -l`, `usermod` | 4, 6 |
| `exec-denied` | no | Script: "Permission denied", then cannot read data | `ls -l`, `chmod u+x`, `chmod u+r` | 5 |
| `open-777` | no | Audit: everyone can read and change the project folder | `chmod -R o-rwx`, setgid `2770` | 5 |
| `acl-leak` | no | External collaborator can read a file | `getfacl`, `setfacl -x` / `-b` | 5 |
| `ssh-modes` | no | `.ssh` is ignored: bad ownership or modes | `chmod 700`/`600` | 3, 5 |
| `missing-tool` | **yes** | `tree` has disappeared | `rpm -q`, `dnf install` | 6 |
| `cpu-hog` | no | Node very slow; a worker ignores a plain `kill` | `ps --sort=-%cpu`, `top`, `kill -9` | 7 |
| `runaway-cron` | no | A file grows by one line every minute | `crontab -l`, `crontab -e` | 7 |
| `crlf-script` | no | `bad interpreter: /bin/bash^M` | `cat -A`, `sed 's/\r$//'` | 8 |
| `unset-guard` | no | Review: `rm -rf "$OUTDIR"/*` with OUTDIR unset | `${VAR:?}`, `set -u` | 8 |
| `service-failed` | **yes** | Clock drifting, time service will not stay up | `journalctl`, config files | 8, 6 |

"No" in the sudo column means the fix needs no sudo: the learner works as a normal user in `~/fault-lab/<name>/`. "Yes" exercises say so in their ticket.

## Answer key

Each entry lists what is planted, how to diagnose, the fix, and points for the debrief. The exact ticket text and the fixed-check are in `inject-fault.sh` (the `ticket_*` and `check_*` functions).

---

### `disk-full`

**Planted:** a 64 MB filesystem (loop-mounted, no reserved space) at `/data/app`, owned by the learner who ran `sudo inject-fault`. It holds `config.yml`, a legitimate 12 MB `logs/app-2026.log`, and a large `logs/core.dump.tmp` that fills the rest.

**Diagnose**

1. `df -h /data/app` shows the filesystem at 100%.
2. `du -sh /data/app/*` and `ls -lh /data/app/logs` show where the space went.
3. The large `core.dump.tmp` is the culprit.

**Fix:** remove (or truncate) `/data/app/logs/core.dump.tmp`.

**Debrief**

- Freeing the 12 MB log would also pass the check. Ask which file was safe to delete and why: a temporary dump versus an application log.
- `df` tells you which filesystem is full, `du` tells you where the data is.
- Ask what they would tell the user, and whether the dump needs investigating.

---

### `service-failed`

**Planted:** in `/etc/chrony.conf`, `driftfile` is misspelled as `driftfle` (or a bad line is added if no `driftfile` exists), and `chronyd` is restarted so that it fails.

**Diagnose**

1. `chronyc tracking` reports it cannot talk to the daemon.
2. `systemctl status chronyd` shows a failed unit.
3. `journalctl -u chronyd` names the unrecognized directive and its line.
4. Inspect `/etc/chrony.conf` and find the typo.

**Fix:** correct the directive, then `sudo systemctl restart chronyd`.

**Debrief**

- Reading the log first beats guessing.
- Ask why a wrong clock matters later (chapter 7: munge rejects credentials when clocks differ).
- Suggest `chronyc makestep` after the service is back to correct a large offset.

---

### `locked-user`

**Planted:** `usermod -L -e 1 bob`: bob's password is locked and his account is expired. It affects only the node where it was planted.

**Diagnose**

1. `passwd -S bob` shows the status as locked (`LK`).
2. `chage -l bob` shows the account expired (the expiry date is in 1970).
3. `su - bob` reports that the account has expired.

**Fix:** `sudo usermod -U bob` and `sudo usermod -e "" bob` (or `sudo chage -E -1 bob`)

**Debrief**

- Two separate mechanisms are in play. Fixing only one still leaves bob locked out.
- Accounts are local on each node (no LDAP in the lab), so the fix is needed on every affected node. Link this to why centralized identity matters.

---

## Course exercises (days 1 to 5)

The same shape as above: what is planted, the diagnosis, the fix. All of these live in `~/fault-lab/<name>/` and are fixed without sudo, except where marked. The exact ticket text and the fixed-check are in `inject-fault.sh`.

| Exercise | Planted | Fix | Debrief point |
|---|---|---|---|
| `lost-errors` | `run-sim.sh` writes `RESULT:` to stdout and `ERROR:` to stderr; `results.txt` holds only the results | `./run-sim.sh > results.txt 2>&1`, or `2> errors.txt` | `>` only takes stream 1. `2>&1 > file` still shows errors on screen: order matters |
| `hidden-bloat` | 80 MB in `.cache/` and `.conda/` of a folder limited to 20 MB; `data.csv` and `notes.txt` must stay | `du -sh .[!.]* * \| sort -h`, delete the dot folders | Caches hide in dot folders; do not delete the user's data |
| `disk-full` | see above | remove `core.dump.tmp` | |
| `dangling-link` | `scratch` is a symlink to `purged/noura`, which was deleted | `mkdir -p purged/noura`, or relink | A dangling link shows in `ls` but cannot be entered; `ls -l` shows the target |
| `too-many-files` | 3000 empty files in `spool/` | `tar -czf spool.tar.gz spool`, verify with `tar -tzf`, then remove the files | Inodes, `df -i`, archives instead of many small files |
| `log-hunt` | 80 job logs; some contain `CUDA out of memory`; four kinds of `ERROR` line with different frequencies (the answers are random each time) | `grep -l ... \| wc -l`; `grep -h ERROR \| sort \| uniq -c \| sort -rn \| head -1` | Count first, then dig in. The learner writes `answers.txt`; the check recomputes the truth from the logs |
| `bulk-sed` | 30 `job_NN.sbatch`; three use `-t 24:00:00` instead of `--time=24:00:00` | `sed -i.bak` on the common form, then `grep -l 24:00:00` finds the three odd ones | Always verify a bulk edit; `.bak` files are the undo |
| `group-access` (**sudo**) | user `sara` (in `hpc-users`), group `climate`, `/projects/climate` mode 2770 | `sudo usermod -aG climate sara` | `-a` matters: `-G` alone replaces her other groups (the check requires `hpc-users` to remain); the new group applies at next login |
| `exec-denied` | `run-job.sh` mode 644 and `data.csv` mode 000 | `chmod u+x run-job.sh`, `chmod u+r data.csv` | Two separate problems; read the error each time |
| `open-777` | `project/` and its files are mode 777 | `chmod -R o-rwx project` and `chmod 2770 project` | Least privilege; the setgid bit passes the group to new files |
| `acl-leak` | `results.h5` has mode 640 plus an ACL entry for another lab user (or `nobody`) | `getfacl`, then `setfacl -x u:<user> results.h5` (or `-b`) | The `+` in `ls -l` means an ACL; `-x` removes one entry, `-b` all |
| `ssh-modes` | a fake home with `.ssh/` mode 777, key and `authorized_keys` mode 666 | `chmod 700 .ssh`, `chmod 600` the key and `authorized_keys`, `chmod go-w` the home | sshd refuses keys when the modes are too open. The exercise uses a copy, so the real login cannot break |
| `missing-tool` (**sudo**) | `dnf remove tree` | `sudo dnf install tree` | Needs internet; `rpm -q`, `rpm -ql` to confirm |
| `cpu-hog` | `sim-worker.sh` runs as the learner in a busy loop and ignores SIGTERM | `ps aux --sort=-%cpu \| head`, then `kill -9 <PID>` | Signal 15 versus 9; the node stays usable (the VM has 1 CPU, so it feels slow) |
| `runaway-cron` | a crontab line appends to `tick.log` every minute (marked `# hpc-lab fault`) | `crontab -e` and delete that line | Do not use `crontab -r` blindly: it removes every job. The learner's other jobs are left in place |
| `crlf-script` | `backup.sh` has Windows line endings | `sed -i 's/\r$//' backup.sh` | `cat -A` shows `^M`; `dos2unix` is not installed by default |
| `unset-guard` | `cleanup.sh` runs `rm -rf "$OUTDIR"/*` | `${OUTDIR:?OUTDIR is not set}` or `set -u` or an explicit test | With OUTDIR empty the line is `rm -rf /*`. The check never runs the real `rm`: it substitutes a function that only prints |

---


## Chapter 10 - Containers (check-yourself answers)

The chapter plants no faults. The expected observations:

| Step | Expected |
|---|---|
| Part 1 | The container has far fewer packages than the host (about 140 vs several hundred); `uname -r` identical inside and out; the container's `sleep` appears in the host `ps` |
| Part 3, no `:Z` | `Permission denied` writing to `~/work` (label `user_home_t`) |
| Part 3, with `:Z` | Works; label becomes `container_file_t`; the file is owned by the learner's UID; `uid_map` maps container 0 to the learner |
| Part 3, `:Z` rule | `:Z` relabels the whole folder; use it only on a small folder made for the container, not on `/etc` or the whole home |
| Part 5 | The image travels with `podman save`, `scp` and `podman load`; the same image runs on both nodes; the hostname printed is the node's (via `--hostname`) |
| Part 6 | `output.txt` holds the sorted counts (`2 apple`, `1 banana`, `1 cherry`); the failing run prints `exit=3` |
| Part 7 (optional, needs Slurm) | The job's `.out` file shows the Rocky release, the learner's own username and a compute node's name |

If Part 3 does not deny the first write, SELinux is not enforcing on that node (`getenforce`).

---

## Chapters 11 to 13 - OpenMP, Open MPI and Slurm jobs (expected observations)

The chapters plant no faults.

| Step | Expected |
|---|---|
| Ch 11 Part 1 | `nproc` is 1, so one thread by default; `OMP_NUM_THREADS=4` gives four lines in a changing order. Building without `-fopenmp` fails to link `omp_get_thread_num` |
| Ch 11 Part 2 | `race` is right with 1 thread and usually wrong (and different per run) with 2 or more; `fixed` (reduction) is always 500000500000 |
| Ch 11 Part 3 | pi is 3.1415926536 at every thread count; time does not drop (one CPU) |
| Ch 12 Part 1 | `-np 4` fails with "not enough slots"; `--oversubscribe` works |
| Ch 12 Part 2 | With `authorized_keys` hidden, ssh asks for a password or `mpirun` reports that it could not start the daemons |
| Ch 12 Part 3 | Without `--prefix`, the remote node reports it cannot find `orted`; with it, one line from each node. A hang points at the network interface, fixed by the two `OMPI_MCA_*_tcp_if_include` variables. `--map-by node` alternates ranks between nodes |
| Ch 12 Part 4 | `ring` prints a token of 103 with 4 ranks; `pi` with 2 ranks on 2 nodes takes about half the 1-rank time |
| Ch 12 Part 5 | `hybrid` prints 2 ranks with 2 threads each, one rank per node |
| Ch 13 Parts 1-3 | `show_map.sh` reports: A one process with 4 threads (OpenMP), B 4 ranks (MPI), C 2 ranks x 2 threads (hybrid); everything on `compute1`, `cpu0` |
| Ch 13 Part 4 | `sacct` shows `NNodes` 1 and `AllocCPUS` 1 for all three jobs |
| Ch 13 Part 5 | Without `--oversubscribe` job B fails with "not enough slots" |

The code and commands have not been run on a live cluster yet. Run Chapters 11 to 13 once after `vagrant up` and adjust timings if your hardware differs.

