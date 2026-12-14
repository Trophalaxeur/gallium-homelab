proxmox_endpoint = "https://192.168.1.32:8006"
proxmox_token_id = "terraform@pve!terraform_token"
proxmox_node     = "gallium"
proxmox_ip       = "192.168.1.32"

adguard_ip   = "192.168.1.53"
adguard_vmid = 100
gateway      = "192.168.1.1"

lxc_template  = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
lxc_datastore = "local-zfs"

ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGpw+OdkwiB/HsgN7V3Vj/FNQI+tX7HsjNAPltIWdXTp flefevre@thallium"

neon_vmid         = 101
neon_ip           = "192.168.1.60"
neon_lxc_template = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"

# No secret here: proxmox_api_token comes from the infra vault through scripts/tf.sh.
