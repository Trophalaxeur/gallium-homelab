variable "proxmox_endpoint" {
  description = "URL de l'API Proxmox (ex: https://192.168.1.32:8006)"
  type        = string
}

variable "proxmox_token_id" {
  description = "Token ID Proxmox (format: user@realm!token-name)"
  type        = string
  default     = "terraform@pve!terraform_token"
}

variable "proxmox_api_token" {
  description = "Secret du token Proxmox API (UUID)"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Nom du nœud Proxmox"
  type        = string
  default     = "gallium"
}

variable "proxmox_ip" {
  description = "IP du serveur Proxmox"
  type        = string
  default     = "192.168.1.32"
}

variable "lxc_template" {
  description = "Template LXC (doit être présent dans Proxmox)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

variable "lxc_datastore" {
  description = <<-EOT
    Proxmox datastore pour les disques LXC (REQUIRED — pas de default).
    Valeurs typiques: "local-zfs" (pool ZFS local) ou "local-lvm".
    ⚠️ ForceNew sur changement — terraform RECRÉE le conteneur, perte de données.
    Set explicitement dans terraform.tfvars selon le pool effectivement utilisé.
  EOT
  type        = string
}

variable "adguard_vmid" {
  description = "VMID du conteneur AdGuard"
  type        = number
  default     = 100
}

variable "adguard_ip" {
  description = "IP statique du LXC AdGuard Home"
  type        = string
  default     = "192.168.1.53"
}

variable "gateway" {
  description = "Passerelle réseau"
  type        = string
  default     = "192.168.1.1"
}

variable "ssh_public_key" {
  description = "Clé SSH publique pour accès root au LXC"
  type        = string
}

# --- neon ---

variable "neon_vmid" {
  description = "VMID du conteneur neon"
  type        = number
  default     = 101
}

variable "neon_ip" {
  description = "IP statique du LXC neon"
  type        = string
  default     = "192.168.1.60"
}

variable "neon_lxc_template" {
  description = "Template LXC pour neon (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

# --- neon VM (replaces the neon LXC, see neon-vm.tf) ---

variable "neon_vm_vmid" {
  description = "VMID of the neon VM (Neon runner)"
  type        = number
  default     = 109
}

variable "neon_vm_ip" {
  description = "Static IP of the neon VM"
  type        = string
  default     = "192.168.1.69"
}

variable "neon_vm_image_file_id" {
  description = "Cloud image the neon VM disk is imported from (output debian_13_genericcloud_file_id of terraform/platform/)"
  type        = string
}

# --- pbs ---

variable "pbs_vmid" {
  description = "VMID du conteneur PBS (Proxmox Backup Server)"
  type        = number
  default     = 103
}

variable "pbs_ip" {
  description = "IP statique du LXC PBS"
  type        = string
  default     = "192.168.1.62"
}

variable "pbs_lxc_template" {
  description = "Template LXC pour PBS (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

# --- immich ---

variable "immich_vmid" {
  description = "VMID du conteneur Immich"
  type        = number
  default     = 104
}

variable "immich_ip" {
  description = "IP statique du LXC Immich"
  type        = string
  default     = "192.168.1.63"
}

variable "immich_lxc_template" {
  description = "Template LXC pour Immich (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

# --- backup ---

variable "backup_vmid" {
  description = "VMID du conteneur backup (jobs rclone/HDD/object-lock isolés)"
  type        = number
  default     = 105
}

variable "backup_ip" {
  description = "IP statique du LXC backup"
  type        = string
  default     = "192.168.1.64"
}

variable "backup_lxc_template" {
  description = "Template LXC pour backup (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

# --- uptime (Uptime Kuma) ---

variable "uptime_vmid" {
  description = "VMID du conteneur Uptime Kuma (monitoring/heartbeat)"
  type        = number
  default     = 106
}

variable "uptime_ip" {
  description = "IP statique du LXC Uptime Kuma"
  type        = string
  default     = "192.168.1.65"
}

variable "uptime_lxc_template" {
  description = "Template LXC pour Uptime Kuma (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

variable "hassium_vmid" {
  description = "VMID du conteneur Home Assistant (domotique)"
  type        = number
  default     = 107
}

variable "hassium_ip" {
  description = "IP statique du LXC Home Assistant"
  type        = string
  default     = "192.168.1.66"
}

variable "hassium_lxc_template" {
  description = "Template LXC pour Home Assistant (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

# --- palladium (internet-facing gateway) ---

variable "palladium_vmid" {
  description = "VMID du conteneur palladium (passerelle exposée à internet, mTLS)"
  type        = number
  default     = 108
}

variable "palladium_ip" {
  description = "IP statique du LXC palladium"
  type        = string
  default     = "192.168.1.68"
}

variable "palladium_lxc_template" {
  description = "Template LXC pour palladium (Debian 13 recommandé — seul template disponible sur gallium)"
  type        = string
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}
