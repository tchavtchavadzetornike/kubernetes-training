# Kubernetes Hands-On Training

Welcome! In this training you will take a small **Todo app** and run it on Kubernetes, step by step.
You start with a single Pod. By the end, the app is reachable from your browser, protected with a password, stores its data in a database, and checks its own health.

> **No prior Kubernetes experience needed.** You only need a terminal and basic YAML knowledge.
> Every module explains the concept first, then you practice.

---

## The app you will deploy

The Todo app has three parts:

| Part | Image | Port | What it does |
|---|---|---|---|
| **Frontend** | [`ikirakosyan/demo_frontend:0.8.0`](https://hub.docker.com/r/ikirakosyan/demo_frontend/tags) | `9080` | Web UI (nginx). Forwards every `/api/...` request to the backend |
| **Backend** | [`ikirakosyan/demo_backend:0.3.0`](https://hub.docker.com/r/ikirakosyan/demo_backend/tags) | `8080` | REST API (Java). Stores todos in memory, or in PostgreSQL if configured |
| **Database** | `postgres:16` | `5432` | Added in module 5 so that the todos survive restarts |

This is what you will have built by the end of the training:

```mermaid
flowchart LR
    U([🧑 Browser]) -->|http://&lt;host&gt;/&lt;your-namespace&gt;/| I[IngressRoute<br/>Traefik]
    subgraph NS [Your namespace]
        I --> FS[Service<br/>todo-app-frontend :80]
        FS --> F[Deployment<br/>frontend :9080]
        F -->|/api/...| BS[Service<br/>todo-app-backend :80]
        BS --> B[Deployment<br/>backend :8080]
        B --> DS[Service<br/>todo-app-database :5432]
        DS --> D[(StatefulSet<br/>postgres + PVC)]
        S[[Secrets]] -.-> F
        S -.-> B
        S -.-> D
    end
```

---

## Learning path

| # | Module | You will learn | Time |
|---|---|---|---|
| 0 | [Setup](00-setup/README.md) | Connect to the cluster, select your namespace | 10 min |
| 1 | [Pods](01-pods/README.md) | Run containers, debug a broken Pod, read logs, `exec` into containers | 25 min |
| 2 | [Deployments](02-deployments/README.md) | Self-healing, labels, splitting the app, scaling | 25 min |
| 3 | [Networking](03-networking/README.md) | Services, cluster DNS, IngressRoute to open the app in your browser | 40 min |
| 4 | [Configuration](04-configuration/README.md) | Environment variables, Secrets, base64 | 25 min |
| ☁️ | [How our cluster was built](eks-setup/README.md) | AWS network, EKS, add-ons, Traefik, your namespace and rights. Start of day 2 | 25 min |
| 5 | [Persistence](05-persistence/README.md) | Stateless vs. stateful, PostgreSQL, PersistentVolumeClaims | 40 min |
| 6 | [StatefulSets](06-statefulsets/README.md) | Stable identities, `volumeClaimTemplates` | 25 min |
| 7 | [Probes](07-probes/README.md) | Readiness & liveness probes (TCP, HTTP, command) | 30 min |
| 8 | [Jobs & CronJobs](08-jobs/README.md) | Scheduled and one-off tasks | 20 min |
| 9 | [Helm](09-helm/README.md) | Install the whole app with one command, values, upgrade, rollback | 50 min |
| 10 | [Advanced Ingress & networking](10-advanced-ingress/README.md) | Full DNS names, other namespaces, host routing, Middlewares, traffic split | 50 min |

Extra material:

- 📋 [Cheatsheet](cheatsheet.md): the commands you will use most often
- 🛠️ [Troubleshooting](troubleshooting.md): what `ImagePullBackOff`, `CrashLoopBackOff`, `Pending` etc. mean and how to fix them

---

## How each module works

Each module folder contains:

- **`README.md`**: the instructions. Read it from top to bottom.
- **`*.yaml` files**: the starting files for the exercise. Some are complete, some contain `<PLACEHOLDERS>` for you to fill in.

Every README uses the same structure:

| Section | Meaning |
|---|---|
| 🎯 **Goal** | What you will be able to do afterwards |
| 📖 **Concept** | A short explanation, no more than one screen |
| 🛠️ **Steps** | Numbered steps. Run the commands **from inside the module folder** |
| ✅ **Expected result** | What you should see. If you see something else, stop and look |
| 💡 **Hint** | Click to expand. Try without the hint first! |
| 🏁 **Checkpoint** | Check that you are done before moving on |
| 🤔 **Questions** | Short questions to check your understanding |

> **Fell behind?** No problem. Every module starts from ready-made files, so you can always start the next module fresh.
> Ask the trainer if you are stuck for more than 5 minutes. That's what they are there for.

---

## Conventions used in this training

- We always use **`kubectl apply -f <file>`** to create *and* update resources. It is idempotent: you can run it as often as you want.
- All resources use the same two labels:
  - `app.kubernetes.io/name: todo-app` (which application)
  - `app.kubernetes.io/component: frontend | backend | database` (which part)
- `<SOMETHING_IN_CAPS>` is a placeholder. Replace it, **including** the `<` `>`.
- Commands run on **your machine**, unless the README explicitly says *"inside the container"*.

---

## Quick start

```bash
git clone https://github.com/tchavtchavadzetornike/kubernetes-training.git
cd kubernetes-training/00-setup
# ...and follow the README
```
