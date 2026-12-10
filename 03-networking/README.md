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

## 🛠️ Steps

> `cd 03-networking`

### Step 1: Start from a known state

This folder contains the result of module 2:

```bash
kubectl apply -f todo-app-deployment.yaml
kubectl get pods
```

✅ **Expected result:** one `todo-app-frontend-...` and one `todo-app-backend-...` Pod, both `1/1 Running`.

### Step 2: See the problem: Pod IPs change

Right now the frontend finds the backend through `hostAliases` in `todo-app-deployment.yaml`:

```yaml
hostAliases:
  - ip: "127.0.0.1"          # an IP address, written by hand
    hostnames:
      - "todo-app-backend"   # this name = that IP
```

`127.0.0.1` means "this Pod itself". In module 1 the backend was in the same Pod, so that was fine.
Since module 2 the backend runs in **its own Pod**, with its own IP. Let's see what that means.

1. See the IP of each Pod. Kubernetes gives every Pod an IP when the Pod starts. You don't choose it:

    ```bash
    kubectl get pods -o wide
    ```

    ✅ **Expected result:** a column `IP`, for example `10.0.1.23` for the frontend and `10.0.2.45` for the backend. **Write down the backend IP.**

2. From the frontend Pod, call the backend by its name:

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -sS --max-time 3 http://todo-app-backend/api/info
    ```

    ❌ **Expected result:** an error (`Failed to connect`). The name points to `127.0.0.1`, the frontend Pod itself. There is no backend there.

3. Now call the backend by **its IP** (your IP from 1., port `8080`):

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -sS --max-time 3 http://<BACKEND_POD_IP>:8080/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`. It works! So could we just write this IP into `hostAliases`? Let's test.

4. Delete the backend Pod. The Deployment creates a new one:

    ```bash
    kubectl delete pod -l app.kubernetes.io/component=backend
    kubectl get pods -o wide
    ```

    ✅ **Expected result:** a new backend Pod (new name) with a **new IP**.

5. Call the **old** IP again (the same command as in 3.):

    ❌ **Expected result:** an error (timeout). Nothing lives at that IP anymore.

**What you learned:** a Pod IP is only valid while that Pod lives. The Pod crashes, gets deleted, gets updated, or you scale: new Pod, new IP.
An IP written by hand breaks. We need a **name that stays the same** and always points to the current Pods. That is a **Service**.

### Step 3: Backend Service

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

5. Now repeat the test from Step 2: delete the backend Pod.

    ```bash
    kubectl delete pod -l app.kubernetes.io/component=backend
    kubectl get pods -o wide
    ```

    Wait until the new backend Pod is `Running`, then:

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -sS http://todo-app-backend/api/info
    kubectl describe service todo-app-backend
    ```

    ✅ **Expected result:** `We <3 Kubernetes` still works. `Endpoints` shows the **new** Pod IP. The Service found the new Pod by itself, through its labels.

### Step 4: Frontend Service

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

### Step 5: IngressRoute, the way in from outside

1. First see the problem. Your Services work inside the cluster. Do they work from your laptop?

    ```bash
    kubectl get service todo-app-frontend
    ```

    Copy the `CLUSTER-IP` (for example `172.20.15.80`) and open `http://<CLUSTER-IP>` in your browser.

    ❌ **Expected result:** nothing loads. This IP exists only **inside** the cluster. Your laptop is outside.

    **So we need a way in from outside.** The cluster has **one** public address for everyone: `<TRAINING_HOST>`.
    A program in the cluster, **Traefik**, receives every request that comes there. It is already installed.
    Your **IngressRoute** tells Traefik: "requests to `/<your-namespace>` go to my Service `todo-app-frontend`".

    ```text
    http://<TRAINING_HOST>/anna/  ->  Service todo-app-frontend in namespace anna  ->  anna's frontend Pod
    http://<TRAINING_HOST>/max/   ->  Service todo-app-frontend in namespace max   ->  max's frontend Pod
    ```

    One more thing: the frontend doesn't know your namespace. It expects `/`, not `/anna/`.
    The `Middleware` at the bottom of the file cuts `/<your-namespace>` off the URL before the request reaches your app.

2. Open [`todo-app-ingress.yaml`](todo-app-ingress.yaml) and replace all placeholders:
    - `<YOUR_NAMESPACE>` (2 times): your namespace name, e.g. `max-mustermann`
    - the frontend **Service** name and **Service** port (not the container port!)

3. Apply it:

    ```bash
    kubectl apply -f todo-app-ingress.yaml
    kubectl get ingressroute,middleware
    ```

4. Open in your browser (the trainer tells you `<TRAINING_HOST>`):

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

## 🎁 Bonus

<details>
<summary>What else can an Ingress do? (for later, in real projects)</summary>

In this training we only use the path and `stripPrefix`.

| What | Example | Where |
|---|---|---|
| **Route by path** | `/anna` -> anna's app | `match: PathPrefix(...)` (we use this) |
| **Route by host name** | `shop.example.com` -> shop, `blog.example.com` -> blog | `match: Host(...)` |
| **Split one app by path** | `/api` -> backend Service, everything else -> frontend Service | two routes |
| **HTTPS** | The Ingress holds the certificate. The Pods stay plain HTTP | `tls:` |
| **Change the URL** | Remove `/anna` from the start | Middleware `stripPrefix` (we use this) |
| **Redirect** | `http://` -> `https://` | Middleware `redirectScheme` |
| **Login** | Ask for a user name and password before the app | Middleware `basicAuth` |
| **Limit traffic** | Max 100 requests per second | Middleware `rateLimit` |
| **Allow only some IPs** | Only the office network | Middleware `ipAllowList` |
| **Share traffic between versions** | 90% to v1, 10% to v2 (test a new version on a few users) | `weight:` on the Services |
| **Sticky sessions** | The same user always lands on the same Pod | `sticky:` on the Service |

<details>
<summary>📄 Examples (only to read, don't apply)</summary>

Route by host name, and split `/api` to the backend:

```yaml
routes:
  - kind: Rule
    match: Host(`todo.example.com`) && PathPrefix(`/api`)   # host AND path must match
    services:
      - name: todo-app-backend
        port: 80
  - kind: Rule
    match: Host(`todo.example.com`)                         # everything else on this host
    services:
      - name: todo-app-frontend
        port: 80
```

HTTPS (the certificate is stored in a Secret, module 4):

```yaml
spec:
  routes: [...]
  tls:
    secretName: todo-example-com-cert
```

90% of users to the old version, 10% to the new one:

```yaml
services:
  - name: todo-app-frontend-v1
    port: 80
    weight: 90
  - name: todo-app-frontend-v2
    port: 80
    weight: 10
```

Two Middlewares: redirect to HTTPS, and max 100 requests per second:

```yaml
apiVersion: traefik.io/v1alpha1
kind: Middleware
metadata:
  name: to-https
spec:
  redirectScheme:
    scheme: https
---
apiVersion: traefik.io/v1alpha1
kind: Middleware
metadata:
  name: max-100
spec:
  rateLimit:
    average: 100   # requests per second, on average
    burst: 50      # short peaks allowed above that
```

You use a Middleware by adding its name under `middlewares:` in the route, like `todo-app-strip-prefix` in this module.

</details>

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
