.PHONY: all build publish test clean init

BOX_NAME := talos-virtualbox
BOX_FILE := $(BOX_NAME).box

all: build test

init:
	packer init packer/talos.pkr.hcl

build: init
	packer build packer/talos.pkr.hcl

publish: init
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
	-vagrant destroy -f 2>/dev/null
	-vagrant box remove -f $(BOX_NAME) 2>/dev/null
