#!/usr/bin/env python3
# NOTE: This was create because define_connection_info = true does not work on my proxmox. This all can be deleted once that option can be enabled back.
import ipaddress
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time


def fail(message):
    print(f"[ERROR] {message}", file=sys.stderr)
    raise SystemExit(1)


try:
    query = json.load(sys.stdin)
except json.JSONDecodeError as error:
    fail(f"Invalid query from Terraform: {error}")

host = os.environ.get("PM_HOST", "")
ssh_user = os.environ.get("PM_SSH_USER", "root")
node = query.get("node")
vmid = query.get("vmid")

if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.:-]*", host):
    fail("PM_HOST must be set to a valid Proxmox SSH host.")
if not re.fullmatch(r"[A-Za-z0-9._-]+", ssh_user):
    fail("PM_SSH_USER must be a valid SSH username.")
if not isinstance(node, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9.-]*", node):
    fail("Terraform provided an invalid Proxmox node name.")
if not isinstance(vmid, str) or not vmid.isdigit():
    fail("Terraform provided an invalid Proxmox VM ID.")
if shutil.which("ssh") is None:
    fail("ssh is not installed or not on PATH.")

remote_path = f"/nodes/{node}/qemu/{vmid}/agent/network-get-interfaces"
remote_command = f"pvesh get {shlex.quote(remote_path)} --output-format json"
ssh_command = [
    "ssh",
    "-o",
    "BatchMode=yes",
    "-o",
    "ConnectTimeout=10",
    f"{ssh_user}@{host}",
    remote_command,
]

deadline = time.monotonic() + 180
last_error = "The guest agent has not returned a usable IPv4 address."

while time.monotonic() < deadline:
    try:
        result = subprocess.run(
            ssh_command,
            capture_output=True,
            text=True,
            timeout=min(15, max(1, deadline - time.monotonic())),
            check=False,
        )
    except subprocess.TimeoutExpired:
        last_error = "The Proxmox guest-agent request timed out."
    else:
        if result.returncode != 0:
            last_error = result.stderr.strip() or f"ssh exited with status {result.returncode}."
        else:
            try:
                response = json.loads(result.stdout)
            except json.JSONDecodeError as error:
                last_error = f"Proxmox returned invalid guest-agent JSON: {error}"
            else:
                interfaces = response.get("result") if isinstance(response, dict) else response
                if not isinstance(interfaces, list):
                    last_error = "Proxmox returned an unexpected guest-agent response."
                else:
                    for interface in interfaces:
                        if not isinstance(interface, dict):
                            continue
                        addresses = interface.get("ip-addresses", [])
                        if not isinstance(addresses, list):
                            continue
                        for item in addresses:
                            if not isinstance(item, dict) or item.get("ip-address-type") != "ipv4":
                                continue
                            raw_address = item.get("ip-address")
                            if not isinstance(raw_address, str):
                                continue
                            try:
                                address = ipaddress.ip_address(raw_address)
                            except ValueError:
                                continue
                            if address.version == 4 and not (
                                address.is_loopback
                                or address.is_link_local
                                or address.is_unspecified
                                or address.is_multicast
                            ):
                                print(json.dumps({"ip": str(address)}))
                                raise SystemExit(0)
                    last_error = "The guest agent returned no usable non-loopback IPv4 address."

    time.sleep(min(5, max(0, deadline - time.monotonic())))

fail(f"Timed out discovering IPv4 for {node}/qemu/{vmid} via {host}: {last_error}")
