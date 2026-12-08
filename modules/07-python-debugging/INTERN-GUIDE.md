# Python debugging practice: guide for interns

You get a small broken Python program, like a real support ticket. Your job: find the bug and fix it **as your normal user, without `sudo`**. Every exercise belongs to a chapter of the Python course, so you practise what you are learning right now.

You need two things: this guide and the file `inject-pybug.sh`, on a practice VM (Rocky Linux or Ubuntu). Use a throw-away VM, never a real server.

## Set up (once)

Copy `inject-pybug.sh` into the VM, into your home folder, and log in as your normal user. Then:

```bash
P=~/inject-pybug.sh          # a shortcut, so the commands below are short
bash $P list                 # all exercises, grouped by chapter (no sudo)
```

(If you open a new terminal, type the `P=...` line again.)

## Work on your current chapter

Each exercise carries the chapter number of the course. Ask for the chapter you are on:

```bash
bash $P list --chapter 3                 # what exists for chapter 3 (no sudo)
sudo bash $P random --chapter 3          # a surprise from chapter 3
sudo bash $P random --upto 4             # a surprise from chapters 2 to 4 (everything so far)
```

The ticket repeats the chapter ("Python course, chapter 3: Python basics and data handling"), so you know which part of the handbook to reread.

| Chapter | Topic | Exercises |
|---|---|---|
| 2 | Tools and environment: debugger, job scripts, venv | 3 |
| 3 | Python basics and data handling | 9 |
| 4 | Files, errors, debugging | 7 |
| 5 | Libraries (csv) | 1 |

More chapters (pandas, NumPy, Matplotlib, Dask) are added when the course material is final.

## The 4 steps

**1. Start an exercise.** This is the only step that needs `sudo`:

```bash
sudo bash $P random --chapter 3
```

You get a ticket, for example:

```text
  Python course, chapter 3: Python basics and data handling
  | add_pairs.py should add the two numbers on each line of pairs.txt, but 10 + 5 prints 105, not 15 ...

Work area: /home/<you>/py-lab/string-math
```

Read it twice. The ticket tells you the **symptom**, not the cause. The **work area** is the folder with the program (`cd` there).

**2. Reproduce, then debug.** Run the program, read the error or the wrong output, and use the method from chapter 4: read the traceback from the bottom, print the values you doubt, or step through with `python3 -m pdb`. Change one thing at a time.

**3. Check yourself** (no `sudo`):

```bash
bash $P --check
```

`NOT FIXED YET` shows what your program printed. `FIXED` means well done. The check also runs your program on a **second, different data set**: a hard-coded answer fails, only a real fix passes.

**4. Write your note** (a few lines, in your own words): the symptom, what you tried in order, the root cause, the change you made.

## If you are stuck

| What you need | Command | Needs sudo? |
|---|---|---|
| Read the ticket again | `bash $P --ticket` | no |
| A small hint | `bash $P --hint` | no |
| The cause and the fix (last resort) | `sudo bash $P --reveal` | **yes** |

## Next exercise

```bash
sudo bash $P --revert                    # undo it and clean up
sudo bash $P random --chapter 3          # a new one
```

`--revert` deletes your work area. If your terminal was inside it, type `cd ~` and carry on.

Only one exercise is active at a time. If you reboot the VM during an exercise, run `--revert` first.

## Rules of the game

- Start from your home folder (`cd ~`), then `cd` into the work area the ticket shows.
- Run the script with `bash $P ...`, not `./inject-pybug.sh`.
- Practice VM only. On a real computer the script warns you and waits for you to type `yes`: do not.
- Fix the **program** (or, where the ticket says so, the environment). Do not change the data files, except when the ticket says so; the check regenerates them.
- Never use `sudo` to fix an exercise. Python itself does not need it.
- Do not edit `inject-pybug.sh` or the folder `/var/lib/hpc-lab`.
- `leftover-breakpoint` and `scaling-pdb` use the debugger: it opens a `(Pdb)` prompt. Type `c` to continue, `q` to quit.
- `log-overwrite` damages `history.log` each time you run the program; that is how you see the bug.

## If something does not work

- **"installing python3 ..."**: the script installs `python3` (and `python3-venv` on Ubuntu) when missing, so the VM needs internet. Try `sudo apt-get update` (Ubuntu) or `sudo dnf makecache` (Rocky), then plant again.
- **"a problem is already planted"**: finish it, or run `sudo bash $P --revert`.
- **"planting a problem needs sudo"**: you forgot `sudo`, or you are in a root shell. Run it from your own account.

## Cheat sheet

| I want to... | Command |
|---|---|
| see exercises of my chapter | `bash $P list --chapter N` |
| start one of my chapter | `sudo bash $P random --chapter N` |
| am I done? | `bash $P --check` |
| ticket / hint | `bash $P --ticket` / `bash $P --hint` |
| answer / undo | `sudo bash $P --reveal` / `sudo bash $P --revert` |
