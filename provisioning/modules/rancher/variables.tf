# Rancher
variable "template_vm_id" {
  type    = number
  default = 9010
}

variable "datastore_id" {
  type    = string
  default = "local-lvm"
}

variable "snippet_datastore_id" {
  type    = string
  default = "local"
}

variable "dns_servers" {
  type    = list(string)
  default = ["1.1.1.1"]
}

variable "authorized_keys_file" {
  type    = string
  default = "authorized_keys"
}
