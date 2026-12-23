```sh
# Update number of replicas in Longhorn
kubectl -n longhorn-system get volumes.longhorn.io -o name \
  | xargs -r -n1 kubectl -n longhorn-system patch \
      --type=merge \
      -p '{"spec":{"numberOfReplicas":1}}'
```


```sh
# Migrate data to another PVC

flux suspend kustomization apps

NAMESPACE=n8n
DEPLOY=n8n
SRC_PVC=n8n-storage
DST_PVC=n8n-storage-longhorn

kubectl -n $NAMESPACE scale deployment $DEPLOY --replicas=0

# If moving to Longhorn
pv-migrate \
  --source-namespace $NAMESPACE \
  --source $SRC_PVC \
  --dest-namespace $NAMESPACE \
  --dest $DST_PVC \
  --rsync-extra-args="-HAX" --ignore-mounted --ignore-sizes

# If moving to NFS
pv-migrate \
  --source-namespace $NAMESPACE \
  --source $SRC_PVC \
  --dest-namespace $NAMESPACE \
  --dest $DST_PVC \
--rsync-extra-args="--no-owner --no-group --no-acls --no-xattrs --omit-dir-times" --ignore-mounted --ignore-sizes

kubectl -n $NAMESPACE scale deployment $DEPLOY --replicas=1

flux resume kustomization apps
```
