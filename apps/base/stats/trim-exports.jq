def identity_fields:
  {apiVersion: null, kind: null, metadata: {name: null, namespace: null}};

def phase_fields:
  {status: {phase: null}};

def export_fields:
  {
    cronjobs: {
      spec: {schedule: null},
      status: {lastScheduleTime: null}
    },
    "helm-releases": {
      spec: {chart: {spec: {chart: null, version: null}}},
      status: {lastAttemptedRevision: null, history: [{name: null, version: null}]}
    },
    namespaces: phase_fields,
    nodes: {
      metadata: {name: null, labels: {
        "kubernetes.io/hostname": null,
        "node-role.kubernetes.io/control-plane": null
      }},
      status: {
        capacity: {cpu: null, memory: null, pods: null, "ephemeral-storage": null},
        nodeInfo: {operatingSystem: null, osImage: null},
        conditions: [{type: null, status: null}]
      }
    },
    pods: phase_fields,
    workloads: {
      spec: {replicas: null, template: {spec: {containers: [{name: null, image: null}]}}},
      status: {replicas: null, readyReplicas: null}
    }
  };

def project($fields):
  if $fields == null or . == null then .
  elif ($fields | type) == "array" then map(project($fields[0]))
  else with_entries(
    .key as $key
    | select($fields | has($key))
    | .value |= project($fields[$key])
  )
  end;

def trim_item($fields):
  if $export == "workloads" and .kind == "CronJob" then
    project(identity_fields)
  else
    project($fields)
    | if $export == "nodes" and .status.conditions != null then
        .status.conditions |= map(select(.type == "Ready"))
      else .
      end
  end;

(identity_fields + export_fields[$export]) as $fields
| {
    apiVersion,
    kind,
    metadata: {resourceVersion: (.metadata.resourceVersion // "")},
    items: (.items | map(trim_item($fields)))
  }
