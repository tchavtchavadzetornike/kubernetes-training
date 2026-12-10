# Module 3: Networking

## 🎯 Goal

- Give the backend and frontend stable names with **Services**
- Let the frontend find the backend via **cluster DNS**
- Open the app **in your browser** through an **IngressRoute**

## 📖 Concept

Pods come and go, and each new Pod gets a **new IP address**. So you can't hard-code Pod IPs.

| Object | What it does | Reachable from |
|---|---|---|
| **Service** (`ClusterIP`) | One stable name + IP in front of a group of Pods (chosen by **labels**). Load-balances between them | Inside the cluster |
| **IngressRoute** (Traefik) | Routes HTTP requests from outside to a Service, based on the URL path | Internet / your browser |

```mermaid
flowchart LR
    U([🧑 Browser]) -->|/&lt;ns&gt;/...| I[IngressRoute<br/>+ strip-prefix]
    I -->|:80| FS[Service<br/>todo-app-frontend]
    FS -->|:9080| F[frontend Pod]
    F -->|http://todo-app-backend/api/...| BS[Service<br/>todo-app-backend]
    BS -->|:8080| B1[backend Pod]
```

**Two port numbers in every Service. Don't mix them up:**

| Field | Meaning |
|---|---|
| `port` | The port of the **Service**. Other Pods call `http://<service-name>:<port>` |
| `targetPort` | The port of the **container** (`containerPort`). Where traffic finally ends up |

**DNS:** every Service automatically gets a DNS name. Inside the same namespace, the Service name is enough: `http://todo-app-backend`.

### What is an Ingress and why do we need it?

**The problem:** a Service works only **inside** the cluster. Your browser is **outside**, so it can't reach a Service directly.

**The solution:** an Ingress. It is the door from the outside into the cluster.

- The cluster has **one** public address: `<TRAINING_HOST>` (the trainer gives it to you).
- All browser requests arrive there, from all participants.
- The Ingress looks at the **URL path** and sends each request to the right Service:

```text
http://<TRAINING_HOST>/anna/  ->  Service todo-app-frontend in namespace anna
http://<TRAINING_HOST>/max/   ->  Service todo-app-frontend in namespace max
```

**Two parts:**

| Part | What it is | Who makes it |
|---|---|---|
| **Ingress controller** | A program running in the cluster. It receives all traffic from outside. Ours is **Traefik** | Already installed by the trainer |
| **Ingress rule** | Your rule: "this path goes to this Service". We write it as an **IngressRoute** | You, in this module |

> Kubernetes also has a built-in kind called `Ingress` for the same job. We use Traefik's `IngressRoute` because it is easier to read.

**Why the Middleware (`stripPrefix`)?** The frontend knows nothing about your namespace. It expects `/` and `/api/...`.
So before the request reaches your Service, the Middleware removes `/<your-namespace>` from the start of the URL:

```text
/anna/api/info  ->  /api/info
```

**Why not without an Ingress?**

- `kubectl port-forward` works only on your own laptop, and only while the command runs. Good for testing, not for users.
- A Service of type `LoadBalancer` gets its own public address from AWS. That's one paid load balancer per Service. An Ingress shares one address for everything.

## 🛠️ Steps

> `cd 03-networking`

### Step 1: Start from a known state

This folder contains the result of module 2:

```bash
kubectl apply -f todo-app-deployment.yaml
kubectl get pods
```

✅ **Expected result:** one `todo-app-frontend-...` and one `todo-app-backend-...` Pod, both `1/1 Running`.

### Step 2: Backend Service

1. Read [`todo-app-backend-service.yaml`](todo-app-backend-service.yaml), then create it:

    ```bash
    kubectl apply -f todo-app-backend-service.yaml
    kubectl get services
    ```

2. Check that the Service actually found the backend Pod:

    ```bash
    kubectl describe service todo-app-backend
    ```

    ✅ **Expected result:** a line like `Endpoints: 10.42.0.15:8080`, which is the IP of your backend Pod.

    > ❗ If `Endpoints` is **empty** (`<none>`), the `selector` doesn't match the Pod labels.
    > This is the **#1 networking mistake** in Kubernetes. Compare with `kubectl get pods --show-labels`.

