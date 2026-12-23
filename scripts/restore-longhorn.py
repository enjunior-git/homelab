#!/usr/bin/env python3
"""Restore an S3 backup into one or more existing Longhorn filesystem volumes."""

import argparse
import json
import re
import shlex
import subprocess
import sys
import tempfile
import time
from collections import defaultdict


VOLUMES = "volumes.longhorn.io"
BACKUPS = "backups.longhorn.io"


def kubectl(args, *command, manifest=None, namespace=None):
    context_flags = ["--context", args.context] if args.context else []
    result = subprocess.run(
        ["kubectl", *context_flags, "--namespace", namespace or args.namespace,
         "--request-timeout=30s", *command],
        input=json.dumps(manifest) if manifest is not None else None,
        capture_output=True,
        text=True,
        timeout=40,
    )
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or result.stdout.strip())
    return json.loads(result.stdout) if result.stdout.strip() else None


def choose(headers, items, prompt):
    rows = [("#", *headers)]
    rows.extend((str(index), *item) for index, item in enumerate(items, 1))
    widths = [max(map(len, column)) for column in zip(*rows)]
    for row in rows:
        print("  ".join(cell.ljust(width) for cell, width in zip(row, widths)).rstrip())
    print()
    while True:
        answer = input(prompt).strip()
        if answer == "0":
            return None
        if answer.isascii() and answer.isdecimal() and len(answer) <= len(str(len(items))):
            index = int(answer)
            if 1 <= index <= len(items):
                return index - 1
        print("Choose a listed number or enter 0.")


def active_pods_by_claim(args):
    pods = kubectl(args, "get", "pods", "--all-namespaces", "-o", "json")["items"]
    claims = defaultdict(list)
    for pod in pods:
        if pod.get("status", {}).get("phase") in {"Succeeded", "Failed"}:
            continue
        namespace = pod["metadata"]["namespace"]
        for volume in pod["spec"].get("volumes", []):
            claim = volume.get("persistentVolumeClaim")
            if claim:
                claims[namespace, claim["claimName"]].append(pod)
    return claims


def recorded_claim(status):
    value = (status.get("labels") or {}).get("KubernetesStatus")
    if isinstance(value, str):
        try:
            value = json.loads(value)
        except ValueError:
            return None
    if isinstance(value, dict) and value.get("namespace") and value.get("pvcName"):
        return value["namespace"], value["pvcName"]
    return None


def backup_catalog(args, backups, mounted):
    groups = kubectl(args, "get", "backupvolumes.longhorn.io", "-o", "json")["items"]
    historic = {}
    for group in groups:
        spec = group["spec"]
        key = (spec.get("backupTargetName") or "default", spec.get("volumeName"))
        historic[key] = recorded_claim(group.get("status", {}))

    matches = defaultdict(list)
    unmatched = defaultdict(list)
    total = 0
    for backup in backups:
        status = backup.get("status", {})
        if not (status.get("url") or "").startswith("s3://"):
            continue
        total += 1
        source = status.get("volumeName")
        target = status.get("backupTargetName") or "default"
        recorded = recorded_claim(status)
        claim = recorded or historic.get((target, source))
        if source in mounted and (not claim or claim == mounted[source]):
            claim, reason = mounted[source], "current volume ID"
        elif claim in mounted.values() and source not in mounted:
            reason = "backup PVC" if recorded else "backup-volume PVC"
        else:
            unmatched[target, source or "unknown", "/".join(claim or ("unknown PVC",))].append(backup)
            continue
        matches[claim].append((backup, reason))
    if not total:
        print("Check the S3 backup target and its sync status with kubectl -n "
              f"{args.namespace} get backuptargets.longhorn.io -o wide")
    return matches, unmatched


