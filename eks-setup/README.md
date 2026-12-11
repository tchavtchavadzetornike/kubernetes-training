# How our training cluster was built (AWS EKS)

## 🎯 Goal

- See the **real files** that built the cluster
- Follow the **step-by-step guide** to create the same cluster in an AWS account
- See what was created **in your namespace**, with `kubectl`

Everything was created with **Terraform**: you write what you want in `.tf` files, and `terraform apply` creates it in AWS.
Nobody clicked in the AWS console.

## 📁 The files

```text
cluster/
├── terraform/
│   ├── versions.tf               # which plugins: AWS, Kubernetes, Helm. And how to log in
│   ├── variables.tf              # settings: region, Kubernetes version, node type, names
│   ├── terraform.tfvars          # YOUR values: the list of participants (not in Git)
│   ├── network.tf                # VPC, 4 subnets, internet gateway, NAT gateway
│   ├── iam.tf                    # AWS roles for the cluster, the nodes, the disk driver
│   ├── eks.tf                    # the EKS cluster, the worker nodes, the add-ons
│   ├── platform.tf               # disk type gp3, Traefik (Helm chart)
│   ├── students.tf               # per participant: namespace, quota, rights, kubeconfig
│   ├── outputs.tf                # what Terraform prints at the end: the address
│   └── terraform.tfstate         # Terraform's memory of what it created (not in Git)
└── kubeconfigs/                  # created by terraform apply (not in Git)
    ├── admin.kubeconfig          # for the trainer
    ├── john-smith.kubeconfig     # one per participant
    └── max-mustermann.kubeconfig
```

> You only **change** `terraform.tfvars`. All other `.tf` files describe the cluster and stay the same.

## 🪜 Step by step: create the cluster on AWS

### 1. Tools on your laptop

```bash
brew install awscli terraform kubectl helm      # Windows: winget install Amazon.AWSCLI Hashicorp.Terraform Kubernetes.kubectl Helm.Helm
terraform version                                # Terraform v1.15.8
```

### 2. Log in to AWS

```bash
aws sso login --profile <AWS_PROFILE>
```

A browser window opens, you log in. No access keys are stored on your disk. Terraform uses this login.

### 3. Write the names of the participants

```bash
cd cluster/terraform
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars`:

```hcl
students = [
  "john-smith",
  "max-mustermann",
]
```

Every name becomes a namespace and a kubeconfig. Lowercase, `a-z`, `0-9` and `-` only.

### 4. Download the plugins

```bash
terraform init
```

```text
Initializing provider plugins...
- Installing hashicorp/aws v6.x...
- Installing hashicorp/kubernetes v2.x...
- Installing hashicorp/helm v2.x...
Terraform has been successfully initialized!
```

### 5. See what will be created (nothing is created yet)

```bash
terraform plan
```

```text
  # aws_vpc.this will be created
  # aws_eks_cluster.this will be created
  # kubernetes_namespace_v1.student["john-smith"] will be created
  ...
Plan: 91 to add, 0 to change, 0 to destroy.
```

### 6. Create everything (about 15 to 20 minutes)

```bash
terraform apply          # shows the plan again, then type: yes
```

```text
aws_vpc.this: Creating...
aws_eks_cluster.this: Still creating... [10m0s elapsed]
helm_release.traefik: Creation complete
...
Apply complete! Resources: 91 added, 0 changed, 0 destroyed.

Outputs:
training_host = "a2b4...-6a4f....elb.eu-central-1.amazonaws.com"
```

Terraform creates things in the right order by itself: first the network, then the cluster, then the nodes, then Traefik, then the namespaces.

### 7. Check it and send the kubeconfigs

```bash
export KUBECONFIG=../kubeconfigs/admin.kubeconfig
kubectl get nodes                       # 2 nodes, Ready
kubectl -n traefik get service traefik  # EXTERNAL-IP = the training address
ls ../kubeconfigs/                      # one file per participant
```

Send every participant **their own** kubeconfig file, privately. It contains their token.

