# Module 2: Deployments

## 🎯 Goal

- Turn the Pod from module 1 into a **Deployment**
- See **self-healing** in action
- Split frontend and backend into **two Deployments**
- **Scale** the backend to 3 Pods

## 📖 Concept

A Pod on its own is fragile. If it crashes or its node dies, it's gone.
A **Deployment** fixes that: you describe the **desired state** ("I want 1 Pod that looks like *this*"), and Kubernetes keeps making it true.

```mermaid
flowchart LR
    D[Deployment<br/>replicas: 3] --> RS[ReplicaSet]
    RS --> P1[Pod]
    RS --> P2[Pod]
    RS --> P3[Pod]
```

How does a Deployment know which Pods are "its" Pods? Through **labels**:

| Field | Purpose |
|---|---|
| `spec.selector.matchLabels` | "I own all Pods with these labels" |
| `spec.template.metadata.labels` | Labels each new Pod gets. **Must match the selector** |
| `spec.template.spec` | The Pod spec, exactly what you wrote in module 1 |

## 🛠️ Steps

> `cd 02-deployments`

### Step 1: Create a Deployment from the Pod

1. Open [`todo-app-deployment.yaml`](todo-app-deployment.yaml). Follow the `TODO` comment: paste the Pod spec from module 1 (with the **fixed** image tag!).

    <details>
    <summary>💡 Hint: how it should look</summary>

    ```yaml
      template:
        metadata:
          labels:
            app.kubernetes.io/name: todo-app
            app.kubernetes.io/component: full-app
        spec:
          containers:
            - name: frontend
              image: ikirakosyan/demo_frontend:0.8.0
              ports:
                - containerPort: 9080
            - name: backend
              image: ikirakosyan/demo_backend:<FIXED_TAG>
              ports:
                - containerPort: 8080
          hostAliases:
            - ip: "127.0.0.1"
              hostnames:
                - "todo-app-backend"
    ```

    YAML is **indentation-sensitive**. Use spaces, never tabs.

    </details>

2. Apply it:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

3. Check the result:

    ```bash
    kubectl get deployments
    kubectl get pods
    ```

    ✅ **Expected result:**

    ```text
    NAME       READY   UP-TO-DATE   AVAILABLE   AGE
    todo-app   1/1     1            1           40s

    NAME                        READY   STATUS    RESTARTS   AGE
    todo-app-7d9c6b5f4d-x2kqp   2/2     Running   0          40s
    ```

    Notice the Pod name: `<deployment>-<replicaset-hash>-<random>`. The Deployment generated it.

### Step 2: Self-healing

1. Delete the Pod (copy its full name from `kubectl get pods`):

    ```bash
    kubectl delete pod <POD_NAME>
    ```

2. Look again:

    ```bash
    kubectl get pods
    ```

    ✅ **Expected result:** a **new** Pod with a different name is already starting.
    The Deployment noticed "desired: 1, actual: 0" and fixed it. That's self-healing.

### Step 3: Split frontend and backend

Putting frontend and backend in one Pod is bad practice: you can't scale or update them independently.
Let's split them into **two Deployments**.

1. Delete the current Deployment:

    ```bash
    kubectl delete -f todo-app-deployment.yaml
    ```

    > **Why delete?** The `selector` of a Deployment can't be changed after creation, and we are about to change it.

2. Edit `todo-app-deployment.yaml` so it contains **two** Deployments in one file, separated by `---`:

    | | Deployment 1 | Deployment 2 |
    |---|---|---|
    | `metadata.name` | `todo-app-frontend` | `todo-app-backend` |
    | label `app.kubernetes.io/name` | `todo-app` | `todo-app` |
    | label `app.kubernetes.io/component` | `frontend` | `backend` |
    | container | `frontend` only | `backend` only |
    | `hostAliases` | ✅ keep it (for now) | ❌ remove |

    Remember to change the labels in **both** places: `selector.matchLabels` **and** `template.metadata.labels`.

    <details>
    <summary>💡 Hint: file structure</summary>

    ```yaml
    apiVersion: apps/v1
    kind: Deployment
    metadata:
      name: todo-app-frontend
    spec:
      # ... selector + template with component: frontend
    ---
    apiVersion: apps/v1
    kind: Deployment
    metadata:
      name: todo-app-backend
    spec:
      # ... selector + template with component: backend
    ```

    </details>

    <details>
    <summary>🤔 Why does the frontend still need <code>hostAliases</code>?</summary>

    The frontend's web server (nginx) forwards `/api/...` calls to a host called `todo-app-backend`.
    nginx checks that this name exists **when it starts**. If it doesn't, nginx refuses to start and the container crashes.
    The `hostAliases` entry is a temporary trick to make the name exist. In module 3 you replace it with a real Service.

    </details>

3. Apply:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

4. Check:

    ```bash
    kubectl get deployments
    kubectl get pods --show-labels
    ```

    ✅ **Expected result:** two Deployments, each with one Pod `1/1 Running`, and the labels you set.

### Step 4: Scale the backend

1. In `todo-app-deployment.yaml`, set `spec.replicas: 3` for **`todo-app-backend`** and apply:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

2. Check:

    ```bash
    kubectl get pods -l app.kubernetes.io/component=backend
    ```

    ✅ **Expected result:** three Pods named `todo-app-backend-...`.
    `-l` filters by label. You'll use it a lot.

3. You can also scale **without editing the file**:

    ```bash
    kubectl scale deployment todo-app-backend --replicas=1
    ```

    > ⚠️ Changes made with `kubectl scale` or `kubectl edit` only exist in the cluster.
    > The next `kubectl apply -f` overwrites them with what's in your file.
    > In real projects, **the file (in Git) is the source of truth**.

4. Set the backend back to `replicas: 1` in the file and apply again. Leave everything running for module 3.

## 🏁 Checkpoint

```bash
kubectl get deployments
```

```text
NAME                READY   UP-TO-DATE   AVAILABLE
todo-app-backend    1/1     1            1
todo-app-frontend   1/1     1            1
```

## 🤔 Questions

1. What's the difference between deleting a Pod and deleting a Deployment?
2. How does a Deployment find its Pods?
3. Could you scale the frontend and backend independently before the split?
4. Why is the scaled backend actually a problem right now? (Hint: each backend keeps the todos **in its own memory**.)

## 📚 Links

- [Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/)
- [Labels and selectors](https://kubernetes.io/docs/concepts/overview/working-with-objects/labels/)
- [Recommended labels](https://kubernetes.io/docs/concepts/overview/working-with-objects/common-labels/)

➡️ Next: [Module 3: Networking](../03-networking/README.md)
