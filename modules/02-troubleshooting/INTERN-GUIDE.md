# Troubleshooting practice: a short guide for interns

You will get a small problem on a Linux machine, just like a real support ticket. Your job: find out what is wrong and fix it, **using the normal user account, without `sudo`**.

You need nothing else than a terminal on the lab VM (`vagrant ssh login`) and the commands you learned in the Linux course.

## The 4 steps

**1. Start an exercise** (this is the only step that needs `sudo`):

```bash
sudo inject-fault random
```

You see a ticket, for example:

```text
  | I cannot enter my scratch folder: 'cd .../scratch' says 'No such file or directory'...

You do NOT need sudo to fix this one. Work as your normal user.
Work area: /home/vagrant/fault-lab/dangling-link
```

Read it twice. The ticket tells you the symptom, not the cause. The **work area** is the folder where the problem lives.

**2. Investigate and fix it.** Use the commands from the course. Change one thing at a time, and write down what you tried, in order.

**3. Check yourself** (no `sudo`):

```bash
fault-status
```

- `NOT FIXED YET`: keep going.
- `FIXED`: well done, go to step 4.

**4. Write your note** (a few lines, in your own words):

1. What the user reported.
2. What you checked, in order.
3. The root cause.
4. What you changed to fix it.

## If you are stuck

| What you need | Command | Needs sudo? |
|---|---|---|
| Read the ticket again | `fault-status --ticket` | no |
| A small hint | `fault-status --hint` | no |
| The full answer (last resort) | `sudo inject-fault --reveal` | **yes** |

Try the hint before you ask for the answer. You learn most while you are stuck.

## Start over or do the next one

```bash
sudo inject-fault --revert      # undo the problem and clean up
sudo inject-fault random        # get a new one
```

You can only have one problem at a time. If you reboot the VM during an exercise, run `--revert` first.

## Choose your own topic

```bash
inject-fault list                # no sudo needed
sudo inject-fault <name>         # for example: sudo inject-fault bulk-sed
```

The list shows the course day and chapter of each exercise, so you can practise the topic you feel least sure about. Four exercises are marked **needs sudo** in the list: for those, the ticket says you must use `sudo` for the fix (a user's group, a missing package, a broken service). `random` never gives you those; ask for them by name.

## Rules of the game

- Work as your normal user. Use `sudo` only where the ticket says so.
- Do not edit the files in `/usr/local/bin` or `/var/lib/hpc-lab`. They are the exercise machinery, not part of the problem.
- Do not delete data that the ticket says to keep.
- Some problems make the machine slow on purpose (a runaway process). Stopping it is the exercise.
- One exercise is a code review (`unset-guard`). Do **not** test it by running the script with the variable unset; that is exactly the mistake it is about.

## Quick cheat sheet

| I want to... | Command |
|---|---|
| start a random exercise | `sudo inject-fault random` |
| see all exercises | `inject-fault list` |
| am I done? | `fault-status` |
| ticket / hint | `fault-status --ticket` / `--hint` |
| answer / undo | `sudo inject-fault --reveal` / `--revert` |
