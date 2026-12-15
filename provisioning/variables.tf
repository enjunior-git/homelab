variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for enjunior.ca"
  type        = string
}

variable "stats_tunnel_target" {
  description = "Cloudflare tunnel hostname for homelab.enjunior.ca"
  type        = string
}

variable "discover_guest_ips" {
  description = "Read guest-agent IPv4 addresses after VM creation"
  type        = bool
  default     = true
}