### 8. At the end: delete everything

```bash
terraform destroy        # type: yes. About 10-15 minutes
```

```text
Destroy complete! Resources: 91 destroyed.
```

> A new participant later? Add the name to `terraform.tfvars`, run `terraform apply` again. Terraform only adds what is missing.

## 🧱 What the files create: the real code (shortened)

### `network.tf`: our own network

```hcl
resource "aws_vpc" "this" {
  cidr_block = "10.60.0.0/16"                      # our own network. Your Pod IPs come from here
}

resource "aws_subnet" "public" {                   # 2x: load balancer + NAT gateway
  count             = 2
  cidr_block        = cidrsubnet("10.60.0.0/16", 4, count.index)
  availability_zone = local.azs[count.index]       # 2 data centers
}

resource "aws_subnet" "private" {                  # 2x: the worker nodes. No public IP
  count      = 2
  cidr_block = cidrsubnet("10.60.0.0/16", 3, count.index + 4)
}

resource "aws_nat_gateway" "this" {                # nodes -> internet (Docker Hub), not the other way
  subnet_id = aws_subnet.public[0].id
}
```

### `eks.tf`: the cluster and the nodes

```hcl
resource "aws_eks_cluster" "this" {
  name    = "kube-training"
  version = "1.37"                                 # Kubernetes version
  vpc_config {
    subnet_ids             = concat(aws_subnet.private[*].id, aws_subnet.public[*].id)
    endpoint_public_access = true                  # your kubectl reaches the API over the internet (443)
  }
}

resource "aws_eks_node_group" "this" {
  instance_types = ["t3.large"]                    # 2 CPUs, 8 GiB memory per node
  subnet_ids     = aws_subnet.private[*].id        # nodes only in private subnets
  scaling_config {
    desired_size = 2                               # about 4 participants per node
    min_size     = 1
    max_size     = 10
  }
}
```

### `eks.tf`: the add-ons

```hcl
resource "aws_eks_addon" "vpc_cni"    { addon_name = "vpc-cni" }             # every Pod gets an IP from the VPC
resource "aws_eks_addon" "kube_proxy" { addon_name = "kube-proxy" }          # makes Service IPs work
resource "aws_eks_addon" "coredns"    { addon_name = "coredns" }             # DNS: todo-app-backend -> Service IP
resource "aws_eks_addon" "ebs_csi"    { addon_name = "aws-ebs-csi-driver" }  # AWS disks for PVCs (module 5)
```

### `platform.tf`: Traefik, installed with Helm

```hcl
resource "helm_release" "traefik" {
  name       = "traefik"
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  namespace  = "traefik"
  values = [yamlencode({
    service = { annotations = {
      "service.beta.kubernetes.io/aws-load-balancer-type"   = "nlb"              # AWS Network Load Balancer
      "service.beta.kubernetes.io/aws-load-balancer-scheme" = "internet-facing"  # reachable from the internet
    } }
  })]
}
```

The same as `helm install traefik traefik/traefik -n traefik` (module 9), but written in Terraform.

### `students.tf`: one name in the list = one namespace

```hcl
resource "kubernetes_namespace_v1" "student" {
  for_each = toset(var.students)                   # one copy per name in terraform.tfvars
  metadata { name = each.key }                     # each.key = "john-smith"
}

resource "kubernetes_resource_quota_v1" "student" {
  for_each = kubernetes_namespace_v1.student
  metadata {
    name      = "training"
    namespace = each.key
  }
  spec { hard = { pods = "25", "requests.memory" = "5Gi", "services.loadbalancers" = "0" } }
}

resource "kubernetes_role_binding_v1" "student_admin" {
  for_each = kubernetes_service_account_v1.student
  role_ref { kind = "ClusterRole", name = "admin" }                       # admin...
  subject  { kind = "ServiceAccount", name = "student", namespace = each.key }   # ...only in this namespace
}
```

Written as normal Kubernetes YAML, the same objects are in [`one-participant.yaml`](one-participant.yaml).

