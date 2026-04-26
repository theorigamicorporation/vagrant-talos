# vagrant-talos

Vagrant box for [Talos Linux](https://www.talos.dev/) v1.12.7, built with Packer and VirtualBox.

Boots in **maintenance mode** — no config applied, no cluster bootstrapped. Apply your own machine config to get a fresh node every time.

## Usage

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "theorigamicorporation/talos-virtualbox"

  config.vm.communicator = "none"  # Talos has no SSH

  config.vm.network "forwarded_port", guest: 50000, host: 50000, id: "talos-api"

  config.vm.provider "virtualbox" do |vb|
    vb.memory = 2048
    vb.cpus   = 2
  end
end
```

```bash
vagrant up

# Node is in maintenance mode. Apply your config:
talosctl apply-config --insecure --nodes 127.0.0.1 --file controlplane.yaml
```

## What's included

- Talos Linux v1.12.7 installed to disk (immutable, API-managed OS)
- No machine config applied — boots clean into maintenance mode every time
- Maintenance API on port 50000, ready for `talosctl apply-config --insecure`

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
1. Downloads the Talos metal raw disk image (cached at `packer/talos-base.raw`)
2. Converts it to VDI, creates a base OVF for Packer
3. Boots the VM, waits for the maintenance API on port 50000
4. Halts and packages the disk as a Vagrant box

### Test

```bash
make test
```

Boots the box, verifies the maintenance API responds, then destroys it.

### Publish

```bash
make publish
```

Requires HCP credentials in `.env` (see `.env.example`).

### Clean

```bash
make clean
```

## CI

The GitHub Actions workflow (`.github/workflows/build.yml`) builds the box on demand via `workflow_dispatch`. Requires a self-hosted runner with VirtualBox — VirtualBox does not work in GitHub-hosted runners without KVM.

## Notes on Talos

Talos has no SSH, no shell, and no package manager. All interaction goes through `talosctl` (port 50000) and `kubectl` (port 6443, once a cluster is running).

```bash
talosctl --insecure --nodes 127.0.0.1 version
talosctl --insecure --nodes 127.0.0.1 get machinestatus
```