3. Now the name `todo-app-backend` exists for real, so the frontend doesn't need the `hostAliases` trick anymore.
   **Delete the whole `hostAliases:` block** from the frontend in `todo-app-deployment.yaml` and apply:

    ```bash
    kubectl apply -f todo-app-deployment.yaml
    ```

    <details>
    <summary>🤔 Why does this matter?</summary>

    With `hostAliases`, the name `todo-app-backend` pointed to `127.0.0.1`, which is the frontend Pod **itself**.
    Since the split, the backend is no longer in that Pod, so API calls would go nowhere.
    Without `hostAliases`, the name is resolved by the **cluster DNS** and points to the backend Service.

    </details>

4. Test it from **inside the frontend** Pod. `deploy/<name>` picks a Pod of that Deployment for you:

    ```bash
    kubectl exec -it deploy/todo-app-frontend -- sh
    ```

    Inside the container:

    ```bash
    nslookup todo-app-backend
    curl http://todo-app-backend/api/info
    exit
    ```

    ✅ **Expected result:** `nslookup` shows the Service IP, and `curl` returns `We <3 Kubernetes`.

    > No port in the URL? HTTP uses port **80** by default, which is the Service `port`.

### Step 3: Frontend Service

1. Open [`todo-app-frontend-service.yaml`](todo-app-frontend-service.yaml) and replace the two placeholders.

    <details>
    <summary>💡 Hint</summary>

    - `selector`: the labels of the **frontend** Pods. Look at the frontend Deployment or the backend Service file.
    - `targetPort`: the `containerPort` of the frontend container.

    </details>

2. Create it and check the endpoints:

    ```bash
    kubectl apply -f todo-app-frontend-service.yaml
    kubectl describe service todo-app-frontend
    ```

3. Test from **inside the backend** Pod this time:

    ```bash
    kubectl exec -it deploy/todo-app-backend -- curl -s http://todo-app-frontend
    ```

    ✅ **Expected result:** HTML output starting with `<!doctype html>`.

### Step 4: IngressRoute, the way in from outside

1. Open [`todo-app-ingress.yaml`](todo-app-ingress.yaml) and replace all placeholders:
    - `<YOUR_NAMESPACE>` (2 times): your namespace name, e.g. `max-mustermann`
    - the frontend **Service** name and **Service** port (not the container port!)

2. Apply it:

    ```bash
    kubectl apply -f todo-app-ingress.yaml
    kubectl get ingressroute,middleware
    ```

3. Open in your browser (the trainer tells you `<TRAINING_HOST>`):

    ```text
    http://<TRAINING_HOST>/<YOUR_NAMESPACE>/
    ```

    > ⚠️ The **trailing slash `/`** at the end is important. Without it the page loads blank.

    ✅ **Expected result:** the Todo app. **Add a few todos.** If that works, the full chain *Browser → Ingress → frontend → backend* is working! 🎉

<details>
<summary>🔧 Plan B: Ingress doesn't work? Use port-forward</summary>

`port-forward` tunnels a port from your laptop directly to a Service. It's great for debugging:

```bash
kubectl port-forward service/todo-app-frontend 8080:80
```

Open <http://localhost:8080/> and stop with `Ctrl+C`.

</details>

## 🏁 Checkpoint

```bash
kubectl get deployments,services,ingressroutes
```

- [ ] Two Deployments, two Services (both with endpoints), one IngressRoute
- [ ] The Todo app opens in your browser and you can add todos

**Leave everything running**. Module 4 continues from here.

## 🤔 Questions

1. What is the difference between `port` and `targetPort`?
2. A Service shows `Endpoints: <none>`. What do you check first?
3. Why do we use the Service name instead of the Pod IP?
4. Scale the backend to 3 replicas and refresh the app a few times. What happens to your todos, and why? (Scale back to 1 afterwards.)

## 📚 Links

- [Services](https://kubernetes.io/docs/concepts/services-networking/service/)
- [DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
- [Debug Services](https://kubernetes.io/docs/tasks/debug/debug-application/debug-service/)
- [Traefik IngressRoute](https://doc.traefik.io/traefik/routing/providers/kubernetes-crd/)

➡️ Next: [Module 4: Configuration](../04-configuration/README.md)