def browse_volumes(args):
    while True:
        claims = active_pods_by_claim(args)
        volumes = kubectl(args, "get", VOLUMES, "-o", "json")["items"]
        names = {volume["metadata"]["name"] for volume in volumes}
        pvs = kubectl(args, "get", "pv", "-o", "json")["items"]
        mounted = {}
        for pv in pvs:
            spec = pv["spec"]
            claim = spec.get("claimRef") or {}
            claim_key = (claim.get("namespace"), claim.get("name"))
            csi = spec.get("csi") or {}
            source = csi.get("volumeHandle")
            if (csi.get("driver") == "driver.longhorn.io" and source in names
                    and pv.get("status", {}).get("phase") == "Bound" and claim_key in claims):
                mounted[source] = claim_key

        backups = kubectl(args, "get", BACKUPS, "-o", "json")["items"]
        matches, unmatched = backup_catalog(args, backups, mounted)

        sources = sorted(mounted, key=mounted.get)
        if not sources:
            print("No Longhorn PVCs in use by active pods.")
            return

        print(f"\nLonghorn volumes  ·  {args.context}\n")
        index = choose(
            ("Namespace", "PVC", "Backups"),
            [(*mounted[name], str(len(matches[mounted[name]]))) for name in sources],
            "Volume [0 to quit]: ",
        )
        if index is None:
            return

        selected = []
        while index is not None:
            source = sources[index]
            claim = mounted[source]
            choices = matches[claim]
            if unmatched and not choices:
                print("Manual source selection. Verify the original volume ID before choosing a backup.")
                groups = sorted(unmatched)
                group = choose(("Target", "Original volume", "Recorded PVC", "Backups"),
                               [(*key, str(len(unmatched[key]))) for key in groups],
                               "Source [0 to go back]: ")
                if group is not None:
                    choices = [(backup, "manual source selection") for backup in unmatched[groups[group]]]
            if choices:
                backup = browse_backups(claim, sorted(
                    choices, key=lambda entry: entry[0]["status"].get("backupCreatedAt", ""), reverse=True,
                ))
                if backup:
                    selected.append((source, claim, *backup))
            else:
                print(f"No backup selected for {'/'.join(claim)}.")
            if not selected:
                break
            queued = {entry[0] for entry in selected}
            remaining = [name for name in sources if name not in queued and mounted[name][0] == claim[0]]
            if not remaining:
                break
            print(f"Queued PVCs: {', '.join(entry[1][1] for entry in selected)}")
            extra = choose(("Namespace", "PVC", "Backups"),
                           [(*mounted[name], str(len(matches[mounted[name]]))) for name in remaining],
                           "Add another PVC [0 to review restore]: ")
            index = sources.index(remaining[extra]) if extra is not None else None

        if selected:
            try:
                restore_selected(args, selected)
            except (RuntimeError, subprocess.TimeoutExpired) as error:
                print(f"Error: {error}", file=sys.stderr)


def browse_backups(claim, backups):
    while True:
        print(f"\nBackups  ·  {'/'.join(claim)}\n")
        rows = []
        for backup, _ in backups:
            status = backup["status"]
            date = (status.get("backupCreatedAt") or "unknown").replace("T", " ").replace("Z", " UTC")
            rows.append((date, backup["metadata"]["name"], status.get("state") or "Unknown"))
        index = choose(("Created", "Backup", "State"), rows, "Backup [0 to go back]: ")
        if index is None:
            return

        selected, reason = backups[index]
        if selected["status"].get("state") != "Completed" or selected["metadata"].get("deletionTimestamp"):
            print("Select a completed backup.")
            continue
        return selected, reason


def workload_for_pod(args, pod):
    namespace = pod["metadata"]["namespace"]
    owner = next((ref for ref in pod["metadata"].get("ownerReferences", []) if ref.get("controller")), {})
    if owner.get("kind") == "ReplicaSet":
        replica_set = kubectl(args, "get", "replicaset", owner["name"], "-o", "json", namespace=namespace)
        owner = next((ref for ref in replica_set["metadata"].get("ownerReferences", []) if ref.get("controller")), {})
    if owner.get("kind") not in {"Deployment", "StatefulSet"}:
        raise RuntimeError(f"Pod {namespace}/{pod['metadata']['name']} has no supported workload owner")
    return owner["kind"].lower(), owner["name"]


