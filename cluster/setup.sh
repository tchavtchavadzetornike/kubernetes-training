#!/usr/bin/env bash
# Creates the EKS training cluster and one namespace + kubeconfig per student.
#
#   AWS_PROFILE=AWSAdministratorAccess-<AWS_ACCOUNT_ID> ./cluster/setup.sh            # everything
#   AWS_PROFILE=...                                ./cluster/setup.sh students   # only (re)create students
#
# Students are read from cluster/students.txt (one name per line, lowercase, a-z 0-9 -).
# Output: cluster/kubeconfigs/<name>.kubeconfig  -> send one file to each participant.
#
# Your ~/.kube/config is NOT touched. Admin access: export KUBECONFIG=cluster/kubeconfigs/admin.kubeconfig
set -euo pipefail

export AWS_REGION="${AWS_REGION:-eu-central-1}"
: "${AWS_PROFILE:?set AWS_PROFILE, e.g. AWS_PROFILE=AWSAdministratorAccess-<AWS_ACCOUNT_ID>}"
export AWS_PROFILE
PROJECT=kube-training
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/kubeconfigs"
ADMIN_KC="$OUT/admin.kubeconfig"
STUDENTS_FILE="$DIR/students.txt"
mkdir -p "$OUT"; chmod 700 "$OUT"

k() { kubectl --kubeconfig "$ADMIN_KC" "$@"; }

students() { grep -v -E '^\s*(#|$)' "$STUDENTS_FILE" | tr 'A-Z' 'a-z' | tr -d ' \r'; }

check_students() {
  [ -f "$STUDENTS_FILE" ] || { echo "Missing $STUDENTS_FILE (one student name per line)"; exit 1; }
  local bad; bad=$(students | grep -v -E '^[a-z0-9]([a-z0-9-]{0,40}[a-z0-9])?$' || true)
  [ -z "$bad" ] || { echo "Invalid names (use a-z 0-9 -): $bad"; exit 1; }
}

infra() {
  local n; n=$(students | wc -l | tr -d ' ')
  # ~6 students per t3.xlarge node (pod + memory headroom), at least 2 nodes
  local nodes=$(( (n + 5) / 6 )); [ "$nodes" -lt 2 ] && nodes=2
  echo "==> $n students -> $nodes nodes. Deploying CloudFormation stack $PROJECT (~15-20 min)..."
  aws cloudformation deploy \
    --stack-name "$PROJECT" \
    --template-file "$DIR/eks-training.yaml" \
    --capabilities CAPABILITY_NAMED_IAM \
    --no-fail-on-empty-changeset \
    --parameter-overrides NodeCount="$nodes" \
    --tags Project="$PROJECT" Env=training ManagedBy=cloudformation
  aws eks update-kubeconfig --name "$PROJECT" --alias "$PROJECT-admin" --kubeconfig "$ADMIN_KC" >/dev/null
  chmod 600 "$ADMIN_KC"
  k wait --for=condition=Ready nodes --all --timeout=600s
}

platform() {
  echo "==> Default StorageClass gp3"
  k annotate storageclass gp2 storageclass.kubernetes.io/is-default-class- >/dev/null 2>&1 || true
  k apply -f - <<'EOF'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: ebs.csi.aws.com
parameters:
  type: gp3
  encrypted: "true"
reclaimPolicy: Delete
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
EOF

  echo "==> Traefik (ingress controller, internet-facing load balancer on port 80 only)"
  helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1 || true
  helm repo update traefik >/dev/null
  helm upgrade --install traefik traefik/traefik \
    --kubeconfig "$ADMIN_KC" \
    --namespace traefik --create-namespace \
    --set ports.websecure.expose.default=false \
    --set service.type=LoadBalancer \
    --set 'service.annotations.service\.beta\.kubernetes\.io/aws-load-balancer-type=nlb' \
    --set 'service.annotations.service\.beta\.kubernetes\.io/aws-load-balancer-scheme=internet-facing' \
    --wait --timeout 10m >/dev/null

  # ClusterRole that lets students manage Traefik routes inside their own namespace
  k apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: training-traefik-edit
rules:
  - apiGroups: ["traefik.io"]
    resources: ["ingressroutes", "middlewares"]
    verbs: ["*"]
EOF
}

