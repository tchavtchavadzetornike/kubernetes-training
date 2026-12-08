#!/usr/bin/env bash
# Deletes EVERYTHING created by setup.sh. Run right after the training to stop the costs.
#   AWS_PROFILE=AWSAdministratorAccess-<AWS_ACCOUNT_ID> ./cluster/teardown.sh
set -euo pipefail
export AWS_REGION="${AWS_REGION:-eu-central-1}"
: "${AWS_PROFILE:?set AWS_PROFILE}"
export AWS_PROFILE
PROJECT=kube-training
DIR="$(cd "$(dirname "$0")" && pwd)"
ADMIN_KC="$DIR/kubeconfigs/admin.kubeconfig"
k() { kubectl --kubeconfig "$ADMIN_KC" "$@"; }

read -r -p "Delete the EKS cluster '$PROJECT' and all student data? Type 'delete': " ok
[ "$ok" = delete ] || { echo "aborted"; exit 1; }

if [ -f "$ADMIN_KC" ] && k get ns >/dev/null 2>&1; then
  # 1. Student namespaces -> deletes their PVCs -> EBS volumes are deleted (reclaimPolicy Delete)
  echo "==> Deleting student namespaces"
  k delete ns -l training=true --wait --timeout=10m || true
  # 2. Traefik -> deletes the AWS load balancer (otherwise it would block VPC deletion)
  echo "==> Removing Traefik + load balancer"
  helm uninstall traefik --kubeconfig "$ADMIN_KC" -n traefik --wait || true
  sleep 60
fi

echo "==> Deleting CloudFormation stack $PROJECT (~10-15 min)"
aws cloudformation delete-stack --stack-name "$PROJECT"
aws cloudformation wait stack-delete-complete --stack-name "$PROJECT"

echo "==> Leftover EBS volumes from the cluster (should be empty):"
aws ec2 describe-volumes --filters "Name=tag-key,Values=ebs.csi.aws.com/cluster" "Name=status,Values=available" \
  --query 'Volumes[].[VolumeId,State,Size,Tags[?Key==`kubernetes.io/created-for/pvc/namespace`]|[0].Value]' --output text
rm -f "$DIR"/kubeconfigs/*.kubeconfig
echo "Done."
