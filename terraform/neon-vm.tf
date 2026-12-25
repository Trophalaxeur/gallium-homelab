# VM neon: Neon runner host (controller + rootless Podman workers), docs/neon.md.
# Built next to LXC 101 (terraform/neon.tf, Multica) under the temporary DNS
# name neon-vm.lan; LXC 101 is retired once the VM takes over the neon names.
#
# Prerequisite: terraform/platform/ applied (cluster firewall enabled, Debian
# cloud image downloaded to local:import).
resource "proxmox_virtual_environment_vm" "neon" {
  name        = "neon"
  description = "Neon runner: controller and rootless Podman workers (ansible neon-runner.yml)"
  node_name   = var.proxmox_node
  vm_id       = var.neon_vm_vmid
  started     = true
  on_boot     = true
  tags        = ["neon", "agents", "homelab"]

  # Without the guest agent, destroy and shutdown go through ACPI.
  stop_on_destroy = true

  operating_system {
    type = "l26"
  }

  cpu {
    cores = 2
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = 4096
  }

  disk {
    interface    = "scsi0"
    datastore_id = var.lxc_datastore
    import_from  = var.neon_vm_image_file_id
    size         = 30
    discard      = "on"
    ssd          = true
  }

  # Debian cloud images log to ttyS0; the VGA console stays the rescue path.
  serial_device {}

  # The cloud image ships no guest agent: on a fresh VM, create with false (the
  # provider would wait for an agent IP until timeout), run the neon-runner
  # play (it installs qemu-guest-agent), then set true and apply (VM reboot).
  agent {
    enabled = true
  }

  network_device {
    bridge   = "vmbr0"
    model    = "virtio"
    firewall = true
  }

  initialization {
    datastore_id = var.lxc_datastore

    dns {
      servers = [var.adguard_ip]
    }

    ip_config {
      ipv4 {
        address = "${var.neon_vm_ip}/24"
        gateway = var.gateway
      }
    }

    user_account {
      username = "debian"
      keys     = [trimspace(var.ssh_public_key)]
    }
  }

  # cloud-init applies the account at first boot only. A change here would
  # rebuild the cloud-init drive under a new instance ID, and cloud-init would
  # regenerate the SSH host keys: key rotation goes through Ansible instead.
  lifecycle {
    ignore_changes = [initialization[0].user_account]
  }
}

# Network zone, enforced on the hypervisor. The VM reaches AdGuard (DNS), the
# Kuma push port, its own zone and the Internet over IPv4; the rest of the LAN
# and all IPv6 are dropped. Inside the VM, nftables narrows the Kuma push to
# the controller UID (the Kuma UI listens on the same port).
resource "proxmox_virtual_environment_firewall_options" "neon_vm" {
  node_name     = var.proxmox_node
  vm_id         = proxmox_virtual_environment_vm.neon.vm_id
  enabled       = true
  macfilter     = true
  ipfilter      = true
  dhcp          = false
  ndp           = false
  radv          = false
  input_policy  = "DROP"
  output_policy = "DROP"
}

# With ipfilter on, a VM may only send from addresses listed in
# ipfilter-net<N> (unlike containers, its configured IP is not implied).
resource "proxmox_virtual_environment_firewall_ipset" "neon_vm_ipfilter" {
  node_name = var.proxmox_node
  vm_id     = proxmox_virtual_environment_vm.neon.vm_id
  name      = "ipfilter-net0"
  comment   = "Source addresses allowed on net0"

  cidr {
    name = var.neon_vm_ip
  }
}

# Hosts Neon may deploy to or call on the LAN. The VM itself for now.
resource "proxmox_virtual_environment_firewall_ipset" "neon_zone" {
  node_name = var.proxmox_node
  vm_id     = proxmox_virtual_environment_vm.neon.vm_id
  name      = "neon-zone"
  comment   = "LAN hosts reachable from the Neon VM"

  cidr {
    name    = var.neon_vm_ip
    comment = "neon VM"
  }
}

resource "proxmox_virtual_environment_firewall_rules" "neon_vm" {
  node_name = var.proxmox_node
  vm_id     = proxmox_virtual_environment_vm.neon.vm_id

  depends_on = [proxmox_virtual_environment_firewall_ipset.neon_zone]

  rule {
    type    = "out"
    action  = "ACCEPT"
    proto   = "udp"
    dport   = "53"
    dest    = var.adguard_ip
    comment = "DNS to AdGuard"
  }

  rule {
    type    = "out"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "53"
    dest    = var.adguard_ip
    comment = "DNS to AdGuard"
  }

  rule {
    type    = "out"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "3001"
    dest    = var.uptime_ip
    comment = "Kuma push (controller UID only, nftables in the VM)"
  }

  rule {
    type    = "out"
    action  = "ACCEPT"
    dest    = "+neon-zone"
    comment = "Neon zone"
  }

  rule {
    type    = "out"
    action  = "DROP"
    dest    = "192.168.1.0/24"
    comment = "Rest of the LAN"
  }

  rule {
    type    = "out"
    action  = "ACCEPT"
    dest    = "0.0.0.0/0"
    comment = "Internet over IPv4; IPv6 falls to the DROP policy"
  }

  rule {
    type    = "in"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "22"
    source  = "192.168.1.0/24"
    comment = "SSH from the LAN (thallium is on DHCP)"
  }

  rule {
    type    = "in"
    action  = "ACCEPT"
    proto   = "tcp"
    dport   = "443"
    source  = "192.168.1.0/24"
    comment = "Dashboard and applications (LAN, and palladium for outside)"
  }
}

output "neon_vm_ip" {
  value = var.neon_vm_ip
}
