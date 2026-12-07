#!/usr/bin/env bash
# provision.sh (module 05-containers) - get a lab node ready for the containers chapter.
#
# Run it on every node, login node first (it stages the practice image, and the compute node copies it):
#   vagrant provision login    --provision-with containers
#   vagrant provision compute1 --provision-with containers
#
# What it does:
#   - install Podman (Rocky AppStream)
#   - give the 'vagrant' user a subordinate UID/GID range, which rootless Podman needs
#   - enable lingering for 'vagrant', so /run/user/<uid> exists for batch jobs
#   - login node: pull the practice image once and save it to /srv/hpc-lab/containers-lab/rockylinux-9.tar,
#     the offline fallback for learners who cannot reach a registry; compute nodes copy that
#     file from the login node over SSH (nodes share no storage; user alice, password hpclab)
#   - install container-verify (for labs built before this module existed)
#
# Safe to run more than once.
set -euo pipefail

IMAGE=docker.io/library/rockylinux:9

log() { echo "[containers] $*"; }

. /etc/hpc-lab-release
STAGE="${LAB_STAGE:-/srv/hpc-lab}/containers-lab"

log "preparing $LAB_NODE ($LAB_ROLE)"

# ---- packages -----------------------------------------------------------------
dnf -y install podman shadow-utils >/dev/null

# ---- rootless Podman: subordinate IDs for the learner account ----------------
for u in vagrant; do
  grep -q "^$u:" /etc/subuid 2>/dev/null || usermod --add-subuids 100000-165535 "$u"
  grep -q "^$u:" /etc/subgid 2>/dev/null || usermod --add-subgids 100000-165535 "$u"
done

# ---- keep /run/user/<uid> present without a login: batch jobs (Slurm) have no session, and rootless Podman needs it
loginctl enable-linger vagrant

# ---- stage the practice image for offline use (pulled on login, copied to the others) ----
if [ "$LAB_ROLE" = login ]; then
  mkdir -p "$STAGE"
  if [ -s "$STAGE/rockylinux-9.tar" ]; then
    log "practice image already staged (skipping the pull)"
  else
    log "pulling $IMAGE"
    podman pull -q "$IMAGE" >/dev/null
    podman save -o "$STAGE/rockylinux-9.tar" "$IMAGE"
  fi
else
  mkdir -p "$STAGE"
  if [ -s "$STAGE/rockylinux-9.tar" ]; then
    log "practice image already copied (skipping)"
  else
    command -v sshpass >/dev/null || { dnf -y install epel-release >/dev/null; dnf -y install sshpass >/dev/null; }
    sshpass -p hpclab scp -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      "alice@login:$STAGE/rockylinux-9.tar" "$STAGE/rockylinux-9.tar" \
      || { echo "Could not copy the practice image from the login node. Run this provisioner on login first."; exit 1; }
  fi
fi
chmod 755 "$(dirname "$STAGE")" "$STAGE"; chmod 644 "$STAGE/rockylinux-9.tar"

# ---- the check tool -----------------------------------------------------------
install -m 0755 /vagrant/modules/05-containers/bin/container-verify.sh /usr/local/bin/container-verify

log "done. Check with: container-verify"
