.PHONY: all build publish test clean init prep

-include .env
export

BOX_NAME    := talos-virtualbox
BOX_FILE    := $(BOX_NAME).box
TALOS_VERSION ?= v1.12.7

all: build test

prep:
	TALOS_VERSION=$(TALOS_VERSION) bash packer/scripts/prep.sh

init:
	packer init packer/talos.pkr.hcl

build: prep init
	packer build packer/talos.pkr.hcl

publish: prep init
	packer build -var "publish=true" packer/talos.pkr.hcl

test: $(BOX_FILE)
	vagrant box add --force --name $(BOX_NAME) $(BOX_FILE)
	vagrant up
	talosctl --talosconfig output/talosconfig --endpoints 127.0.0.1 --nodes 127.0.0.1 health
	kubectl --kubeconfig output/kubeconfig get nodes
	vagrant destroy -f
	vagrant box remove -f $(BOX_NAME)

clean:
	rm -rf output-talos $(BOX_FILE) packer_cache output
	rm -f packer/talos-base.ovf packer/talos-base*.vmdk packer/talos-base.vdi packer/talos-base.raw
	-vagrant destroy -f 2>/dev/null
	-vagrant box remove -f $(BOX_NAME) 2>/dev/null
