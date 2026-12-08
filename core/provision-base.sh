#!/usr/bin/env bash
# provision-base.sh - base setup for one lab VM (Rocky Linux 9).
#
# The Vagrantfile runs this as root on every node. The node names and IP addresses are in
# nodes.txt; the lab password is set just below.
#
# What it does: hostname and /etc/hosts, swap, packages, time sync, firewall and SELinux
# settings, SSH password login, lab users (local accounts, local homes), and the lab tools.
# Every node is a plain, independent Linux VM: there is no shared storage.
# Works on Rocky Linux 9 (dnf) and on Ubuntu/Debian (apt); see LAB_OS in the Vagrantfile.
# It does NOT install Slurm (chapter 7) and does NOT create SSH keys (chapter 3).
#
# Safe to run more than once.
set -euo pipefail

# ---- settings: edit here ----------------------------------------------------
PROJECT_DIR=/projects/proj-a     # group project folder, created on every node
PASSWORD=hpclab
# -----------------------------------------------------------------------------

LAB_ROOT=/vagrant                 # this folder, shared into the VM by Vagrant
CORE_DIR="$LAB_ROOT/core"
NODES="$(grep -vE '^\s*(#|$)' "$LAB_ROOT/nodes.txt" | awk '{print $1"="$2}' | tr '\n' ' ')"

# This node: its name is the hostname Vagrant set; the node called "login" is the login node.
LAB_NODE="$(hostname -s)"
LAB_ROLE=compute; [ "$LAB_NODE" = login ] && LAB_ROLE=login
for pair in $NODES; do
  if [ "${pair%%=*}" = "$LAB_NODE" ]; then LAB_IP="${pair#*=}"; fi
done
: "${LAB_IP:?$LAB_NODE is not listed in nodes.txt}"
SUBNET="${LAB_IP%.*}.0/24"

log() { echo "[$LAB_NODE] $*"; }

# Rocky/RHEL family (dnf) or Debian/Ubuntu family (apt): the service names differ.
if command -v apt-get >/dev/null 2>&1; then
  OS_FAMILY=debian; SVC_SSH=ssh;  SVC_TIME=chrony;  SVC_CRON=cron;  TIME_CONF=/etc/chrony/chrony.conf
else
  OS_FAMILY=rhel;   SVC_SSH=sshd; SVC_TIME=chronyd; SVC_CRON=crond; TIME_CONF=/etc/chrony.conf
fi

# ---- hostname and /etc/hosts ------------------------------------------------
hostnamectl set-hostname "$LAB_NODE"
# Some boxes map the node's own name to a 127.x.x.x address, which breaks cluster software.
sed -i -E "/^127\.[0-9]+\.[0-9]+\.[0-9]+[[:space:]]+${LAB_NODE}([[:space:]]|\$)/d" /etc/hosts
sed -i '/# BEGIN hpc-lab/,/# END hpc-lab/d' /etc/hosts
{
  echo "# BEGIN hpc-lab"
  for pair in $NODES; do echo "${pair#*=} ${pair%%=*}"; done
  echo "# END hpc-lab"
} >> /etc/hosts
log "hostname and /etc/hosts set"

