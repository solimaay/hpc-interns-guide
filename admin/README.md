# Admin guide

For the person who runs this lab for other people (an "admin"): how the planted problems work, how to hand them out, how to recover, how to run the Slurm chapter, and how to maintain the lab. Learners need only the [lab README](../README.md) and the module READMEs.

The cause and fix of every planted problem are in [SOLUTIONS.md](SOLUTIONS.md). That file is a spoiler for learners.

## 1. How the fault system works

`inject-fault` plants one practice problem on a node and gives the learner the user's ticket. `fault-status` (which calls `inject-fault --check`) tells the learner whether it is fixed.

| Item | Detail |
|---|---|
| Installed as | `/usr/local/bin/inject-fault` and `/usr/local/bin/fault-status` on every node (from [modules/02-troubleshooting/bin/](../modules/02-troubleshooting/bin/)) |
| Needs | `sudo` to plant, reveal and revert, run from the learner's own account (sudo records who that is); a node provisioned by `core/provision-base.sh` |
| Who fixes it | The learner, **without sudo**, as a normal user: 15 of the 19 exercises live in the learner's own files, processes and cron jobs under `~/fault-lab/<name>/`. `list` and the ticket mark the exercises that really need sudo for the fix |
| State directory | `/var/lib/hpc-lab/fault/`: `active`, `user`, `ticket`, `hint` (readable by everyone, so no sudo is needed to check) and `solution` (root only) |
| Limit | One active problem per node |
| Checks | Based on the end state of the system, not on the commands used |

The exercises cover the five Linux course days (files, text and users, permissions and software, processes and logs, the Day 5 lab). `inject-fault list` shows each one with its day and chapter.

| Command | Needs sudo | Purpose |
|---|---|---|
| `inject-fault list` | no | The exercises, by day, with the "fix needs sudo" column |
| `inject-fault <name>` | **yes** | Plant a named problem |
| `inject-fault random` | **yes** | Plant a random problem among those that need no sudo to fix (name hidden) |
| `inject-fault --ticket` / `fault-status --ticket` | no | Show the ticket again |
| `inject-fault --hint` / `fault-status --hint` | no | A nudge that does not give the answer away |
| `inject-fault --check` / `fault-status` | no | Fixed? Exit 0 yes, 1 no, 2 none active |
| `inject-fault --reveal` | **yes** | Show the cause and the fix |
| `inject-fault --revert` | **yes** | Undo the problem and clear the state |

There is no confirmation prompt, so `vagrant ssh <node> -c "sudo inject-fault <name>"` works. Planted that way, the exercise lands in the `vagrant` user's `~/fault-lab/`. The learner must be the user who ran `sudo`; a root shell (`sudo -i`) is refused because the script would not know whose files to use.

The four exercises that need sudo for the fix (`group-access`, `locked-user`, `missing-tool`, `service-failed`) are never picked by `random`; name them explicitly. Their tickets say "this exercise needs sudo".

Both Rocky Linux 9 and Ubuntu 22.04 are supported (`LAB_OS=ubuntu vagrant up`); the script detects `apt-get` and switches package commands and service names. Every exercise was run on both, in a VM, as the `vagrant` user.

The `disk-full` exercise needs sudo only to plant (it mounts a small disk); the learner fixes it as the owner of the files.

### Running an exercise session

1. Make sure the lab is healthy: `lab-verify` on every node. Take a snapshot first (`vagrant snapshot save clean`).
2. Choose how problems are assigned (section 2).
3. Learners plant, investigate and report using [module 02](../modules/02-troubleshooting/README.md).
4. Debrief with the notes in [SOLUTIONS.md](SOLUTIONS.md). Ask each learner for the four-point note: what the user reported, what was checked in order, the root cause, the fix.
5. Learners run `sudo inject-fault --revert` before the next exercise.

### Reboots

State is stored on disk and survives a reboot, but some effects do not:

| Survives a reboot | Disappears at reboot |
|---|---|
| everything except `disk-full` and `cpu-hog` | `disk-full` (loop mount), `cpu-hog` (the worker process) |

After a reboot, run `sudo inject-fault --revert` to clear the state. Otherwise `fault-status` keeps reporting `NOT FIXED YET` for problems that disappeared (for example a missing `/data/app` mount).

## 2. Assigning problems

| Approach | How | Use it when |
|---|---|---|
| Self-service | Learners run `sudo inject-fault random`, or pick from `inject-fault list` | Practice; each learner gets something different |
| Named | `sudo inject-fault <scenario>` | You are demonstrating one scenario, or testing |

## 3. Checking the scenarios yourself

Run this once on your lab for every scenario you plan to use, before using it with learners. Do the fix as the learner's account, **without sudo**, wherever the list says no sudo is needed:

| Step | Expected |
|---|---|
| `sudo inject-fault <scenario>` | Prints the ticket without errors |
| The diagnose commands in [SOLUTIONS.md](SOLUTIONS.md) | Show the problem |
| `fault-status` before the fix | `NOT FIXED YET` |
| Apply the fix from the answer key | `fault-status` says `FIXED` |
| `sudo inject-fault --revert` | `The node is back to normal`, and `lab-verify` passes |

