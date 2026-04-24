# -*- mode: ruby -*-
# vi: set ft=ruby :

Vagrant.configure("2") do |config|
  config.vm.box = "theorigamicorporation/talos-virtualbox"

  # Talos has no SSH — all interaction is via talosctl / kubectl.
  config.vm.communicator = "none"

  # Forward Talos API and Kubernetes API to localhost.
  # Use output/talosconfig and output/kubeconfig (generated during `make build`)
  # to interact with the cluster.
  config.vm.network "forwarded_port", guest: 50000, host: 50000, id: "talos-api"
  config.vm.network "forwarded_port", guest: 6443,  host: 6443,  id: "k8s-api"

  config.vm.provider "virtualbox" do |vb|
    vb.name   = "talos"
    vb.memory = 4096
    vb.cpus   = 2
    vb.gui    = false

    vb.customize ["modifyvm", :id, "--audio-enabled", "off"]
    vb.customize ["modifyvm", :id, "--usb", "off"]
  end
end
