# 02 - Troubleshooting

Chapter 6. A problem is planted on a node and you receive the user's ticket. You investigate with normal administration tools, fix the cause, and write up what you checked, the root cause and the fix.

The exercises follow the five days of the Linux course: files and redirection, links and archives, text processing, users and groups, permissions and ACLs, software, processes and cron, scripts and logs. Prerequisite: chapters 1 to 5 ([01-sysadmin-foundations](../01-sysadmin-foundations/README.md)).

## The rule: plant with sudo, fix without

Whoever starts an exercise runs one command with `sudo`. After that **you work as your normal user, without sudo**: the problems are planted in your own files, processes and cron jobs, in `~/fault-lab/<name>/`. Checking your progress needs no sudo either.

A few exercises genuinely need administrator rights for the fix (a user's group, a missing package, a broken system service). They are marked **[needs sudo]** in the list, and their ticket says so. `random` never picks them.

Interns: a one-page how-to is in [INTERN-GUIDE.md](INTERN-GUIDE.md).

## Tools

These are installed on every node by `vagrant up` (they live in this module's `bin/`).

| Tool | Needs sudo? | What it does |
|---|---|---|
| `inject-fault list` | no | Lists the exercises by course day and chapter |
| `sudo inject-fault random` | to plant | Plants a random exercise that needs no sudo to fix. The name stays hidden |
| `sudo inject-fault <name>` | to plant | Plants a named exercise |
| `fault-status` | no | "Am I done?" Also reminds you what to write in your note |
| `fault-status --ticket` | no | Shows the ticket (the user's complaint) again |
| `fault-status --hint` | no | A nudge, without the answer |
| `sudo inject-fault --reveal` | **yes** | The answer key: cause and fix |
| `sudo inject-fault --revert` | **yes** | Undoes the problem and cleans up |
| `collect-evidence` | no | Gathers the standard facts for a support ticket into one text file (account, storage, node health). Read-only |

## How an exercise runs

1. Plant a problem. Run it from your own account (not from a root shell). With `random` the name stays hidden, so you investigate the way you would on the job:

   ```bash
   sudo inject-fault random
   ```

   The ticket is printed, with your work area and a reminder whether sudo is needed.
2. Investigate with the tools from chapters 1 to 5 and the Linux course. Change one thing at a time and note what you find.
3. Check yourself, without sudo:

   ```bash
   fault-status          # exit code 0 = fixed, 1 = not yet, 2 = nothing planted
   fault-status --hint   # stuck? a nudge
   ```
4. When `fault-status` says `FIXED`, write your note: what the user reported, what you checked in order, the root cause, and what you changed.

Stuck for good? `sudo inject-fault --reveal` shows the cause and the fix. Try the hint and everything else first; that is where the learning is.

To start over, run `sudo inject-fault --revert`. It undoes the problem and removes `~/fault-lab/`.

## The exercises

Run `inject-fault list` for the current list. By course day:

| Day | Exercises (chapter) |
|---|---|
| 1 | `lost-errors` (1), `hidden-bloat` (1), `disk-full` (1), `dangling-link` (2), `too-many-files` (2) |
| 2 | `log-hunt` (3), `bulk-sed` (3), `group-access` (4) **[needs sudo]**, `locked-user` (4) **[needs sudo]** |
| 3 | `exec-denied` (5), `open-777` (5), `acl-leak` (5), `ssh-modes` (3 and 5), `missing-tool` (6) **[needs sudo]** |
| 4 | `cpu-hog` (7), `runaway-cron` (7), `crlf-script` (8), `unset-guard` (8), `service-failed` (8) **[needs sudo]** |
| 5 | the review lab: use `sudo inject-fault random` repeatedly and mix the days |

## Good to know

- Only one problem is active on a node at a time.
- `disk-full` and `cpu-hog` do not survive a reboot. After a reboot run `sudo inject-fault --revert` first.
- `cpu-hog` makes the node slow on purpose. Stop it, as the ticket says, with the process tools.
- `unset-guard` is checked without running your script for real: do not test it yourself with `OUTDIR` unset, that is the whole point of the exercise.
- The tools refuse to run on anything that is not a provisioned lab node.
- They work on Rocky Linux 9 and on Ubuntu/Debian (`LAB_OS=ubuntu vagrant up`). Package and service names differ: `missing-tool` uses `apt`/`dpkg` on Ubuntu, and `service-failed` is about `chrony` (config in `/etc/chrony/chrony.conf`) instead of `chronyd`.

## Check the node afterwards

`lab-verify` (from the core) should report `HEALTHY` again once the problem is fixed or reverted.
