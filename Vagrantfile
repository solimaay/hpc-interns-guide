# -*- mode: ruby -*-
# HPC Intern Lab: 1 login node + 1 compute node, Rocky Linux 9, about 1 GB RAM and 1 CPU each.
#
#   LAB_OS=ubuntu vagrant up    builds Ubuntu 22.04 nodes instead (the Linux chapters and fault tools
#                               work on both; the Slurm, containers and MPI modules are Rocky only)
#
#   vagrant up        builds the nodes (login first); the first run downloads the box
#
# The nodes are listed in nodes.txt. The setup itself is in core/provision-base.sh.
# This folder is shared into every VM as /vagrant, so the scripts run straight from it.
# Chapter 7 adds modules/03-slurm/provision.sh:  vagrant provision <node> --provision-with slurm
# Chapter 10 adds modules/05-containers/provision.sh:  vagrant provision <node> --provision-with containers
# Chapters 11-12 add modules/06-parallel/provision.sh:  vagrant provision <node> --provision-with parallel

NODES = File.readlines(File.join(__dir__, 'nodes.txt')).reject { |l| l =~ /^\s*(#|$)/ }.map(&:split)

# Nodes are built one after another (login first); each one is an independent VM.
ENV['VAGRANT_NO_PARALLEL'] = 'yes'

Vagrant.configure('2') do |config|
  config.vm.box = ENV['LAB_BOX'] || { 'rocky' => 'generic/rocky9', 'ubuntu' => 'generic/ubuntu2204' }.fetch(ENV.fetch('LAB_OS', 'rocky'))
  config.vm.boot_timeout = 600

  NODES.each do |name, ip|
    config.vm.define name, primary: name == 'login' do |node|
      node.vm.hostname = name
      node.vm.network 'private_network', ip: ip

      node.vm.provider 'virtualbox' do |vb|
        vb.name = "hpc-#{name}"
        vb.memory = 1280
        vb.cpus = 1
        vb.linked_clone = true
      end
      node.vm.provider 'libvirt' do |lv, override|   # for Linux hosts without VirtualBox
        lv.memory = 1280
        lv.cpus = 1
        override.vm.synced_folder '.', '/vagrant', type: 'rsync'
      end

      node.vm.provision 'base',  type: 'shell', inline: 'bash /vagrant/core/provision-base.sh'
      node.vm.provision 'slurm', type: 'shell', inline: 'bash /vagrant/modules/03-slurm/provision.sh', run: 'never'
      node.vm.provision 'containers', type: 'shell', inline: 'bash /vagrant/modules/05-containers/provision.sh', run: 'never'
      node.vm.provision 'parallel', type: 'shell', inline: 'bash /vagrant/modules/06-parallel/provision.sh', run: 'never'
    end
  end
end
