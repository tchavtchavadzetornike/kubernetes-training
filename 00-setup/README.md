# Module 0: Setup

## 🎯 Goal

- `kubectl` is installed and talks to the training cluster
- You work in **your own namespace**, so you don't interfere with the other participants

## 📖 Concept

- **`kubectl`** is the command-line tool for Kubernetes. It sends your requests to the cluster's API server.
- A **kubeconfig** file tells `kubectl` *which* cluster to talk to and *who* you are. You get it from the trainer.
- A **namespace** is like a folder inside the cluster. Everyone gets their own, so two people can each have a Deployment called `todo-app-backend` without conflict.

## 🛠️ Steps

### 1. Install kubectl

Skip this if `kubectl version --client` already works.

| OS | Command |
|---|---|
| macOS | `brew install kubectl` |
| Windows | `winget install -e --id Kubernetes.kubectl` |
| Linux | see [official docs](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/) |

### 2. Use the kubeconfig from the trainer

You get your own file from the trainer, named after you, for example `john-smith.kubeconfig`.
Save it in your Downloads folder and point `kubectl` to it.
Replace `<your-name>` below with the name of **your** file:

**macOS / Linux / Git Bash**

```bash
export KUBECONFIG=~/Downloads/<your-name>.kubeconfig
```

**Windows PowerShell**

```powershell
$env:KUBECONFIG="$HOME\Downloads\<your-name>.kubeconfig"
```

> ⚠️ This only applies to the current terminal window. If you open a new terminal, run it again.

> ❗ `connection to the server localhost:8080 was refused`? kubectl can't find your file. Check the path and file name: `ls ~/Downloads/*.kubeconfig`

### 3. Check the connection

```bash
kubectl get pods
```

✅ **Expected result:** `No resources found in <your-namespace> namespace.`
That is perfect: you are connected and your namespace is still empty.

If you see `Unauthorized`, `connection refused` or `no configuration has been provided`, check the `KUBECONFIG` path from step 2.

### 4. Check your namespace

```bash
kubectl config view --minify --output 'jsonpath={..namespace}'; echo
```

✅ **Expected result:** your namespace name (usually your name). If it's empty, set it:

```bash
kubectl config set-context --current --namespace=<YOUR_NAMESPACE>
```

### 5. Clone this repository

```bash
git clone https://github.com/tchavtchavadzetornike/kubernetes-training.git
cd kubernetes-training
```

## 💡 Tips that save time

<details>
<summary>Shorter commands with an alias (macOS / Linux)</summary>

```bash
alias k=kubectl
k get pods
```

</details>

<details>
<summary>Windows + Git Bash: <code>kubectl exec -it</code> hangs or fails</summary>

Git Bash needs `winpty` for interactive commands:

```bash
winpty kubectl exec -it <POD_NAME> -- sh
```

Or use PowerShell / Windows Terminal instead.

</details>

<details>
<summary>Watch resources change live</summary>

Add `-w` (watch) to any `get` command. Press `Ctrl+C` to stop.

```bash
kubectl get pods -w
```

</details>

## 🏁 Checkpoint

- [ ] `kubectl get pods` works without errors
- [ ] You know your namespace name
- [ ] The repository is cloned

➡️ Next: [Module 1: Pods](../01-pods/README.md)
