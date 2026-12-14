# Rancher
variable "cluster_name" {
  type = string
}

variable "kubernetes_version" {
  type    = string
  default = "v1.35.10+rke2r1"
}

# Kubernetes Cluster
variable "nodes" {
  type = map(object({
    vm_id   = number
    address = string
    roles   = list(string)
    cores   = optional(number, 2)
    memory  = optional(number, 4096)
    disk_gb = optional(number, 35)
  }))
}

variable "template_vm_id" {
  type    = number
  default = 9001
}

variable "datastore_id" {
  type    = string
  default = "local-lvm"
}

variable "snippet_datastore_id" {
  type    = string
  default = "local"
}

variable "gateway" {
  type = string
}

variable "dns_servers" {
  type    = list(string)
  default = ["1.1.1.1"]
}

variable "node_user" {
  type = string
}

variable "authorized_keys_file" {
  type    = string
  default = "authorized_keys"
}

variable "proxmox_node" {
  type = string
}

variable "proxmox_node_address" {
  type = string
}
