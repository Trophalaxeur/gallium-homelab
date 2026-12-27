proxmox_endpoint = "https://192.168.1.32:8006"
proxmox_token_id = "terraform@pve!terraform_token"
proxmox_node     = "gallium"
proxmox_ip       = "192.168.1.32"

adguard_ip   = "192.168.1.53"
adguard_vmid = 100
gateway      = "192.168.1.1"

lxc_template  = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
lxc_datastore = "local-zfs"

ssh_public_key = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBCi8H3FQL1BL4XSLlyRZ2yauY0hzXyivdGk3Ho34D7jmtNZ9GzgpN4qoHY8bj8mtvy+i3V+n7exqx6pEvdmA6nY= flefevre@thallium-tpm"

neon_vmid         = 101
neon_ip           = "192.168.1.60"
neon_lxc_template = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"

neon_vm_vmid          = 109
neon_vm_ip            = "192.168.1.69"
neon_vm_image_file_id = "local:import/debian-13-genericcloud-amd64-20261217-2695.qcow2"

# No secret here: proxmox_api_token comes from the infra vault through scripts/tf.sh.
