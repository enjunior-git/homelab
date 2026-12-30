resource "cloudflare_r2_bucket" "homelab_stats" {
  account_id = var.cloudflare_account_id
  name       = "homelab-stats"
  location   = "ENAM"
}

resource "cloudflare_ruleset" "homelab_redirect" {
  zone_id = var.zone_id
  name    = "Homelab redirects"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules {
    action      = "redirect"
    expression  = "(http.host in {\"stats.enjunior.ca\" \"homelab.enjunior.ca\"})"
    description = "Redirect old Homelab hostnames to enjunior.ca/homelab"
    enabled     = true

    action_parameters {
      from_value {
        status_code           = 301
        preserve_query_string = false

        target_url {
          value = "https://enjunior.ca/homelab"
        }
      }
    }
  }
}
