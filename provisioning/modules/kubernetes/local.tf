locals {
  talos_nodes = {
    "talos-control-01" = {
        target_node="pve"
        memory = 2048
    },
    # "talos-worker-01" = {
    #     target_node="pve"
    #     memory = 1024
    # },
  }
}