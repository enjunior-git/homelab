output "control_plane_ips" {
  description = "IPv4 addresses of Talos control-plane VMs"
  value = var.discover_guest_ips ? [
    for name in sort(keys(proxmox_vm_qemu.talos)) :
    data.external.guest_ipv4[name].result.ip
    if startswith(name, "talos-control-")
  ] : []
}

output "worker_ips" {
  description = "IPv4 addresses of Talos worker VMs"
  value = var.discover_guest_ips ? [
    for name in sort(keys(proxmox_vm_qemu.talos)) :
    data.external.guest_ipv4[name].result.ip
    if startswith(name, "talos-worker-")
  ] : []
}
