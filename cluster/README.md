# Training cluster on AWS EKS

Runs in the **company AWS account `<AWS_ACCOUNT_ID>`** (Company SSO, eu-central-1) as a **separate**
CloudFormation stack `kube-training` with its **own VPC**. Nothing of company is shared or changed.

```
 students' kubectl ──HTTPS 443 (token per namespace)──▶ EKS API (kube-training)
 students' browser ──HTTP 80──▶ NLB ──▶ Traefik ──▶ IngressRoute /<namespace> ──▶ todo-app
                                         private subnets: 2-N × t3.xlarge (amd64) · EBS gp3 for PVCs
```

## Company AWS policy

- **No IAM users, no access keys.** You deploy with your SSO session. Students get a Kubernetes **ServiceAccount token**
  that only works in **their own namespace**. It isn't an AWS credential, and it's revoked when the namespace is deleted.
- **Only 80/443 from the internet.** The NLB exposes port 80 (Traefik), and the EKS API is HTTPS 443. Nodes sit in private subnets without public IPs.
- **No SSH.** If you ever need a node shell, use SSM Session Manager.
- **Cost tags:** `Project=kube-training`, `Env=training`.

## Cost (eu-central-1, while it runs)

| Item | per hour |
|---|---|
| EKS control plane | $0.10 |
| t3.xlarge on-demand × N (≈ 6 students per node, min 2) | $0.19 each |
| NAT gateway + NLB + public IPs | ≈ $0.08 |
| **15 students (3 nodes)** | **≈ $0.75/h ≈ $18/day** |

➡️ **Create it the evening before, delete it right after the training.**

## Create (≈ 20–25 min)

```bash
cd kubernetes-training            # trainer branch
aws sso login --profile AWSAdministratorAccess-<AWS_ACCOUNT_ID>

cp cluster/students.example.txt cluster/students.txt   # one name per line = namespace
AWS_PROFILE=AWSAdministratorAccess-<AWS_ACCOUNT_ID> ./cluster/setup.sh
```

At the end, the script prints the **`TRAINING_HOST`** (NLB hostname) and writes:

- `cluster/kubeconfigs/<name>.kubeconfig` → send **one file to each participant** (1:1, it is their password)
- `cluster/kubeconfigs/admin.kubeconfig` → yours (`export KUBECONFIG=cluster/kubeconfigs/admin.kubeconfig`)

Both folders are git-ignored. **Never commit them.**

Late participant? Add the name to `students.txt` and run `./cluster/setup.sh students`.

## Check before the training

```bash
export KUBECONFIG=cluster/kubeconfigs/admin.kubeconfig
kubectl get nodes                                   # all Ready
kubectl get storageclass                            # gp3 (default)
kubectl -n traefik get svc traefik                  # EXTERNAL-IP = TRAINING_HOST
# as a student:
KUBECONFIG=cluster/kubeconfigs/max-mustermann.kubeconfig kubectl get pods   # "No resources found in max-mustermann"
```

Best: do module 3 once in one student namespace and open `http://<TRAINING_HOST>/<namespace>/`.

## What each student gets

| | |
|---|---|
| Namespace | = their name, already set as default in the kubeconfig |
| Rights | built-in `admin` role in their namespace + Traefik `IngressRoute`/`Middleware`; **no** access to other namespaces or nodes |
| ResourceQuota | 25 Pods, 3 CPU / 5 Gi requests, 12 Gi memory limits, 4 PVCs / 8 Gi, no LoadBalancer/NodePort Services |
| LimitRange | default 100m CPU / 256 Mi request, 1 Gi memory limit per container (the training YAMLs set no resources) |

## Delete (≈ 15 min)

```bash
AWS_PROFILE=AWSAdministratorAccess-<AWS_ACCOUNT_ID> ./cluster/teardown.sh
```

The order matters and the script handles it: student namespaces (→ EBS volumes) → Traefik (→ NLB) → CloudFormation stack (VPC, EKS, roles).
At the end it lists any leftover EBS volumes. The list should be empty.
