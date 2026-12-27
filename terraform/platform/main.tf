# Cluster-level resources, applied with the platform token (scripts/tf-platform.sh).
# Kept out of the routine root module: the routine token lacks Sys.Modify and
# Datastore.AllocateTemplate on purpose (docs/neon.md, "Platform token").
terraform {
  required_version = ">= 1.5"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.126"
    }
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = var.proxmox_platform_api_token
  insecure  = true
}

# Enables the Proxmox firewall service so per-guest rules apply (VM neon,
# terraform/neon-vm.tf). Every policy stays ACCEPT: the host and the guests
# whose NIC has firewall=0 (all the LXCs) keep their current traffic. After
# the first apply, check https://192.168.1.32:8006 and SSH to gallium from
# thallium; the NUC console is the fallback if either fails.
resource "proxmox_virtual_environment_cluster_firewall" "cluster" {
  enabled        = true
  input_policy   = "ACCEPT"
  output_policy  = "ACCEPT"
  forward_policy = "ACCEPT"
}

# Debian 13 genericcloud image for VMs (disk import_from). Pinned build and
# SHA-512 from https://cloud.debian.org/images/cloud/trixie/<build>/SHA512SUMS.
# A new build is a new file: bump debian_cloud_build and its checksum together,
# then update neon_vm_image_file_id in terraform/terraform.tfvars.
resource "proxmox_download_file" "debian_13_genericcloud" {
  node_name          = var.proxmox_node
  datastore_id       = "local"
  content_type       = "import"
  url                = "https://cloud.debian.org/images/cloud/trixie/${var.debian_cloud_build}/debian-13-genericcloud-amd64-${var.debian_cloud_build}.qcow2"
  file_name          = "debian-13-genericcloud-amd64-${var.debian_cloud_build}.qcow2"
  checksum           = var.debian_cloud_sha512
  checksum_algorithm = "sha512"
  overwrite          = false
}

output "debian_13_genericcloud_file_id" {
  value = proxmox_download_file.debian_13_genericcloud.id
}
