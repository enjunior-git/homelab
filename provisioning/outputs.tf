output "control_plane_ips" {
  description = "Talos control plane IPs"
  value       = local.control_plane_ips
}

output "worker_ips" {
  description = "Talos worker node IPs"
  value       = local.worker_ips
}