COPY_COMMAND = r"""
set -euo pipefail
# Both paths must be distinct volume mounts before replacing destination contents.
mountpoint -q /src
mountpoint -q /dst
[[ "$(stat -c %d /src)" != "$(stat -c %d /dst)" ]]
rate_mib=${1:-}
if [[ -n "$rate_mib" ]]; then
    command -v perl >/dev/null
    echo "Limiting archive throughput to $rate_mib MiB/s."
fi
limit_archive() {
    if [[ -z "$rate_mib" ]]; then
        cat
        return
    fi
    perl -e '
        my $bytes_per_second = $ARGV[0] * 1048576;
        $| = 1;
        while (1) {
            my $size = sysread(STDIN, my $chunk, 65536);
            die "archive read: $!" unless defined $size;
            last unless $size;
            select(undef, undef, undef, $size / $bytes_per_second);
            print $chunk or die "archive write: $!";
        }
        close STDOUT or die "archive close: $!";
    ' "$rate_mib"
}
limit_archive </dev/null
echo "Clearing destination files."
find /dst -xdev -depth -mindepth 1 -delete
archive() {
    tar --one-file-system --numeric-owner --acls --xattrs --xattrs-include='*' --sparse -C /src -cf - .
}
echo "Copying backup files."
archive | limit_archive | tar --numeric-owner --same-owner --same-permissions --acls --xattrs --xattrs-include='*' -C /dst -xf -
sync -f /dst
echo "Comparing copied files with the backup."
archive | limit_archive | tar --numeric-owner -C /dst -df -
echo "Copy and file comparison finished."
"""


def bound_destination(args, source, claim):
    namespace, name = claim
    pvc = kubectl(args, "get", "pvc", name, "-o", "json", namespace=namespace)
    pv = kubectl(args, "get", "pv", pvc["spec"]["volumeName"], "-o", "json")
    spec = pv["spec"]
    csi = spec.get("csi") or {}
    if (pvc["metadata"].get("deletionTimestamp") or pv["metadata"].get("deletionTimestamp")
            or pvc["status"]["phase"] != "Bound" or pv["status"]["phase"] != "Bound"
            or spec["claimRef"]["uid"] != pvc["metadata"]["uid"]
            or csi.get("driver") != "driver.longhorn.io" or csi.get("volumeHandle") != source):
        raise RuntimeError("The selected PVC binding changed. Refresh the menu.")
    if spec.get("volumeMode", "Filesystem") != "Filesystem":
        raise RuntimeError("Copy requires a filesystem PVC.")
    return pvc["metadata"]["uid"]


def bind_restore(args, namespace, name):
    volume = kubectl(args, "get", VOLUMES, name, "-o", "json")
    if volume["spec"].get("encrypted"):
        raise RuntimeError("Encrypted source requires manual binding with the appropriate CSI secret.")
    size = volume["spec"]["size"]
    common = {"storageClassName": "", "accessModes": ["ReadWriteOnce"], "volumeMode": "Filesystem"}
    pv = {"apiVersion": "v1", "kind": "PersistentVolume", "metadata": {"name": name},
          "spec": {**common, "capacity": {"storage": size}, "persistentVolumeReclaimPolicy": "Retain",
                   "claimRef": {"name": name, "namespace": namespace},
                   "csi": {"driver": "driver.longhorn.io", "volumeHandle": name, "readOnly": True}}}
    pvc = {"apiVersion": "v1", "kind": "PersistentVolumeClaim",
           "metadata": {"name": name, "namespace": namespace},
           "spec": {**common, "resources": {"requests": {"storage": size}}, "volumeName": name}}
    for manifest in (pv, pvc):
        kubectl(args, "create", "-f", "-", "-o", "json", manifest=manifest, namespace=namespace)
    kubectl(args, "wait", f"pvc/{name}", "--for=jsonpath={.status.phase}=Bound", "--timeout=25s",
            "-o", "json", namespace=namespace)


