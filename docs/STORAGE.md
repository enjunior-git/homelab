```sh
# Migrate data to another PVC

flux suspend kustomization apps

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
