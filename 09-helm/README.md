# Module 9: Helm

## 🎯 Goal

- Install the **whole todo app with one command**
- Change settings with a **values file** instead of editing YAML
- Go back to an older version with **rollback**

## 📖 Concept

On day 1 you applied many YAML files one by one: 2 Deployments, 2 Services, an IngressRoute, a Middleware, a Secret.
You filled in placeholders by hand. To change something, you edited the files. There was no "undo".

**Helm** packs all these YAML files into **one package**, called a **chart**. The YAML files have gaps like `{{ .Values.frontend.replicas }}`. Helm fills the gaps with **values**, then sends everything to Kubernetes.

| Word | What it means | In this module |
|---|---|---|
| **Chart** | The package: YAML files with gaps + a file with default values | the folder `todo-app/` |
| **Values** | The settings that fill the gaps | `todo-app/values.yaml` (defaults), `my-values.yaml` (your changes) |
| **Release** | One installed copy of a chart, with a name | `todo-app` |
| **Revision** | Every install, upgrade or rollback gets a new number: 1, 2, 3... | `helm history todo-app` |

```text
todo-app/                     the chart
├── Chart.yaml                name and version of the chart
├── values.yaml               default settings
└── templates/                YAML files with gaps {{ ... }}
    ├── frontend.yaml         Deployment + Service
    ├── backend.yaml          Deployment + Service
    ├── secret.yaml           login (only when auth is on)
    ├── ingressroute.yaml     IngressRoute + Middleware
    └── NOTES.txt             the text Helm prints after install
```

**The most used commands:**

| Command | What it does |
|---|---|
| `helm template <release> <chart>` | Show the finished YAML. Sends **nothing** to the cluster |
| `helm install <release> <chart>` | Install, revision 1 |
| `helm upgrade <release> <chart> -f my-values.yaml` | Change, new revision |
| `helm list` | Which releases are installed |
| `helm history <release>` | All revisions |
| `helm rollback <release> <revision>` | Go back to an old revision |
| `helm uninstall <release>` | Remove everything of this release |

## 🛠️ Steps

> `cd 09-helm`

### Step 0: Install Helm

