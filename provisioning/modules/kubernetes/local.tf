locals {
  talos_nodes = {
    "talos-control-01" = {
        target_node="pve"
        memory = 2048
        storage_size = "25G"
    },
    # "talos-control-02" = {
    #     target_node="pve"
    #     memory = 2048
    #     storage_size = "25G"
    # },
    # "talos-control-03" = {
    #     target_node="pve"
    #     memory = 2048
    #     storage_size = "25G"
    # },
    "talos-worker-01" = {
        target_node="pve"
        memory = 1536
        storage_size = "25G"
    },
    # "talos-worker-02" = {
    #     target_node="pve"
    #     memory = 1536
    #     storage_size = "25G"
    # },
  }
}