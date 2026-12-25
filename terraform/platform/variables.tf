variable "proxmox_endpoint" {
  description = "Proxmox API URL (e.g. https://192.168.1.32:8006)"
  type        = string
}

variable "proxmox_platform_api_token" {
  description = "Platform token, full `user@realm!name=secret` string (infra vault key proxmox_platform_api_token)"
  type        = string
  sensitive   = true
}

variable "proxmox_node" {
  description = "Proxmox node name"
  type        = string
  default     = "gallium"
}

variable "debian_cloud_build" {
  description = "Debian 13 cloud image build, as named under https://cloud.debian.org/images/cloud/trixie/"
  type        = string
}

variable "debian_cloud_sha512" {
  description = "SHA-512 of debian-13-genericcloud-amd64-<build>.qcow2, from that build's SHA512SUMS"
  type        = string
}