def copy_files(args, namespace, pvc, restored):
    name = f"copy-{restored}"
    pod = {"apiVersion": "v1", "kind": "Pod", "metadata": {"name": name, "namespace": namespace},
           "spec": {"restartPolicy": "Never", "automountServiceAccountToken": False,
                    "containers": [{"name": "copy", "image": "debian:bookworm-slim",
                                    "command": ["/bin/bash", "-c", COPY_COMMAND, "copy", str(args.io_limit_mib or "")],
                                    "volumeMounts": [{"name": "source", "mountPath": "/src", "readOnly": True},
                                                     {"name": "destination", "mountPath": "/dst"}]}],
                    "volumes": [{"name": "source", "persistentVolumeClaim": {"claimName": restored, "readOnly": True}},
                                {"name": "destination", "persistentVolumeClaim": {"claimName": pvc}}]}}
    created = kubectl(args, "create", "-f", "-", "-o", "json", manifest=pod, namespace=namespace)
    log_command = ["kubectl", "--context", args.context, "-n", namespace, "logs", name]
    print(f"Waiting for copy pod {namespace}/{name}. Copy logs will appear below.", flush=True)
    deadline = time.monotonic() + args.wait_seconds
    log_stream = None
    try:
        while True:
            current = kubectl(args, "get", "pod", name, "-o", "json", namespace=namespace)
            if current["metadata"]["uid"] != created["metadata"]["uid"]:
                raise RuntimeError("Copy pod was replaced.")
            phase = current["status"].get("phase")
            if phase in {"Succeeded", "Failed"}:
                try:
                    if log_stream is None or log_stream.wait(timeout=10) != 0:
                        subprocess.run(log_command, timeout=10)
                except subprocess.TimeoutExpired:
                    print("Timed out reading copy pod logs.", file=sys.stderr)
                if phase == "Succeeded":
                    return
            remaining = deadline - time.monotonic()
            if phase == "Failed" or remaining <= 0:
                raise RuntimeError(f"Copy did not confirm success (pod {phase}). "
                                   f"Inspect {shlex.join(log_command)} before resuming.")
            if phase == "Running" and log_stream is None:
                log_stream = subprocess.Popen([*log_command, "--follow"])
            time.sleep(min(5, remaining))
    finally:
        if log_stream is not None:
            if log_stream.poll() is None:
                log_stream.kill()
            log_stream.wait()