| OS | Command |
|---|---|
| macOS | `brew install helm` |
| Windows | `winget install -e --id Helm.Helm` |
| Linux | see [helm.sh/docs/intro/install](https://helm.sh/docs/intro/install/) |

Then open a **new** terminal and check:

```bash
helm version
```

✅ **Expected result:** a version like `v3.19.1` or `v4.x`.

> ❗ New terminal = `KUBECONFIG` is gone. Set it again (module 0), then check with `kubectl get pods`.

### Step 1: Remove the old app

Helm only manages what **Helm** created. Your old Deployments and Services have the same names as the ones in the chart, so they must go first:

```bash
kubectl delete deployment todo-app-frontend todo-app-backend todo-app-database --ignore-not-found
kubectl delete statefulset todo-app-database --ignore-not-found
kubectl delete service todo-app-frontend todo-app-backend todo-app-database --ignore-not-found
kubectl delete secret todo-app-basic-auth todo-app-database-secret --ignore-not-found
kubectl delete ingressroute todo-app --ignore-not-found
kubectl delete middleware todo-app-strip-prefix --ignore-not-found
kubectl get all
```

✅ **Expected result:** no `todo-app-...` Deployments, Pods or Services anymore.

### Step 2: Look inside the chart

1. Open [`todo-app/values.yaml`](todo-app/values.yaml). These are the settings, for example `frontend.replicas: 1`.

2. Open [`todo-app/templates/frontend.yaml`](todo-app/templates/frontend.yaml). Find the gaps:

    | In the template | Filled with | Result |
    |---|---|---|
    | `{{ .Release.Name }}-frontend` | the release name you choose | `todo-app-frontend` |
    | `{{ .Values.frontend.replicas }}` | `frontend.replicas` from the values | `1` |
    | `{{ .Values.frontend.image }}` | `frontend.image` from the values | `ikirakosyan/demo_frontend:0.8.0` |

3. Open [`todo-app/templates/ingressroute.yaml`](todo-app/templates/ingressroute.yaml). `{{ .Release.Namespace }}` = **your namespace**. Helm fills it in, so this time there is no `<YOUR_NAMESPACE>` to replace.

### Step 3: See the finished YAML, without installing

```bash
helm template todo-app ./todo-app
```

✅ **Expected result:** normal Kubernetes YAML, like on day 1: Services, Deployments, IngressRoute, Middleware. All gaps are filled.

> `helm template` sends **nothing** to the cluster. Use it to check what Helm would do.

### Step 4: Install

```bash
helm install todo-app ./todo-app
```

> ⚠️ The release name **must be `todo-app`**. The frontend calls the backend by the name `todo-app-backend`, and the chart builds that name from the release name.

✅ **Expected result:** Helm prints the text from `NOTES.txt` with your URL.

```bash
helm list
kubectl get pods,services,ingressroute
```

✅ **Expected result:** `helm list` shows `todo-app`, `REVISION 1`, `STATUS deployed`. 2 Pods are `Running`.

Open `http://<TRAINING_HOST>/<YOUR_NAMESPACE>/` in your browser and add a todo.

### Step 5: Change a setting with a values file

1. Open [`my-values.yaml`](my-values.yaml) and change `replicas: 1` to `replicas: 2`:

    ```yaml
    frontend:
      replicas: 2
    ```

2. Upgrade:

    ```bash
    helm upgrade todo-app ./todo-app -f my-values.yaml
    kubectl get pods
    helm history todo-app
    ```

    ✅ **Expected result:** 2 frontend Pods. `helm history` shows revision 1 and 2.

    > Only write in `my-values.yaml` what you want to **change**. Everything else comes from `todo-app/values.yaml`.

### Step 6: Turn the login on

1. Add the login to `my-values.yaml`:

    ```yaml
    frontend:
      replicas: 2
      auth:
        enabled: true
        password: "my-password"
    ```

2. Upgrade and check:

    ```bash
    helm upgrade todo-app ./todo-app -f my-values.yaml
    kubectl get pods
    kubectl get secret todo-app-auth
    ```

3. Open the app in a **private window**.

    ✅ **Expected result:** a login popup. User `admin`, password `my-password`.

    > In module 4 you needed `rollout restart` after changing a Secret. Here Helm replaces the Pods **by itself**.
    > Why? Look at `checksum/auth` in `templates/frontend.yaml`: it changes when the login changes, so the Pod template changes, so Kubernetes starts new Pods.

### Step 7: Roll back

You don't want the login anymore. Go back to revision 2 (2 frontend Pods, no login):

```bash
helm rollback todo-app 2
helm history todo-app
kubectl get pods
```

✅ **Expected result:** `helm history` shows a **new** revision 4: "Rollback to 2". The app has no login again (private window!).

> A rollback never deletes history. It creates a new revision with the old settings.

### Step 8: Where does Helm keep the history?

```bash
kubectl get secrets
```

✅ **Expected result:** Secrets named `sh.helm.release.v1.todo-app.v1`, `...v2`, `...v3`, `...v4`. One per revision. That is Helm's memory, inside your namespace.

**Leave the app running.** Module 10 continues from here.

## ❗ Common errors

| You see | Why | Fix |
|---|---|---|
| `helm: command not found` | Helm not installed, or old terminal | Step 0, then a new terminal (and set `KUBECONFIG` again) |
| `... exists and cannot be imported into the current release` | An old resource from day 1 has the same name | Step 1: delete it, then install again |
| `cannot re-use a name that is still in use` | `todo-app` is already installed | Use `helm upgrade`, not `helm install` |
| Frontend `CrashLoopBackOff`, log says `host not found in upstream "todo-app-backend"` | Release name is not `todo-app` | `helm uninstall <name>`, then `helm install todo-app ./todo-app` |
| `Kubernetes cluster unreachable` | `KUBECONFIG` not set in this terminal | Set it again (module 0) |

## 🏁 Checkpoint

- [ ] `helm list` shows `todo-app`
- [ ] `helm history todo-app` shows 4 revisions
- [ ] The app opens in your browser

## 🤔 Questions

1. What is the difference between a chart and a release?
2. What does `helm template` do, and why is it useful?
3. After a rollback, why is there a **new** revision instead of going back to the old number?
4. Why didn't you need `rollout restart` in step 6?

## 📚 Links

- [Helm: quickstart](https://helm.sh/docs/intro/quickstart/)
- [Helm: chart template guide](https://helm.sh/docs/chart_template_guide/)
- [Artifact Hub](https://artifacthub.io/): public Helm charts

➡️ Next: [Module 10: Advanced Ingress & networking](../10-advanced-ingress/README.md)
