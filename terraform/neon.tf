resource "proxmox_virtual_environment_container" "neon" {
  description  = "Neon — Multica agents platform"
  node_name    = var.proxmox_node
  vm_id        = var.neon_vmid
  started      = true
  unprivileged = true
  tags         = ["neon", "agents", "homelab"]

  initialization {
    hostname = "neon"

    ip_config {
      ipv4 {
        address = "${var.neon_ip}/24"
        gateway = var.gateway
      }
    }

    user_account {
      keys = [trimspace(var.ssh_public_key)]
    }
  }

  # Console button opens a root shell: the LXC root password is locked and only
  # root@pam holds VM.Console, so this is the password-free rescue path.
  console {
    type = "shell"
  }

  # The root account (keys, password) is only applied at creation. Key rotation
  # and password locking go through Ansible, never through a container recreation.
  lifecycle {
    ignore_changes = [initialization[0].user_account]
  }

  operating_system {
    template_file_id = var.neon_lxc_template
    type             = "debian"
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 1024
    swap      = 0
  }

  disk {
    datastore_id = var.lxc_datastore
    size         = 20
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
  }

  features {
    nesting = true
  }

  startup {
    order = 2
  }
}

output "neon_ip" {
  value = var.neon_ip
}
