# Training cluster on AWS EKS (Terraform)

Runs in the **company AWS account `<AWS_ACCOUNT_ID>`** (Company SSO, eu-central-1) with its **own VPC**.
Nothing of company is shared or changed. Everything is managed by Terraform in [`terraform/`](terraform/).

```
 students' kubectl ──HTTPS 443 (token per namespace)──▶ EKS API (kube-training)
 students' browser ──HTTP 80──▶ NLB ──▶ Traefik ──▶ IngressRoute /<namespace> ──▶ todo-app
                                         private subnets: N × t3.xlarge (amd64) · EBS gp3 for PVCs
```

| File | Contents |
|---|---|
| `network.tf` | VPC, 2 public + 2 private subnets, NAT gateway |
| `iam.tf` | Roles for cluster, nodes, EBS CSI (no IAM users, no keys) |
| `eks.tf` | EKS cluster, managed node group (≈ 6 students per node, min 2), add-ons |
| `platform.tf` | Default StorageClass `gp3`, Traefik (Helm) behind an NLB, Traefik RBAC role |
| `students.tf` | Per student: namespace, quota, limit range, ServiceAccount + token, RBAC, kubeconfig file |
| `terraform.tfvars` | The participant list (git-ignored; see `terraform.tfvars.example`) |

## Company AWS policy

- **No IAM users, no access keys.** Terraform runs with your SSO session. Students get a Kubernetes **ServiceAccount token**
  that only works in **their own namespace**. It isn't an AWS credential, and it's revoked when the namespace is destroyed.
- **Only 80/443 from the internet.** The NLB exposes port 80 (Traefik), and the EKS API is HTTPS 443. Nodes are in private subnets.
- **No SSH.** For a node shell, use SSM Session Manager.
- **Tags:** `Project=kube-training`, `Env=training`, `ManagedBy=terraform`.

## Cost (eu-central-1, while it runs)

| Item | per hour |
|---|---|
| EKS control plane | $0.10 |
| t3.xlarge on-demand × 2 (7 participants) | $0.38 |
| NAT gateway + NLB + public IPs | ≈ $0.08 |
| **Total** | **≈ $0.56/h ≈ $13.50/day** |

➡️ **Destroy it right after the training.**

## Create (≈ 20–25 min)

```bash
aws sso login --profile AWSAdministratorAccess-<AWS_ACCOUNT_ID>
cd cluster/terraform
cp terraform.tfvars.example terraform.tfvars   # edit the participant list
terraform init
terraform apply
```

Outputs:

- `training_host`: tell participants `http://<training_host>/<their-namespace>/`
- `cluster/kubeconfigs/<name>.kubeconfig`: send **one file to each participant** (it's their password)
- `cluster/kubeconfigs/admin.kubeconfig`: yours (`export KUBECONFIG=$PWD/../kubeconfigs/admin.kubeconfig`)

Late participant? Add the name to `terraform.tfvars` and run `terraform apply` again.

> **Keep `terraform.tfstate`** (git-ignored, local) until the cluster is destroyed. Terraform needs it to delete everything.
> It also contains the student tokens, so don't share it.

## Check

```bash
export KUBECONFIG=$PWD/../kubeconfigs/admin.kubeconfig
kubectl get nodes                       # all Ready
kubectl get storageclass                # gp3 (default)
kubectl -n traefik get svc traefik      # EXTERNAL-IP = training_host
KUBECONFIG=../kubeconfigs/john-smith.kubeconfig kubectl get pods   # "No resources found in john-smith namespace."
```

## What each participant gets

| | |
|---|---|
| Namespace | = their name, already set as default in the kubeconfig |
| Rights | built-in `admin` role in their namespace + Traefik `IngressRoute`/`Middleware`. **No** access to other namespaces or nodes |
| ResourceQuota | 25 Pods, 3 CPU / 5 Gi requests, 12 Gi memory limits, 4 PVCs / 8 Gi, no LoadBalancer/NodePort Services |
| LimitRange | default 100m CPU / 256 Mi request, 1 Gi memory limit per container |

## Destroy (≈ 15 min)

```bash
cd cluster/terraform
terraform destroy
```

Terraform removes everything in the right order: student namespaces (→ their EBS volumes) → Traefik (→ NLB, then a 90 s wait) → EKS → VPC.
Check afterwards that no volumes are left over (the list should be empty):

```bash
aws ec2 describe-volumes --profile AWSAdministratorAccess-<AWS_ACCOUNT_ID> --region eu-central-1 \
  --filters Name=tag-key,Values=ebs.csi.aws.com/cluster --query 'Volumes[].VolumeId'
```