def restore_selected(args, selected):
    namespace = selected[0][1][0]
    claims = {claim for _, claim, _, _ in selected}
    pvcs = {claim[1] for claim in claims}
    destination_uids = {source: bound_destination(args, source, claim) for source, claim, _, _ in selected}
    cronjobs = {}
    for job in kubectl(args, "get", "cronjobs", "-o", "json", namespace=namespace)["items"]:
        volumes = job["spec"]["jobTemplate"]["spec"]["template"]["spec"].get("volumes", [])
        if any(v.get("persistentVolumeClaim", {}).get("claimName") in pvcs for v in volumes):
            cronjobs["cronjob/" + job["metadata"]["name"]] = job
    active = active_pods_by_claim(args)
    pods = {pod["metadata"]["name"]: pod for claim in claims for pod in active.get(claim, [])}
    owners = set()
    for pod in pods.values():
        owner = next((ref for ref in pod["metadata"].get("ownerReferences", []) if ref.get("controller")), {})
        if owner.get("kind") == "Job":
            # Existing Jobs run to completion. New CronJob runs are suspended below.
            continue
        owners.add(workload_for_pod(args, pod))
    if not owners and not cronjobs:
        print(f"No scalable workload or CronJob found for the selected PVCs in {namespace}.")
        return

    workloads = {}
    kustomizations = {}
    resources = dict(cronjobs)
    for kind, name in sorted(owners):
        resource = f"{kind}/{name}"
        resources[resource] = kubectl(args, "get", resource, "-o", "json", namespace=namespace)
        workloads[resource] = resources[resource]["spec"].get("replicas", 1)
    for resource, workload in resources.items():
        labels = workload["metadata"].get("labels") or {}
        flux_namespace = labels.get("kustomize.toolkit.fluxcd.io/namespace")
        flux_name = labels.get("kustomize.toolkit.fluxcd.io/name")
        if not flux_namespace or not flux_name:
            raise RuntimeError(f"Cannot identify a Flux Kustomization for {namespace}/{resource}")
        flux_resource = f"kustomizations.kustomize.toolkit.fluxcd.io/{flux_name}"
        key = (flux_namespace, flux_resource)
        if key not in kustomizations:
            flux = kubectl(args, "get", flux_resource, "-o", "json", namespace=flux_namespace)
            kustomizations[key] = flux.get("spec", {}).get("suspend", False)

    autoscalers = kubectl(args, "get", "hpa", "-o", "json", namespace=namespace)["items"]
    for hpa in autoscalers:
        target = hpa["spec"]["scaleTargetRef"]
        if f"{target['kind'].lower()}/{target['name']}" in workloads:
            raise RuntimeError(f"Pause autoscaler {namespace}/{hpa['metadata']['name']} before preparing the copy")

    print("\nReview restore\n")
    for source, (_, pvc), backup, reason in selected:
        print(f"  Destination    {namespace}/{pvc}")
        print(f"  Volume ID      {source}")
        print(f"  Backup         {backup['metadata']['name']}")
        status = backup["status"]
        print(f"  Backup source  {status.get('backupTargetName') or 'default'} / {status.get('volumeName') or 'unknown'}")
        print(f"  Matched by     {reason}")
    if args.io_limit_mib:
        print(f"  Archive limit  {args.io_limit_mib} MiB/s")
    for (flux_namespace, resource), suspended in kustomizations.items():
        if not suspended:
            print(f"  Pause Flux     {flux_namespace}/{resource.split('/')[-1]}")
    for resource, replicas in workloads.items():
        print(f"  Scale to zero  {namespace}/{resource} ({replicas} current)")
    active_crons = [r for r, job in cronjobs.items() if not job["spec"].get("suspend")]
    for resource in active_crons:
        print(f"  Pause CronJob  {namespace}/{resource.split('/')[-1]}")
    print("\nFiles absent from the backup will be removed. Workloads resume after verification.")
    if input("Replace all destination data? [y/N] ").strip().lower() != "y":
        return

    staged = []
    for source, claim, backup, _ in selected:
        staging = stage_backup(args, backup, claim[1], source)
        if bound_destination(args, source, claim) != destination_uids[source]:
            raise RuntimeError(f"Destination claim {claim[1]} was replaced during backup staging.")
        bind_restore(args, namespace, staging)
        staged.append((source, claim, backup["metadata"]["name"], staging))
    resume = [(namespace, ["scale", resource, f"--replicas={replicas}"])
              for resource, replicas in workloads.items()]
    unpause = [(namespace, resource) for resource in active_crons]
    unpause.extend(key for key, suspended in kustomizations.items() if not suspended)
    for ns, resource in unpause:
        resume.append((ns, ["patch", resource, "--type=merge", "-p", '{"spec":{"suspend":false}}']))
    with tempfile.NamedTemporaryFile(mode="w", prefix="longhorn-recovery-", suffix=".sh", delete=False) as recovery:
        recovery.write("#!/bin/sh\nset -eu\n")
        for ns, command in resume:
            line = shlex.join(["kubectl", "--context", args.context, "-n", ns, *command])
            recovery.write(line + "\n")
    print(f"Recovery commands saved to {recovery.name}. If interrupted, inspect the copy pod "
          "and destination before restoring writers.", flush=True)

    for (flux_namespace, resource), suspended in kustomizations.items():
        if not suspended:
            kubectl(args, "patch", resource, "--type=merge", "-p", '{"spec":{"suspend":true}}',
                    "-o", "json", namespace=flux_namespace)
    for resource in active_crons:
        kubectl(args, "patch", resource, "--type=merge", "-p", '{"spec":{"suspend":true}}',
                "-o", "json", namespace=namespace)
    for resource, replicas in workloads.items():
        kubectl(args, "scale", resource, f"--current-replicas={replicas}", "--replicas=0",
                "-o", "json", namespace=namespace)

    deadline = time.monotonic() + 180
    while True:
        active = active_pods_by_claim(args)
        detached = all(kubectl(args, "get", VOLUMES, source, "-o", "json")["status"].get("state") == "detached"
                       for source in destination_uids)
        jobs = kubectl(args, "get", "jobs", "-o", "json", namespace=namespace)["items"]
        unfinished = [job for job in jobs if any(
            v.get("persistentVolumeClaim", {}).get("claimName") in pvcs
            for v in job["spec"]["template"]["spec"].get("volumes", [])
        ) and not any(c["type"] in {"Complete", "Failed"} and c["status"] == "True"
                      for c in job.get("status", {}).get("conditions", []))]
        if not any(active.get(claim) for claim in claims) and not unfinished and detached:
            print("All selected PVCs are drained and their volumes are detached.")
            break
        if time.monotonic() >= deadline:
            raise RuntimeError("Timed out draining pods/jobs or waiting for destination volumes to detach. Use the recovery commands.")
        time.sleep(5)

    for source, claim, backup_name, staging in staged:
        pvc = claim[1]
        if bound_destination(args, source, claim) != destination_uids[source]:
            raise RuntimeError(f"Destination claim {pvc} was replaced before copying.")
        copy_files(args, namespace, pvc, staging)
        print(f"Verified {backup_name} into {namespace}/{pvc}. Waiting for both volumes to detach.", flush=True)
        deadline = time.monotonic() + 180
        for volume in (source, staging):
            while kubectl(args, "get", VOLUMES, volume, "-o", "json")["status"].get("state") != "detached":
                if time.monotonic() >= deadline:
                    raise RuntimeError(f"Timed out waiting for {volume} to detach. Use the recovery commands.")
                time.sleep(5)
        print(f"Retained staging volume/PV {staging}, PVC {namespace}/{staging}, and copy pod logs.")
    print("All selected copies verified and detached. Restoring previous settings.", flush=True)
    for ns, command in resume:
        kubectl(args, *command, "-o", "json", namespace=ns)


