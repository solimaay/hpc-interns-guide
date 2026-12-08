# Linux + Python practice: guide for interns

Real problems rarely stay inside one course. A Python program fails because of something on the Linux side (cron, permissions, limits, links, pipes, processes), or a Linux problem is only solved by fixing the Python code. In these exercises you need **both** courses.

You need two things: this guide and the file `inject-combo.sh`, on a practice VM (Rocky Linux or Ubuntu). Use a throw-away VM, never a real server. You fix every exercise **without** `sudo`.

## Set up (once)

Copy `inject-combo.sh` into the VM, into your home folder, and log in as your normal user. Then:

```bash
C=~/inject-combo.sh          # a shortcut, so the commands below are short
bash $C list                 # all exercises and what each needs (no sudo)
```

(If you open a new terminal, type the `C=...` line again.)

## Tell it how far you are

Every exercise needs a **Linux day** and a **Python chapter**. Say where you are and the script only offers exercises you have the skills for:

```bash
bash $C list --linux 4 --python 3             # what is open to you (no sudo)
sudo bash $C random --linux 4 --python 3      # plant a random one of those (name hidden)
```

If you give only one of the two numbers, the other is not limited. Without numbers, `random` picks from everything.

| Exercise | Linux day | Python chapter |
|---|---|---|
| `output-streams` | 1 | 3 |
| `disk-filler`, `broken-data-link` | 1 | 4 |
| `stdin-pipe`, `log-report` | 2 | 4 |
| `output-perms` | 3 | 4 |
| `cron-env`, `shebang-python` | 4 | 2 |
| `cpu-hog`, `memory-hog` | 4 | 3 |
| `too-many-files-open`, `env-not-exported` | 4 | 4 |

## The 4 steps

**1. Start an exercise** (the only step that needs `sudo`):

```bash
sudo bash $C random --linux 4 --python 3
```

You get a ticket that names what it needs, and your work area:

```text
  needs: Linux day 4, Python chapter 2 (Python tools and environment)
  | The nightly job (.../nightly.sh) works when I run it by hand, but cron's run fails ...
Work area: /home/<you>/combo-lab/cron-env
```

The ticket tells you the **symptom**, not the cause. `cd` into the work area.

**2. Investigate and fix.** Use both courses: `ls -l`, `cat -A`, `top`, `ulimit` on the Linux side; tracebacks, `print`, `pdb` on the Python side. Change one thing at a time and write down what you tried. Two exercises (`cpu-hog`, `log-report`) have a twist: `cpu-hog` has a process to stop first, `log-report` asks you to build a small program.

**3. Check yourself** (no `sudo`):

```bash
bash $C --check
```

`NOT FIXED YET` explains what is still wrong. `FIXED` means well done. The check runs your program on a **second, different data set**: a hard-coded answer fails, only a real fix passes.

**4. Write your note**: the symptom, what you checked in order, the root cause, what you changed.

## If you are stuck

| What you need | Command | Needs sudo? |
|---|---|---|
| The ticket again | `bash $C --ticket` | no |
| A small hint | `bash $C --hint` | no |
| Cause and fix (last resort) | `sudo bash $C --reveal` | **yes** |

## Next exercise

```bash
sudo bash $C --revert                         # undo and clean up
sudo bash $C random --linux 4 --python 3      # a new one
```

`--revert` deletes your work area (and stops the runaway process of `cpu-hog`). If your terminal was inside it, type `cd ~`.

## Rules of the game

- Start from your home folder (`cd ~`), then `cd` into the work area.
- Run the script with `bash $C ...`, not `./inject-combo.sh`.
- Practice VM only. On a real computer the script warns you and waits for you to type `yes`: do not.
- Never use `sudo` to fix an exercise. Do not edit `inject-combo.sh` or `/var/lib/hpc-lab`.
- Limits that a ticket calls "set by the cluster" (`ulimit -n 50`, `ulimit -v 250000`) must stay: fix the program, not the limit. The check verifies it.
- `cron-env`: you do not need to wait for cron. The check starts the job the way cron does (HOME as folder, minimal PATH).
- `cpu-hog`: a process really burns a CPU core until you stop it. `top`, `q` to leave.
- Exercises that mention "the debugger" use `python3 -m pdb`: `c` continues, `q` quits.
- One exercise at a time. If you reboot the VM during one, run `--revert` first.

## If something does not work

- **"installing python3 ..."**: the script installs `python3` (and `python3-venv` on Ubuntu) when missing: the VM needs internet.
- **"a problem is already planted"**: finish it, or `sudo bash $C --revert`.
- **"planting a problem needs sudo"**: you forgot `sudo`, or you are in a root shell. Use your own account.
- **"nothing is open for that Linux day and Python chapter"**: no exercise needs so little yet. Try higher numbers, or `bash $C list`.

## Cheat sheet

| I want to... | Command |
|---|---|
| see what is open to me | `bash $C list --linux D --python C` |
| start one | `sudo bash $C random --linux D --python C` |
| am I done? | `bash $C --check` |
| ticket / hint | `bash $C --ticket` / `bash $C --hint` |
| answer / undo | `sudo bash $C --reveal` / `sudo bash $C --revert` |
