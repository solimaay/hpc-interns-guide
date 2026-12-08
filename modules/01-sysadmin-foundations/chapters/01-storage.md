# Chapter 1 - Storage and filesystems

About 1 hour. You work on `login` (every node is the same plain Linux VM, so any node will do).

When a job fails with "No space left on device", or a user says "my files are gone", you need to know where data lives and how to read the disk. In this chapter you read disk usage, find what fills a filesystem, mount a filesystem yourself, and see what hides underneath a mount point.

## What you will learn

- Read disk and filesystem usage with `lsblk`, `df`, `du` and `findmnt`.
- Tell "out of bytes" from "out of inodes" and find what filled the disk.
- Mount and unmount a filesystem, and see what hides underneath a mount point.

## Before you start

- Chapter 0 is done and `lab-verify` says `HEALTHY`.
- You have a snapshot to return to: `vagrant snapshot save clean`.
- Open a terminal on your host, in the lab folder, and run `vagrant ssh login`. You are the user `vagrant`, who can use `sudo`.

Your numbers will differ; the shape of the output is what matters.

## Part 1 - Where does data live?

```bash
lsblk
df -hT -x tmpfs -x devtmpfs
```

`lsblk` lists the disks. You should see one disk (`vda` or `sda`) split into a small `/boot` partition and one big partition that holds the root filesystem `/` and swap. `df -hT` lists the filesystems that are mounted, with their type (`xfs`) and how full they are. `-h` means "human readable" and `-x` leaves out the in-memory ones you do not care about.

Now ask who is using the space. `du` adds up the size of a directory:

```bash
sudo du -h --max-depth=1 /var | sort -h | tail -4
```

`sort -h` sorts human-readable sizes, so the biggest directory is last. Two rules for later: `df` tells you **which filesystem** is full, and `du` tells you **where inside it** the data is.

## Part 2 - Bytes and inodes

Every file needs an **inode** (its record: owner, mode, size) as well as space for its bytes. A filesystem can run out of either.

```bash
df -i /
```

`IUse%` is the share of inodes in use. Millions of tiny files can use all the inodes while plenty of bytes are free, and then you get "No space left on device" with `df -h` showing the disk half empty. Whenever `df -h` looks fine and writes still fail, run `df -i`.

## Part 3 - Make and mount a small filesystem

You can practice on a small disk made from a file, without touching the real disk:

```bash
sudo dd if=/dev/zero of=/root/practice.img bs=1M count=64 status=none
sudo mkfs.ext4 -q -F /root/practice.img
sudo mkdir -p /mnt/practice
sudo mount -o loop /root/practice.img /mnt/practice
findmnt /mnt/practice
df -h /mnt/practice
```

`findmnt` shows the mount and `df` shows a 64 MB filesystem of its own. Fill it and watch what happens:

```bash
sudo chown vagrant: /mnt/practice
dd if=/dev/zero of=/mnt/practice/big.bin bs=1M count=100
df -h /mnt/practice
```

`dd` stops with "No space left on device" after about 60 MB. The filesystem is full, but the root disk is not: a full filesystem only breaks what lives on it. Free the space again with `rm /mnt/practice/big.bin` and check with `df -h`.

## Part 4 - What hides under a mount point

This is the problem users report as "my files are gone". Unmount the practice disk and write something into the empty mount point:

```bash
sudo umount /mnt/practice
ls /mnt/practice
findmnt /mnt/practice; echo "findmnt exit code: $?"
echo 'written to the root disk' | sudo tee /mnt/practice/local.txt
```

`findmnt` finds nothing (exit code 1) and `local.txt` went to the **root disk**, because nothing is mounted there. Now mount the practice disk again:

```bash
sudo mount -o loop /root/practice.img /mnt/practice
ls /mnt/practice
```

`local.txt` is not there. It still exists on the root disk, hidden underneath the mounted filesystem. Remove it so it cannot confuse anyone later:

```bash
sudo umount /mnt/practice
sudo rm /mnt/practice/local.txt
```

The lesson: a mount point that is empty looks the same as a mount point that is not mounted. Always check with `findmnt` or `df`, not just `ls`.

## Clean up

```bash
sudo rmdir /mnt/practice
sudo rm /root/practice.img
```

Run `lab-verify`. It should say `HEALTHY`.

## Check yourself

<details><summary>1. A user says their files disappeared. What is your first command?</summary>

`findmnt <directory>` (or `df -h <directory>`). If it prints nothing, or `df` shows the root disk instead of the expected one, the filesystem is not mounted. Then check `/etc/fstab`.
</details>

<details><summary>2. `df -h` shows a filesystem at 100%. Which command shows where the space went?</summary>

`du -h --max-depth=1 <mount point> | sort -h`, repeated on the biggest directory until you find it.
</details>

<details><summary>3. Writes fail with "No space left on device" but `df -h` shows 40% used. What has run out?</summary>

Inodes. Check with `df -i`. The usual cause is millions of tiny files; pack them into an archive (`tar`) or delete them.
</details>

<details><summary>4. After you mount a disk, a file you wrote while it was unmounted has vanished. Where is it?</summary>

On the disk underneath, hidden by the mount. Unmount to see it again.
</details>

## If you are stuck

- `mount` says the mount point does not exist: create it with `sudo mkdir -p`.
- Something looks wrong and you cannot undo it: restore the snapshot: `vagrant snapshot restore clean`.

## Next

[Chapter 2 - Time sync and services](02-time-and-services.md)
