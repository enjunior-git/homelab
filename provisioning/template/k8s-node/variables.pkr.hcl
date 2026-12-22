variable "vm_id" {
  type    = number
  default = 9100
}

variable "proxmox_host" {
  type    = string
  default = "192.168.15.100"
}

variable "proxmox_ssh_user" {
  type    = string
  default = "root"
}

variable "proxmox_node" {
  type    = string
  default = "pve"
}

variable "datastore" {
  type    = string
  default = "local-lvm"
}

variable "image_url" {
  type    = string
  default = "https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2"
}

variable "image_checksum" {
  type        = string
  default     = ""
}

variable "rancher_ca" {
  type    = string
  default = "../../../config/rancher-ca.crt"
}
