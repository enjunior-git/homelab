variable "cloudflare_account_id" {
  type        = string
}

variable "zone_id" {
  description = "Cloudflare zone ID"
  type        = string
}

variable "stats_tunnel_target" {
  description = "Cloudflare tunnel hostname used by homelab.enjunior.ca"
  type        = string
}

variable "kubernetes_cluster_ip" {
  default     = "192.168.15.62"
  type        = string
}

variable "rancher_ip" {
  default     = "192.168.15.144"
  type        = string
}
