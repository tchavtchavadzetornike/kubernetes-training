# How our training cluster was built (AWS EKS)

## 🎯 Goal

- Know what is behind "the cluster": AWS network, EKS, worker nodes, add-ons, Traefik
- Know how your **namespace**, your **rights** and your **kubeconfig** were made
- Check all of it yourself with `kubectl`

## 📖 The big picture

```text
AWS account, region eu-central-1 (Frankfurt)
└── VPC 10.60.0.0/16  (our own network, nothing shared)
    ├── 2 public subnets   (2 data centers)   → AWS load balancer (= <TRAINING_HOST>), NAT gateway
    └── 2 private subnets  (2 data centers)   → worker nodes, no public IP
        │
        ├── EKS control plane (run by AWS)    → the API server your kubectl talks to
        ├── 2 worker nodes  t3.large           → 2 CPUs, 8 GiB memory each. Your Pods run here
        ├── add-ons                             → network, DNS, disks
        ├── Traefik (installed with Helm)      → receives all traffic from outside
        └── one namespace per participant       → john-smith, max-mustermann, ...
```

Everything was created with **Terraform**: a tool where you **write** what you want in files, and `terraform apply` creates it in AWS.
Nobody clicked in the AWS console. Delete everything = `terraform destroy`.

## 🧱 What was created, step by step

| # | What | Terraform file | Why |
|---|---|---|---|
| 1 | **Network**: VPC, 2 public + 2 private subnets, internet gateway, NAT gateway | `network.tf` | Nodes sit in private subnets: not reachable from the internet. They reach the internet (Docker Hub!) through the NAT gateway |
| 2 | **IAM roles**: one for the cluster, one for the nodes, one for the disk driver | `iam.tf` | AWS rights for EKS itself. No users, no passwords, no access keys |
| 3 | **EKS cluster**, Kubernetes 1.37 | `eks.tf` | AWS runs the control plane (API server, scheduler, etcd). We don't see or manage those machines |
| 4 | **Node group**: 2 × `t3.large` in the private subnets | `eks.tf` | About 4 participants per node. EKS replaces a broken node by itself |
| 5 | **Add-ons** | `eks.tf` | See the table below |
| 6 | **StorageClass `gp3`** | `platform.tf` | A PVC (module 5) automatically gets an AWS EBS disk |
| 7 | **Traefik**, installed with a **Helm chart** (module 9!) | `platform.tf` | Traefik gets an AWS Network Load Balancer. Its address is `<TRAINING_HOST>` |
| 8 | **Per participant**: namespace, quota, defaults, account, rights, kubeconfig | `students.tf` | See [`one-participant.yaml`](one-participant.yaml) |

**The add-ons:**

| Add-on | What it does | You saw it in |
|---|---|---|
| `vpc-cni` | Gives every Pod an IP **from the VPC** (10.60.x.x) | module 3: `kubectl get pods -o wide` |
| `kube-proxy` | Makes Service IPs work: sends traffic to the Pods behind a Service | module 3: Services |
| `coredns` | The cluster DNS: `todo-app-backend` → Service IP | module 3: `nslookup` |
| `aws-ebs-csi-driver` | Creates and attaches AWS disks for PVCs | module 5 |
| `eks-pod-identity-agent` | Gives the disk driver its AWS rights, without keys | (behind the scenes) |

## 👤 How your namespace was made

For every participant, Terraform created 7 objects. [`one-participant.yaml`](one-participant.yaml) shows them as normal Kubernetes YAML:

| # | Object | What it does for you |
|---|---|---|
| 1 | **Namespace** `john-smith` | Your own "folder". Your names don't clash with others |
| 2 | **ResourceQuota** `training` | The maximum for your whole namespace: 25 Pods, 3 CPUs, 5 GiB memory, 4 disks |
| 3 | **LimitRange** `training` | Defaults for containers without `resources:`: 50m CPU, 256Mi memory reserved, max 1Gi |
| 4 | **ServiceAccount** `student` | "Who you are" in the cluster |
| 5 | **Secret** `student-token` | The token of that account. It is the `token:` in your kubeconfig |
| 6 | **RoleBinding** `student-admin` | You are **admin**, but only **in your namespace** |
| 7 | **RoleBinding** `student-traefik` | You may also create IngressRoutes and Middlewares |

Then Terraform wrote your **kubeconfig**: the cluster address + certificate, your token, and your namespace as default (module 0).

## 🛠️ See it yourself

1. Where do your Pods run, and which IPs do they have?

    ```bash
    kubectl get pods -o wide
    ```

    ✅ **Expected result:** Pod IPs like `10.60.1xx.xx` (from the private subnets), nodes like `ip-10-60-...compute.internal`.

2. Who are you?

    ```bash
    kubectl auth whoami
    ```

    ✅ **Expected result:** `system:serviceaccount:<YOUR_NAMESPACE>:student`

3. What are you allowed to do?

    ```bash
    kubectl auth can-i create deployments            # yes
    kubectl auth can-i create ingressroutes.traefik.io  # yes
    kubectl auth can-i get nodes                     # no: nodes belong to the whole cluster
    kubectl auth can-i create pods -n kube-system    # no: not your namespace
    kubectl get nodes                                # Forbidden
    ```

4. Your limits and defaults:

    ```bash
    kubectl describe resourcequota training
    kubectl describe limitrange training
    ```

    ✅ **Expected result:** `Used` and `Hard` for Pods, CPU and memory. The defaults `50m` and `256Mi`.

5. The defaults were added to your Pods, even though your YAML had no `resources:`:

    ```bash
    kubectl get pods -o yaml | grep -A4 "resources:"
    ```

    ✅ **Expected result:** `requests: cpu: 50m, memory: 256Mi` and `limits: memory: 1Gi`.

6. Try to break the quota (ask the trainer first):

    ```bash
    kubectl create deployment big --image=traefik/whoami:v1.12 --replicas=30
    kubectl get deployment big
    kubectl get events --field-selector reason=FailedCreate
    ```

    ✅ **Expected result:** `READY` stays below 30. The events say `exceeded quota`. The quota protects the cluster: one person can't use everything.

    Clean up:

    ```bash
    kubectl delete deployment big
    ```

## 🧑‍🏫 What the trainer ran

```bash
aws sso login --profile <AWS_PROFILE>   # log in to AWS, no keys on disk
cd cluster/terraform
terraform init                          # download the AWS, Kubernetes and Helm plugins
terraform apply                         # create everything: ~15-20 minutes
terraform output training_host          # the address of Traefik's load balancer
# ... the training ...
terraform destroy                       # delete everything at the end
```

The participants are only a list of names in a settings file. One more name + `terraform apply` = one more namespace with everything above.

## 🤔 Questions

1. Why do the worker nodes have no public IP? How do they download images from Docker Hub?
2. Why can't you run `kubectl get nodes`?
3. Your YAML has no `resources:`. Where do the `50m` / `256Mi` in your Pods come from?
4. Why does every participant use Traefik instead of an own `LoadBalancer` Service?

⬅️ Back to the [overview](../README.md)
