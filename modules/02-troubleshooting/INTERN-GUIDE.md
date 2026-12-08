# Troubleshooting practice: guide for interns

You get a small problem on a Linux machine, like a real support ticket. Your job: find out what is wrong and fix it **as your normal user, without `sudo`**.

You need two things: this guide and the file `inject-fault.sh`, on a practice VM (Rocky Linux or Ubuntu). Use a throw-away VM, never a real server.

## Set up (once)

Copy `inject-fault.sh` into the VM, into your home folder, and log in as your normal user. Then:

```bash
F=~/inject-fault.sh          # a shortcut, so the commands below are short
bash $F list                 # shows all exercises (no sudo)
```

(If you open a new terminal, type the `F=...` line again.)

## The 4 steps

**1. Start an exercise.** This is the only step that needs `sudo`:

```bash
sudo bash $F random
```

You get a ticket, for example:

```text
  | I cannot enter my scratch folder: 'cd .../scratch' says 'No such file or directory'...

You do NOT need sudo to fix this one. Work as your normal user.
Work area: /home/<you>/fault-lab/dangling-link
```

Read it twice. The ticket tells you the **symptom**, not the cause. The **work area** is the folder where the problem lives.

**2. Investigate and fix it.** Use the commands from the Linux course. Change one thing at a time and write down what you tried, in order.

**3. Check yourself** (no `sudo`):

```bash
bash $F --check
```

`NOT FIXED YET` means keep going. `FIXED` means well done, go to step 4.

**4. Write your note** (a few lines, in your own words):

1. What the user reported.
2. What you checked, in order.
3. The root cause.
4. What you changed to fix it.

## If you are stuck

| What you need | Command | Needs sudo? |
|---|---|---|
| Read the ticket again | `bash $F --ticket` | no |
| A small hint | `bash $F --hint` | no |
| The full answer (last resort) | `sudo bash $F --reveal` | **yes** |

Try the hint before the answer. You learn most while you are stuck.

## Next exercise, or start over

```bash
sudo bash $F --revert      # undo the problem and clean up
sudo bash $F random        # get a new one
```

`--revert` deletes your work area. If your terminal was inside it, you will see `getcwd` errors: type `cd ~` and carry on. (The script reminds you.)

Only one problem can be active at a time. If you reboot the VM during an exercise, run `--revert` first.

## Choose a topic yourself

```bash
bash $F list               # no sudo
sudo bash $F bulk-sed      # for example
```

The list shows the course day and chapter of each exercise, so you can practise what you feel least sure about. Four exercises are marked **needs sudo**: their ticket says you must use `sudo` for the fix (a user's group, a missing package, a broken service). `random` never gives you those; ask for them by name.

## Rules of the game

- Start each exercise from your home folder (`cd ~`), then `cd` into the work area the ticket shows.
- Run the script with `bash $F ...`, not `./inject-fault.sh` (the file is not executable, on purpose).
- Use a practice VM only. On a real computer the script warns you and waits for you to type `yes`: do not.
- Do not fix a no-sudo exercise with `sudo`. The check tells you if you did.
- Work as your normal user. Use `sudo` only when the ticket says so.
- Do not edit `inject-fault.sh` or the folder `/var/lib/hpc-lab`. They are the exercise machinery, not part of the problem.
- Do not delete data that the ticket says to keep.
- One exercise slows the machine down on purpose (a runaway process). Stopping it is the exercise.
- One exercise is a script review (`unset-guard`). Do **not** test it by running the script with the variable unset; that is exactly the mistake it is about.

## If something does not work

- **"installing ... " or "could not be installed"**: some exercises need a small helper package (`acl`, `cron`, `chrony`). The script installs it for you, so the VM needs internet access. Check with `sudo apt-get update` (Ubuntu) or `sudo dnf makecache` (Rocky), then plant the exercise again.
- **"a problem is already planted"**: finish it, or run `sudo bash $F --revert`.
- **"planting a problem needs sudo"**: you forgot `sudo`, or you are in a root shell. Run it from your own account: `sudo bash $F random`.

## Cheat sheet

| I want to... | Command |
|---|---|
| start a random exercise | `sudo bash $F random` |
| see all exercises | `bash $F list` |
| am I done? | `bash $F --check` |
| ticket / hint | `bash $F --ticket` / `bash $F --hint` |
| answer / undo | `sudo bash $F --reveal` / `sudo bash $F --revert` |
