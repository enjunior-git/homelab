resource "cloudflare_r2_bucket" "homelab_stats" {
  account_id = var.cloudflare_account_id
  name       = "homelab-stats"
  location   = "ENAM"
}
