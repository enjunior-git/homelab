variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for enjunior.ca"
  type        = string
}

variable "stats_tunnel_target" {
  description = "Cloudflare tunnel hostname for homelab.enjunior.ca"
  type        = string
}

variable "kubernetes_cluster_ip" {
  description = "IPv4 address used by Kubernetes service DNS records"
  type        = string
  default     = "192.168.15.62"
}

variable "rancher_ip" {
  description = "IPv4 address used by the Rancher DNS record"
  type        = string
  default     = "192.168.15.144"
}

variable "discover_guest_ips" {
  description = "Read guest-agent IPv4 addresses after VM creation"
  type        = bool
  default     = true
}
