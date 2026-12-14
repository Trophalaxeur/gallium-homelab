terraform {
  required_version = ">= 1.5"

  required_providers {
    proxmox = {
      source = "bpg/proxmox"
      # >= 0.121: reads LXC `features.keyctl` correctly (see immich.tf).
      version = "~> 0.126"
    }
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_endpoint
  api_token = "${var.proxmox_token_id}=${var.proxmox_api_token}"
  insecure  = true
}

resource "proxmox_virtual_environment_container" "adguard" {
  description  = "AdGuard Home — DNS local"
  node_name    = var.proxmox_node
  vm_id        = var.adguard_vmid
  started      = true
  unprivileged = true

  tags = ["adguard", "dns", "homelab"]

  initialization {
    hostname = "adguard"

    ip_config {
      ipv4 {
        address = "${var.adguard_ip}/24"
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
    template_file_id = var.lxc_template
    type             = "debian"
  }

  cpu {
    cores = 1
  }

  memory {
    dedicated = 512
    swap      = 0
  }

  disk {
    datastore_id = var.lxc_datastore
    size         = 4
  }

  network_interface {
    name   = "eth0"
    bridge = "vmbr0"
  }

  features {
    nesting = true
  }

  # First to boot, before every other LXC (neon 2, pbs 4, immich 5, backup 6,
  # uptime 7, hassium 8, palladium 9). AdGuard is the only DNS the Livebox
  # hands to DHCP clients on the LAN (primary and secondary both 192.168.1.53,
  # IPv6 off since 2026-10-29), and the only resolver that knows the
  # *.flefevre.fr / *.lan rewrites. After a gallium reboot those clients lose
  # homelab names until it answers; booting it first shortens that window.
  #
  # It is NOT a boot dependency of the other LXCs: they have static network
  # config and resolve through the Livebox (nameserver 192.168.1.1, inherited
  # from the Proxmox host), which does not forward to AdGuard — measured with
  # `dig @192.168.1.1 uptime.flefevre.fr` returning nothing.
  startup {
    order = 1
  }
}

output "adguard_ip" {
  value = var.adguard_ip
}
