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

variable "cpus" {
  type    = number
  default = 2
}

variable "memory" {
  type    = number
  default = 4096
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
  default = "2.0.0"
}

variable "publish" {
  type    = bool
  default = false
}

# Uses the pre-built OVF from packer/scripts/prep.sh (metal-amd64.raw.zst
# converted to VDI). Talos is already installed on the disk — no installer
# image pull needed, so there are no ghcr.io network dependencies during build.
source "virtualbox-ovf" "talos" {
  source_path           = "${path.root}/talos-base.ovf"
  vm_name               = var.vm_name
  communicator            = "none"
  virtualbox_version_file = ""
  guest_additions_mode    = "disable"
  headless              = var.headless
  output_directory      = "${path.root}/../output-talos"

  vboxmanage = [
    ["modifyvm", "{{ .Name }}", "--memory", "${var.memory}"],
    ["modifyvm", "{{ .Name }}", "--cpus", "${var.cpus}"],
    # Port-forward Talos API and Kubernetes API to localhost for talosctl access.
    ["modifyvm", "{{ .Name }}", "--natpf1", "talos-api,tcp,,50000,,50000"],
    ["modifyvm", "{{ .Name }}", "--natpf1", "k8s-api,tcp,,6443,,6443"],
  ]

  shutdown_command = ""
  shutdown_timeout = "5m"
}

build {
  sources = ["source.virtualbox-ovf.talos"]

  provisioner "shell-local" {
    environment_vars = [
      "VM_NAME=${var.vm_name}",
      "TALOS_VERSION=${var.talos_version}",
      "OUTPUT_DIR=${path.root}/../output",
    ]
    script = "${path.root}/scripts/provision.sh"
  }

  # Chain: vagrant always runs (creates .box); registry only appended when publishing.
  post-processors {
    post-processor "vagrant" {
      output = "talos-virtualbox.box"
    }

    dynamic "post-processor" {
      for_each = var.publish ? [1] : []
      labels   = ["vagrant-registry"]
      content {
        box_tag             = "theorigamicorporation/talos-virtualbox"
        version             = var.box_version
        version_description = "Talos Linux ${var.talos_version} for VirtualBox. Boots in maintenance mode — apply your own machine config via talosctl apply-config --insecure."
        client_id           = var.hcp_client_id
        client_secret       = var.hcp_client_secret
        no_release          = false
        architecture        = "amd64"
      }
    }
  }
}