def stage_backup(args, selected, pvc, destination_volume):
    backup_name = selected["metadata"]["name"]
    backup = kubectl(args, "get", BACKUPS, backup_name, "-o", "json")
    if backup["metadata"]["uid"] != selected["metadata"]["uid"] or backup["status"].get("url") != selected["status"].get("url"):
        raise RuntimeError("The selected backup changed. Refresh the menu.")
    status = backup.get("status", {})
    if backup["metadata"].get("deletionTimestamp") or status.get("state") != "Completed":
        raise RuntimeError(f"{backup_name} is not a completed backup")

    url = status.get("url", "")
    size = status.get("volumeSize", "")
    if not url.startswith("s3://") or not re.fullmatch(r"[1-9][0-9]*", size):
        raise RuntimeError(f"{backup_name} is missing an S3 URL or volume size in bytes")

    labels = status.get("labels") or {}
    spec = {
        "fromBackup": url,
        "size": size,
        "frontend": "blockdev",
        "encrypted": labels.get("volume-encrypted") == "enabled",
    }
    if status.get("backupTargetName"):
        spec["backupTargetName"] = status["backupTargetName"]
    engine = args.data_engine
    if not engine:
        destination = kubectl(args, "get", VOLUMES, destination_volume, "-o", "json")
        engine = destination["spec"].get("dataEngine") or "v1"
    if engine not in {"v1", "v2"}:
        raise RuntimeError(f"Unsupported Longhorn data engine {engine!r} on {destination_volume}")
    spec["dataEngine"] = engine
    if args.replicas is not None:
        spec["numberOfReplicas"] = args.replicas

    manifest = {
        "apiVersion": "longhorn.io/v1beta2",
        "kind": "Volume",
        "metadata": {"generateName": f"restore-{pvc[:25].replace('.', '-')}-", "namespace": args.namespace},
        "spec": spec,
    }

    created = kubectl(args, "create", "-f", "-", "-o", "json", manifest=manifest)
    name = created["metadata"]["name"]
    print(f"Staging {backup_name} on {name} before pausing workloads.", flush=True)
    deadline = time.monotonic() + args.wait_seconds
    while True:
        volume = kubectl(args, "get", VOLUMES, name, "-o", "json")
        if volume["metadata"]["uid"] != created["metadata"]["uid"]:
            raise RuntimeError(f"{name} was replaced while waiting")
        status = volume.get("status", {})
        if (status.get("restoreInitiated") is True and status.get("restoreRequired") is False
                and status.get("state") == "detached"):
            return name
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise RuntimeError(f"Timed out waiting for {name}")
        time.sleep(min(5, remaining))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--context", help="Destination kubectl context (defaults to the current context)")
    parser.add_argument("--namespace", default="longhorn-system")
    parser.add_argument("--data-engine", choices=["v1", "v2"], help="Staging data engine (defaults to the selected volume's engine)")
    parser.add_argument("--replicas", type=int, help="Override Longhorn's default replica count")
    parser.add_argument("--wait-seconds", type=int, default=3600, help="Timeout for each restore and copy step")
    parser.add_argument("--io-limit-mib", type=int, default=20,
                        help="Cap the copy and verification archive streams in MiB/s (default: %(default)s)")
    args = parser.parse_args()
    if args.io_limit_mib is not None and args.io_limit_mib < 1:
        parser.error("--io-limit-mib must be positive")
    if args.wait_seconds < 1:
        parser.error("--wait-seconds must be positive")
    if args.replicas is not None and args.replicas < 1:
        parser.error("--replicas must be positive")
    if not args.context:
        args.context = subprocess.check_output(["kubectl", "config", "current-context"], text=True).strip()
    browse_volumes(args)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (EOFError, KeyboardInterrupt):
        sys.exit("\nExited restore picker.")
    except (RuntimeError, OSError, subprocess.SubprocessError, ValueError) as error:
        sys.exit(f"Error: {error}")
