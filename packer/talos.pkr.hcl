packer {
  required_plugins {
    virtualbox = {
      version = ">= 1.1.1"
      source  = "github.com/hashicorp/virtualbox"
    }
    vagrant = {
      version = ">= 1.1.5"
      source  = "github.com/hashicorp/vagrant"
    }
  }
}

variable "talos_version" {
  type    = string
  default = "v1.12.7"
}

variable "iso_checksum" {
  type    = string
  default = "sha256:2f66a90c631d3a63fe2d66b31f8dd32dceaa3122f0b1a56a883c05361390d729"
}

variable "cpus" {
  type    = number
  default = 2
}

variable "memory" {
  type    = number
  default = 4096
}

variable "disk_size" {
  type    = number
  default = 20480
}

variable "headless" {
  type    = bool
  default = true
}

variable "vm_name" {
  type    = string
  default = "packer-talos"
}

variable "hcp_client_id" {
  type    = string
  default = env("HCP_CLIENT_ID")
}

variable "hcp_client_secret" {
  type      = string
  default   = env("HCP_CLIENT_SECRET")
  sensitive = true
}

variable "box_version" {
  type    = string
  default = "1.0.0"
}

variable "publish" {
  type    = bool
  default = false
}

source "virtualbox-iso" "talos" {
  vm_name          = var.vm_name
  guest_os_type    = "Linux_64"
  iso_url          = "https://github.com/siderolabs/talos/releases/download/${var.talos_version}/metal-amd64.iso"
  iso_checksum     = var.iso_checksum
  communicator     = "none"
  cpus             = var.cpus
  memory           = var.memory
  disk_size        = var.disk_size
  headless         = var.headless
  output_directory = "${path.root}/../output-talos"

  vboxmanage = [
    # Port-forward Talos API and Kubernetes API so shell-local provisioners
    # can reach them from the host via 127.0.0.1 during the build.
    ["modifyvm", "{{ .Name }}", "--natpf1", "talos-api,tcp,,50000,,50000"],
    ["modifyvm", "{{ .Name }}", "--natpf1", "k8s-api,tcp,,6443,,6443"],
    ["modifyvm", "{{ .Name }}", "--audio-enabled", "off"],
    ["modifyvm", "{{ .Name }}", "--usb", "off"],
  ]

  # Talos metal ISO boots automatically into maintenance mode — no key input needed.
  boot_wait    = "15s"
  boot_command = []

  # Shutdown is handled by the provision script via talosctl; Packer waits for
  # the VM to power off naturally.
  shutdown_command = ""
  shutdown_timeout = "30m"
}

build {
  sources = ["source.virtualbox-iso.talos"]

  provisioner "shell-local" {
    environment_vars = [
      "VM_NAME=${var.vm_name}",
      "TALOS_VERSION=${var.talos_version}",
      "OUTPUT_DIR=${path.root}/../output",
    ]
    script = "${path.root}/scripts/provision.sh"
  }

  post-processor "vagrant" {
    output = "talos-virtualbox.box"
  }

  dynamic "post-processor" {
    for_each = var.publish ? [1] : []
    labels   = ["vagrant-registry"]
    content {
      box_tag             = "theorigamicorporation/talos-virtualbox"
      version             = var.box_version
      version_description = "Talos Linux ${var.talos_version} — single-node Kubernetes cluster for VirtualBox."
      client_id           = var.hcp_client_id
      client_secret       = var.hcp_client_secret
      no_release          = false
      architecture        = "amd64"
    }
  }
}
