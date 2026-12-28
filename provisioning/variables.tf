variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for enjunior.ca"
  type        = string
}

variable "cloudflare_account_id" {
  type        = string
}

variable "stats_tunnel_target" {
  description = "Cloudflare tunnel hostname for homelab.enjunior.ca"
  type        = string
}
