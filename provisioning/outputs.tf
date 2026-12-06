output "control_plane_ips" {
  description = "Talos control plane IPs"
  value       = module.kubernetes.control_plane_ips
}

output "worker_ips" {
  description = "Talos worker node IPs"
  value       = module.kubernetes.worker_ips
}