For `service-failed`, confirm the typo really stops `chronyd` on your image. For `disk-full`, confirm the loop mount works. For `missing-tool` and `cpu-hog`, confirm `dnf` can reach its repositories and that the VM stays usable while the worker runs. `acl-leak` needs the `acl` package, which `provision-base.sh` installs.

## 4. Recovery

| Situation | Action |
|---|---|
| Learner finished or gave up | `sudo inject-fault --revert` |
| Node rebooted during an exercise | `sudo inject-fault --revert`, then plant again if needed |
| `--revert` fails or the node is badly broken | `vagrant snapshot restore clean`, or `vagrant destroy -f` and `vagrant up` |
| SSH to a node is dead and `vagrant ssh` fails | Reboot the node from the hypervisor (VirtualBox: `VBoxManage controlvm hpc-<node> reset`); `/dev` and the runtime state are rebuilt at boot |
| A planted problem hit the wrong node | Run `sudo inject-fault --revert` on that node |

Tips:

- Take the snapshot before any exercise session.
- Do not run a scenario on a node that is being used for something else. Problems such as `service-failed` affect the whole node.

## 5. Adding a scenario

In [inject-fault.sh](../modules/02-troubleshooting/bin/inject-fault.sh), add a line `name|day|chapters|yes-or-no` to `SCENARIOS` (the last field says whether the fix needs sudo) and define these functions, using underscores in place of hyphens in the names. Put the learner's files under `$D` (`~/fault-lab/<name>`) so they can fix the problem without sudo:

| Function | Purpose |
|---|---|
| `ticket_<name>` | Prints the user's complaint (symptom only) |
| `hint_<name>` | One nudge that does not give the answer away |
| `solution_<name>` | Prints the cause and the fix (shown by `--reveal`) |
| `inject_<name>` | Plants the problem as root, then it is chowned to the learner. Back up anything outside `$D` that it changes under `$STATE` |
| `check_<name>` | Returns 0 when the end state is fixed. It must work without sudo for the no-sudo exercises |
| `revert_<name>` | Restores anything outside `$D` (optional; `$D` is always removed) |

Then add an entry to [SOLUTIONS.md](SOLUTIONS.md) and check the scenario as in section 3. Roll the updated script out with `vagrant provision <node> --provision-with base` (the scripts are read from the shared folder).

## 6. The Slurm chapter

Chapter 7 uses [module 03-slurm](../modules/03-slurm/README.md). You prepare the nodes; the learners build the cluster.

| When | Task | Command |
|---|---|---|
| Before the chapter | Make sure the login node can reach `download.schedmd.com` (the build downloads the source) | `vagrant ssh login -c "curl -sI https://download.schedmd.com/slurm/ \| head -1"` |
| Start of the chapter | Prepare every node, `login` first (about 10 minutes on the login node, 1 minute on the compute node) | `vagrant provision <node> --provision-with slurm` |
| During | Learners follow `/srv/hpc-lab/slurm-lab/README.txt` and use `slurm-verify` | |
| End of the chapter | Delete the staged munge key from the login node (the built packages stay) | `vagrant ssh login -c "sudo rm /srv/hpc-lab/slurm-lab/munge.key"` |

Notes:

- **Slurm is built from source.** The provisioner builds Slurm 26.05.5 once on the login node, checks the tarball's SHA-256, and puts the RPMs in `/srv/hpc-lab/slurm-lab/rpms/`. The compute node's provisioner copies the RPMs, the template, the checklist and the munge key from the login node over SSH (user `alice`, password `hpclab`, via `sshpass` from EPEL), so provision `login` first. EPEL only has 22.05, which upstream no longer supports. A repeat run skips the build; to rebuild, delete the RPMs in that directory.
- **Updating the version.** Change `DEFAULT_VERSION` and `DEFAULT_SHA256` in [provision.sh](../modules/03-slurm/provision.sh) (the checksum comes from `https://download.schedmd.com/slurm/SHA256`), read the release notes, and run the whole chapter again.
- **Build dependencies matter.** Slurm 26 builds fine without `json-c-devel`, but `slurmctld` then refuses to start (`serializer_required: could not find plugin for application/json`). `http-parser-devel` is needed to avoid `http_parser` errors in the logs. If you change the dependency list, start the daemons before you trust the build.
- **The staged key is world-readable** on the login node, a lab-only convenience. Always delete it when the chapter is done.
- **The template** uses `proctrack/linuxproc` and `task/none`, so cgroup features are not exercised, and sets `MailProg=/bin/true` because the lab has no mail system. `RealMemory=CHANGE_ME` is deliberate: learners must read `slurmd -C`.
- **The packages do not create `/etc/slurm`.** The checklist tells learners to create it.
- **Memory.** The 1280 MB nodes are enough, including the build. `slurmctld` uses about 18 MB and `slurmd` about 11 MB. Adding `slurmdbd` and MariaDB was not tested.
- **Common failures to watch for:** clocks that differ (munge), a munge key that differs between nodes, `RealMemory` larger than the node has (node drained), directories not owned by `slurm`, and a `slurm.conf` that differs between nodes. `slurm-verify` reports most of these.