# ---- swap: 1 GB of RAM is tight while software installs ---------------------
if [ -z "$(swapon --show --noheadings)" ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=1024 status=none
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
  swapon /swapfile
  echo '/swapfile none swap defaults 0 0' >> /etc/fstab
  log "1 GiB swap file enabled"
fi

# ---- packages ---------------------------------------------------------------
# Upgrade OpenSSH first. Installing packages upgrades openssl, and an older sshd that is
# still running would then reject new connections.
log "installing packages (needs internet access)"
if [ "$OS_FAMILY" = rhel ]; then
  dnf -y upgrade openssh openssh-clients openssh-server >/dev/null
  systemctl restart sshd
  dnf -y install chrony cronie rsync tar gzip vim-enhanced nano tree lsof strace \
    psmisc procps-ng bind-utils iproute iputils net-tools bash-completion man-db quota acl at bzip2 zip unzip python3 >/dev/null
else
  export DEBIAN_FRONTEND=noninteractive
  # Some Ubuntu boxes ship systemd-resolved with DNSSEC=yes, and then names fail to resolve
  # ("DNSSEC validation failed: missing-key") on a lab network. Plain DNS is fine here.
  if systemctl is-active --quiet systemd-resolved; then
    mkdir -p /etc/systemd/resolved.conf.d
    printf '[Resolve]\nDNSSEC=no\n' > /etc/systemd/resolved.conf.d/10-lab.conf
    systemctl restart systemd-resolved
  fi
  apt-get update -qq >/dev/null
  apt-get -y -qq install openssh-server >/dev/null
  systemctl restart "$SVC_SSH"
  apt-get -y -qq install chrony cron rsync tar gzip vim nano tree lsof strace \
    psmisc procps dnsutils iproute2 iputils-ping net-tools bash-completion man-db quota acl at bzip2 zip unzip python3 >/dev/null
fi
systemctl enable --now "$SVC_CRON" atd "$SVC_TIME" >/dev/null 2>&1

# ---- firewall (Rocky: firewalld; Ubuntu ships with no active firewall) ------
if systemctl is-active --quiet firewalld; then
  firewall-cmd --permanent --zone=trusted --add-source="$SUBNET" >/dev/null
  firewall-cmd --reload >/dev/null
fi

# ---- SSH: password login, so learners can set up keys themselves in chapter 3 ----
mkdir -p /etc/ssh/sshd_config.d
printf 'PasswordAuthentication yes\n' > /etc/ssh/sshd_config.d/01-lab.conf   # read first, so it wins over cloud images' 'no'
systemctl reload "$SVC_SSH"

# ---- lab groups and users (same IDs on every node; the lab has no LDAP) -----
getent group hpc-users >/dev/null || groupadd -g 2000 hpc-users
getent group proj-a    >/dev/null || groupadd -g 2100 proj-a
for entry in alice:2001:proj-a bob:2002:proj-a carol:2003:hpc-users; do
  IFS=: read -r user uid group <<< "$entry"
  if ! id "$user" >/dev/null 2>&1; then
    useradd -u "$uid" -g hpc-users -G "$group" -m -s /bin/bash "$user"
  fi
  echo "$user:$PASSWORD" | chpasswd
done
mkdir -p "$PROJECT_DIR"
chown root:proj-a "$PROJECT_DIR"
chmod 2770 "$PROJECT_DIR"
log "lab users ready: alice, bob, carol (password: $PASSWORD)"

# ---- lab tools: everything in core/bin and modules/*/bin, without the .sh ---
for f in "$CORE_DIR"/bin/* "$LAB_ROOT"/modules/*/bin/*; do
  install -m 0755 "$f" "/usr/local/bin/$(basename "${f%.sh}")"
done
# RHEL's sudo ignores /usr/local/bin by default; 'sudo inject-fault' needs it (harmless on Ubuntu).
mkdir -p /etc/sudoers.d
echo 'Defaults secure_path = /usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' > /etc/sudoers.d/90-lab-path
chmod 440 /etc/sudoers.d/90-lab-path

# ---- remember what this node is (lab-verify, slurm-verify and the Slurm provisioner read this file) --
cat > /etc/hpc-lab-release <<EOT
LAB_NODE=$LAB_NODE
LAB_ROLE=$LAB_ROLE
LAB_IP=$LAB_IP
LAB_NODES=${NODES// /,}
LAB_PROJECT=$PROJECT_DIR
LAB_OS_FAMILY=$OS_FAMILY
LAB_SVC_TIME=$SVC_TIME
LAB_SVC_CRON=$SVC_CRON
LAB_SVC_SSH=$SVC_SSH
LAB_TIME_CONF=$TIME_CONF
LAB_STAGE=/srv/hpc-lab
EOT

log "base setup complete. Check with: lab-verify"
