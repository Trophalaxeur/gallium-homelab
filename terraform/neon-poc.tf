variable "neon_poc" {
  description = "Optional standalone Neon pilot VM. Set in an operator-local tfvars after reserving the VM ID and isolated network."
  type = object({
    vmid          = number
    template_vmid = number
    datastore     = string
    bridge        = string
    vlan_id       = optional(number)
    ipv4_cidr     = string
    gateway       = string
    dns_servers   = list(string)
  })
  default = null

  validation {
    condition = var.neon_poc == null ? true : (
      var.neon_poc.vmid >= 100 &&
      var.neon_poc.vmid != var.neon_poc.template_vmid &&
      length(trimspace(var.neon_poc.datastore)) > 0 &&
      length(trimspace(var.neon_poc.bridge)) > 0 &&
      can(cidrnetmask(var.neon_poc.ipv4_cidr)) &&
      can(cidrnetmask("${var.neon_poc.gateway}/32")) &&
      length(var.neon_poc.dns_servers) > 0
    )
    error_message = "Supply a free VM ID, different template ID, datastore, isolated network bridge, IPv4 CIDR and gateway, and permitted DNS servers."
  }
}

resource "proxmox_virtual_environment_vm" "neon_poc" {
  for_each = var.neon_poc == null ? {} : { pilot = var.neon_poc }

  name        = "neon-poc"
  description = "Neon minimal pilot — isolated runner VM"
  node_name   = var.proxmox_node
  vm_id       = each.value.vmid
  started     = true
  on_boot     = true
  tags        = ["neon", "agents", "homelab"]

  clone {
    vm_id        = each.value.template_vmid
    full         = true
    datastore_id = each.value.datastore
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 4096
  }

  disk {
    interface    = "scsi0"
    datastore_id = each.value.datastore
    size         = 30
  }

  agent {
    enabled = true
  }

  network_device {
    bridge   = each.value.bridge
    model    = "virtio"
    firewall = true
    vlan_id  = each.value.vlan_id
  }

  initialization {
    datastore_id = each.value.datastore

    dns {
      servers = each.value.dns_servers
    }

    ip_config {
      ipv4 {
        address = each.value.ipv4_cidr
        gateway = each.value.gateway
      }
    }

    user_account {
      username = "debian"
      keys     = [trimspace(var.ssh_public_key)]
    }
  }
}

output "neon_poc_ip" {
  value = var.neon_poc == null ? null : split("/", var.neon_poc.ipv4_cidr)[0]
}