## 👤 Your namespace: what Terraform created

Real output (the namespace name is changed to `john-smith`):

```text
$ kubectl get resourcequota,limitrange,serviceaccount,rolebinding,secret
NAME                     REQUEST                                              LIMIT
resourcequota/training   pods: 3/25, requests.cpu: 150m/3,                   limits.memory: 3Gi/12Gi
                         requests.memory: 768Mi/5Gi, persistentvolumeclaims: 0/4, ...

NAME                  CREATED AT
limitrange/training   2026-12-09T10:51:16Z

NAME                     AGE
serviceaccount/default   43h
serviceaccount/student   43h          <- "you"

NAME                                                    ROLE
rolebinding.rbac.authorization.k8s.io/student-admin     ClusterRole/admin
rolebinding.rbac.authorization.k8s.io/student-traefik   ClusterRole/training-traefik-edit

NAME                   TYPE                                  DATA
secret/student-token   kubernetes.io/service-account-token   3       <- the token in your kubeconfig
```

## 🛠️ See it yourself

Run these in **your** namespace. The output below is real (namespace name changed to `john-smith`).

1. Where do your Pods run, and which IPs do they have?

    ```text
    $ kubectl get pods -o wide
    NAME                                READY   STATUS    IP              NODE
    todo-app-backend-749b898464-kj4ln   1/1     Running   10.60.169.9     ip-10-60-186-34.eu-central-1.compute.internal
    todo-app-frontend-cb94f679-j8ccs    1/1     Running   10.60.190.192   ip-10-60-186-34.eu-central-1.compute.internal
    ```

    Pod IPs `10.60.x.x` come from the VPC (`vpc-cni`). The nodes are named after their own IP in the private subnet.

2. Who are you?

    ```text
    $ kubectl auth whoami
    Username    system:serviceaccount:john-smith:student
    ```

3. What are you allowed to do?

    ```text
    $ kubectl auth can-i create deployments
    yes
    $ kubectl auth can-i create ingressroutes.traefik.io
    yes
    $ kubectl auth can-i create pods -n kube-system
    no
    $ kubectl get nodes
    Error from server (Forbidden): nodes is forbidden: User "system:serviceaccount:john-smith:student"
    cannot list resource "nodes" in API group "" at the cluster scope
    ```

4. Your limits, and the defaults that were added to your Pods:

    ```text
    $ kubectl describe resourcequota training
    Resource                Used   Hard
    limits.memory           4Gi    12Gi
    pods                    4      25
    requests.cpu            200m   3
    requests.memory         1Gi    5Gi

    $ kubectl describe limitrange training
    Type        Resource  Default Request  Default Limit
    Container   memory    256Mi            1Gi
    Container   cpu       50m              -

    $ kubectl get pods -o yaml | grep -A4 "resources:"
          resources:
            limits:
              memory: 1Gi
            requests:
              cpu: 50m
    ```

    Your YAML files have no `resources:`. The LimitRange added them.

5. Try to break the quota (ask the trainer first):

    ```text
    $ kubectl create deployment big --image=traefik/whoami:v1.12 --replicas=30
    $ kubectl get deployment big
    NAME   READY   UP-TO-DATE   AVAILABLE
    big    8/30    8            8
    $ kubectl get events --field-selector reason=FailedCreate
    Error creating: pods "big-..." is forbidden: exceeded quota: training,
    requested: limits.memory=1Gi, used: limits.memory=12Gi, limited: limits.memory=12Gi
    ```

    Only 8 of 30 Pods start: every Pod gets 1Gi, and the whole namespace may use 12Gi. Clean up:

    ```bash
    kubectl delete deployment big
    ```

## 🤔 Questions

1. Which file do you change to add a participant? Which command do you run then?
2. Why do the worker nodes have no public IP? How do they download images from Docker Hub?
3. Why can't you run `kubectl get nodes`?
4. Your YAML has no `resources:`. Where do the `50m` / `256Mi` in your Pods come from?

⬅️ Back to the [overview](../README.md)