## 6b. The containers chapter

Chapter 10 uses [module 05-containers](../modules/05-containers/README.md). It does not need Slurm, except for the optional Part 7 (a container as a Slurm job, which needs chapter 7 finished).

| When | Task | Command |
|---|---|---|
| Before the chapter | Make sure the login node can reach `docker.io` (the practice image is `rockylinux:9`, about 180 MB) | `vagrant ssh login -c "curl -sI https://registry-1.docker.io/v2/ \| head -1"` |
| Start of the chapter | Prepare every node, `login` first | `vagrant provision <node> --provision-with containers` |
| During | Learners run `container-verify` as `vagrant` and follow the chapter | |
| After | Nothing to clean up on shared storage except the staged image, which can stay | |

Notes:

- **Rootless, as `vagrant`.** The lab accounts have no subordinate ID range, so the chapter does not use them. The provisioner gives `vagrant` a subordinate ID range.
- **Offline fallback.** The login node saves the practice image to `/srv/hpc-lab/containers-lab/rockylinux-9.tar` and the compute node's provisioner copies it over SSH. Learners without registry access use `podman load -i`.
- **Lingering.** The provisioner runs `loginctl enable-linger vagrant` so `/run/user/<uid>` exists on compute nodes; without it rootless Podman fails inside Slurm jobs (`lstat /run/user/1000`), and the job can still show `COMPLETED`.
- **SELinux.** The chapter deliberately lets learners hit the `:Z` denial on a local folder.
- **Docker is not installed** on purpose; the Docker comparisons are text.
- **Size and memory.** The practice image is about 180 MB, and the staged tar on each node is about the same. Both fit the 1280 MB nodes; avoid much larger images.

## 6c. The OpenMP and Open MPI chapters

Chapters 11 to 13 use [module 06-parallel](../modules/06-parallel/README.md). Chapters 11 and 12 do not need Slurm; Chapter 13 needs the Slurm cluster from Chapter 7 working and submits jobs as `alice` from `~/lab13` (a copy of `modules/06-parallel/lab`).

| When | Task | Command |
|---|---|---|
| Start of the chapters | Prepare every node (about 1 minute each; needs the Rocky repositories) | `vagrant provision <node> --provision-with parallel` |
| During | Learners run `parallel-verify` and follow the chapters | |
| After | Nothing to clean up; the work folders are under alice's home and the learner removes them | |

Notes:

- **One CPU per node.** OpenMP shows no speed-up (a teaching point), and `mpirun -np 4` on one node needs `--oversubscribe`. Two ranks on two nodes do speed up.
- **Open MPI install path.** Rocky puts it in `/usr/lib64/openmpi`. Chapter 12 passes `--prefix` because SSH starts a non-login shell on the other node.
- **Network interface.** Each VM has a NAT interface with the same address and the lab network `192.168.56.0/24`. Without `OMPI_MCA_btl_tcp_if_include` and `OMPI_MCA_oob_tcp_if_include`, `mpirun` can hang. The firewall already trusts the lab subnet.
- **Chapter 13 sizing.** The jobs ask Slurm for 1 CPU and start more workers (threads, or `mpirun --oversubscribe`), because the one compute node has one CPU. `sacct` therefore shows `AllocCPUS` 1 against 4 workers, which the chapter uses as a teaching point.
- **Alice.** Chapter 12 uses `alice` because she exists on both nodes with the same home path, so the program path can be the same (the learner copies the program to `compute1` with `scp`). The chapter creates her SSH key and installs it on both nodes with `ssh-copy-id` (password `hpclab`).

## 7. Support tools for your own use

These are installed on every node and are useful when a learner asks for help or when you triage a problem.

| Tool | Use it to |
|---|---|
| `node-health` | See in one screen whether a node is healthy (Slurm state, load, memory, full disks, hung mounts, services, clock) |
| `why-pending [jobid]` | Explain a pending job's reason code in plain words and see who has to act |
| `collect-evidence <user> [jobid]` | Capture the standard facts for a ticket in one file |
| `lab-verify`, `slurm-verify`, `container-verify` | Check the lab base, the Slurm build and container readiness |
| `inject-fault --reveal` | See which problem a learner was given |

## 8. Maintaining the lab

- Scripts keep Unix line endings (`.gitattributes` enforces this on clone) and stay executable.
- After any change to a script, run `vagrant provision` on a test lab and rerun the checks in section 3.
- Keep [SOLUTIONS.md](SOLUTIONS.md) in step with the scenario functions in `inject-fault.sh`: the ticket, `check_*` and `solution_*` text are the source of truth.
- Do not commit answer keys for an exam, internal URLs, or generated files (`lab-report-*.txt`, `evidence-*.txt`, `.vagrant/`, `*.box`; the last three are covered by `.gitignore`).