student() { # name
  local ns="$1"
  k apply -f - >/dev/null <<EOF
apiVersion: v1
kind: Namespace
metadata:
  name: $ns
  labels: { training: "true" }
---
# Protects the cluster from one runaway namespace
apiVersion: v1
kind: ResourceQuota
metadata: { name: training, namespace: $ns }
spec:
  hard:
    pods: "25"
    requests.cpu: "3"
    requests.memory: 5Gi
    limits.memory: 12Gi
    persistentvolumeclaims: "4"
    requests.storage: 8Gi
    services.loadbalancers: "0"
    services.nodeports: "0"
---
# Defaults for containers that don't set resources (none of the training files do)
apiVersion: v1
kind: LimitRange
metadata: { name: training, namespace: $ns }
spec:
  limits:
    - type: Container
      defaultRequest: { cpu: 100m, memory: 256Mi }
      default: { memory: 1Gi }
---
apiVersion: v1
kind: ServiceAccount
metadata: { name: student, namespace: $ns }
---
# Long-lived token, revoked automatically when the namespace is deleted (teardown)
apiVersion: v1
kind: Secret
metadata:
  name: student-token
  namespace: $ns
  annotations: { kubernetes.io/service-account.name: student }
type: kubernetes.io/service-account-token
---
# Full rights inside the own namespace only (built-in "admin" role cannot change quotas)
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: { name: student-admin, namespace: $ns }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: admin }
subjects: [{ kind: ServiceAccount, name: student, namespace: $ns }]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: { name: student-traefik, namespace: $ns }
roleRef: { apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: training-traefik-edit }
subjects: [{ kind: ServiceAccount, name: student, namespace: $ns }]
EOF
  local token=""
  for _ in $(seq 1 20); do
    token=$(k -n "$ns" get secret student-token -o jsonpath='{.data.token}' 2>/dev/null | base64 -d || true)
    [ -n "$token" ] && break; sleep 1
  done
  [ -n "$token" ] || { echo "   !! no token for $ns"; return 1; }
  local server ca
  server=$(k config view --minify --raw -o jsonpath='{.clusters[0].cluster.server}')
  ca=$(k config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
  cat > "$OUT/$ns.kubeconfig" <<EOF
apiVersion: v1
kind: Config
clusters:
  - name: $PROJECT
    cluster:
      server: $server
      certificate-authority-data: $ca
users:
  - name: $ns
    user:
      token: $token
contexts:
  - name: $PROJECT
    context: { cluster: $PROJECT, user: $ns, namespace: $ns }
current-context: $PROJECT
EOF
  chmod 600 "$OUT/$ns.kubeconfig"
  # smoke test with the student's own credentials
  if kubectl --kubeconfig "$OUT/$ns.kubeconfig" auth can-i create ingressroutes.traefik.io >/dev/null 2>&1 \
     && ! kubectl --kubeconfig "$OUT/$ns.kubeconfig" auth can-i list pods -n kube-system >/dev/null 2>&1; then
    echo "   ✅ $ns"
  else
    echo "   ❌ $ns (permission check failed)"
  fi
}

all_students() {
  echo "==> Student namespaces + kubeconfigs"
  for s in $(students); do student "$s"; done
}

print_host() {
  local host=""
  for _ in $(seq 1 60); do
    host=$(k -n traefik get svc traefik -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)
    [ -n "$host" ] && break; sleep 5
  done
  echo
  echo "================================================================"
  echo " TRAINING_HOST : $host"
  echo " Student URL   : http://$host/<namespace>/   (DNS can take ~3 min)"
  echo " Kubeconfigs   : $OUT/<name>.kubeconfig"
  echo " Admin         : export KUBECONFIG=$ADMIN_KC"
  echo " Delete after  : ./cluster/teardown.sh"
  echo "================================================================"
}

check_students
case "${1:-all}" in
  all)      infra; platform; all_students; print_host ;;
  students) all_students; print_host ;;
  *) echo "usage: $0 [all|students]"; exit 1 ;;
esac
