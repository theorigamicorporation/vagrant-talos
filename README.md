# vagrant-talos

Vagrant box for [Talos Linux](https://www.talos.dev/) v1.12.7, built with Packer and VirtualBox. Boots a fully bootstrapped single-node Kubernetes cluster (v1.35.4).

## Usage

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "theorigamicorporation/talos-virtualbox"

  config.vm.communicator = "none"  # Talos has no SSH

  config.vm.network "forwarded_port", guest: 50000, host: 50000, id: "talos-api"
  config.vm.network "forwarded_port", guest: 6443,  host: 6443,  id: "k8s-api"

  config.vm.provider "virtualbox" do |vb|
    vb.memory = 4096
    vb.cpus   = 2
  end
end
```

```bash
vagrant up

# Cluster is ready when vagrant up completes.
talosctl --talosconfig talosconfig --nodes 127.0.0.1 health
kubectl --kubeconfig kubeconfig get nodes
```

The `talosconfig` and `kubeconfig` files are generated into `output/` during `make build` and must be downloaded from the CI artifacts if you use the pre-built box.

## What's included

- Talos Linux v1.12.7 installed to disk (immutable, API-managed OS)
- Single-node Kubernetes v1.35.4 cluster (control plane + worker on one node)
- etcd bootstrapped and healthy
- `talosconfig` for talosctl admin access (endpoint: `127.0.0.1:50000`)
- `kubeconfig` for kubectl access (endpoint: `https://127.0.0.1:6443`)

## Building from source

### Prerequisites

- [Packer](https://www.packer.io/) >= 1.15
- [VirtualBox](https://www.virtualbox.org/) >= 7.x
- [Vagrant](https://www.vagrantup.com/) >= 2.4 (for testing)
- [talosctl](https://www.talos.dev/latest/introduction/getting-started/) >= 1.12
- `nc` (netcat) for port polling

### Build

```bash
make build
```

The build:
1. Downloads the Talos metal ISO
2. Boots a VirtualBox VM and waits for Talos maintenance mode
3. Generates a machine config targeting `127.0.0.1` (NAT port-forwarded to the VM)
4. Applies the config, installs Talos to disk, and reboots
5. Bootstraps etcd and waits for Kubernetes to be healthy
6. Exports the disk as a Vagrant box

`output/talosconfig` and `output/kubeconfig` are written locally and gitignored (they contain private key material tied to this specific build).

### Test

```bash
make test
```

### Clean

```bash
make clean
```

## CI

The GitHub Actions workflow (`.github/workflows/build.yml`) builds the box on demand via `workflow_dispatch`. Use the `self-hosted` runner option — VirtualBox does not work in GitHub-hosted runners without KVM.

The built box and credentials are uploaded as artifacts and optionally released as a GitHub Release.

## Notes on Talos

Talos is not a traditional Linux distro. There is **no SSH**, no shell, and no package manager. All interaction goes through `talosctl` (Talos API on port 50000) and `kubectl` (Kubernetes API on port 6443).

To inspect the node:

```bash
talosctl --talosconfig output/talosconfig -n 127.0.0.1 dmesg
talosctl --talosconfig output/talosconfig -n 127.0.0.1 services
talosctl --talosconfig output/talosconfig -n 127.0.0.1 get members
```
