# Module 10: Advanced Ingress & networking

## 🎯 Goal

You learn 5 things that you need in almost every real project:

| # | The problem | What you learn |
|---|---|---|
| 1 | "How do Pods find each other? Can I reach a Service in another namespace?" | the **full DNS name** of a Service |
| 2 | "Every API request takes a detour through the frontend" | send `/api` **directly** to the backend |
| 3 | "I have one address, but several apps or websites" | route by **host name**, with a **login** in Traefik |
| 4 | "I want to add headers, or protect my app from too many requests, without changing the app" | Traefik **Middlewares**: headers, rate limit |
| 5 | "I have a new version and want to test it with only a few users first" | **split traffic** between two apps by weight |

## 📖 Concept

You start from module 9: the todo app installed with Helm. In your namespace you have:

```text
Deployments   todo-app-frontend, todo-app-backend
Services      todo-app-frontend, todo-app-backend
IngressRoute  todo-app                 /<your-namespace>  ->  frontend
Middleware    todo-app-strip-prefix    cuts /<your-namespace> off the URL
```

**This checks that the app from module 9 is there:**

```bash
helm list
kubectl get deployments,services,ingressroute,middleware
```

✅ **Expected result:** `todo-app` with `STATUS deployed`, and the objects above. Not there? Do module 9 first.

**How Traefik picks a route:** every request that arrives at `<TRAINING_HOST>` is compared with **all** IngressRoutes in the cluster.
If more than one rule matches, the **longest rule wins**:

```text
Request: http://<TRAINING_HOST>/john-smith/api/info

  PathPrefix(`/john-smith`)        matches   (from Helm)
  PathPrefix(`/john-smith/api`)    matches   longer -> this one wins
```

> 🪟 **Windows PowerShell:** write `curl.exe`, not `curl`. In PowerShell `curl` is a different command.

> `<TRAINING_HOST>` = the address from the trainer. `<YOUR_NAMESPACE>` = your namespace, for example `john-smith`.
> Not sure about your namespace? `kubectl config view --minify -o jsonpath='{..namespace}'` prints it.

## 🛠️ Steps

> `cd 10-advanced-ingress`

### Step 1: How Pods find each other (DNS)

**The problem:** the frontend calls the backend just by the name `todo-app-backend`. How does that work? And can you call a Service in **another** namespace?

**What you learn:** every Service has a **full name**. The short name only works inside your own namespace.

1. **This shows the full name of your backend Service**, asked from inside the frontend container:

    ```bash
    kubectl exec deploy/todo-app-frontend -- nslookup todo-app-backend
    ```

    ✅ **Expected result:** a line `Address 1: 172.20.x.x todo-app-backend.<YOUR_NAMESPACE>.svc.cluster.local`. (Ignore the line `can't resolve '(null)'`.)

    | Part | Meaning |
    |---|---|
    | `todo-app-backend` | the Service name |
    | `<YOUR_NAMESPACE>` | the namespace |
    | `svc.cluster.local` | "a Service in this cluster" |

2. **This shows why the short name works.** It prints the DNS settings of the container:

    ```bash
    kubectl exec deploy/todo-app-frontend -- cat /etc/resolv.conf
    ```

    ✅ **Expected result:** a line starting with `search <YOUR_NAMESPACE>.svc.cluster.local svc.cluster.local cluster.local`.
    When you write only `todo-app-backend`, the container tries these endings one by one. The first one gives `todo-app-backend.<YOUR_NAMESPACE>.svc.cluster.local`.

3. **This calls the backend of another participant**, from inside your frontend. Ask your neighbor for their namespace:

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -s http://todo-app-backend.<NEIGHBOR_NAMESPACE>.svc.cluster.local/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`. It works!

    > A namespace separates **names** and **rights**, but **not the network**. Every Pod can call every Service in the cluster.
    > To block that, Kubernetes has **NetworkPolicies** ("only the frontend may call the backend"). They are not turned on in our training cluster.

### Step 2: Send `/api` straight to the backend

**The problem:** right now every API call takes a detour:

```text
browser -> Traefik -> frontend (nginx) -> backend
```

The frontend's only job here is to pass `/api/...` on. That is an extra hop: slower, and if the frontend has a problem, the API is down too.

**The solution:** a second IngressRoute that sends `/<YOUR_NAMESPACE>/api/...` **directly** to the backend:

```text
browser -> Traefik -> backend
```

1. **This calls the API the old way and shows the headers of the answer.** Look for the `Server:` line:

    ```bash
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** a header `Server: nginx/1.16.1`. The answer went through the frontend's nginx.

2. Open [`api-route.yaml`](api-route.yaml) and replace every `<YOUR_NAMESPACE>` with your namespace.
   The important lines: `match: PathPrefix(`/<YOUR_NAMESPACE>/api`)` and `name: todo-app-backend` under `services:`.

3. **This creates the new route**, and lists all routes in your namespace:

    ```bash
    kubectl apply -f api-route.yaml
    kubectl get ingressroute
    ```

    ✅ **Expected result:** 2 IngressRoutes: `todo-app` (from Helm) and `todo-app-api` (new).

4. **This calls the API again**, to see which way it goes now:

    ```bash
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`, but **no** `Server: nginx` header anymore. Traefik sent it straight to the backend, because `/<YOUR_NAMESPACE>/api` is the longer rule.

    The app in the browser still works: its `/api` calls now also go straight to the backend.

### Step 3: Route by host name, with a login from Traefik

**The problem:** the training has **one** address for everyone, and until now we told the apps apart by the **path** (`/john-smith/`, `/max/`).
Real websites use **names** instead: `shop.example.com`, `blog.example.com`. All of them can point to the same Traefik.
And: you want a login in front of an app, but the app has no login of its own.

**The solution:** a route that looks at the **host name** (the name before the first `/` in the URL), plus a **login done by Traefik**.

1. Open [`host-route.yaml`](host-route.yaml) and replace `<YOUR_NAMESPACE>`. It has 3 parts:
    - an IngressRoute with `match: Host(`<YOUR_NAMESPACE>.training.local`)`: only requests for this name
    - a Middleware with `basicAuth`: "ask for user and password first"
    - a Secret with the user `trainee` and the password `traefik123`

2. **This creates the route, the login Middleware and the Secret:**

    ```bash
    kubectl apply -f host-route.yaml
    ```

3. The name `<YOUR_NAMESPACE>.training.local` doesn't exist in DNS, so your browser can't open it. But `curl` can send any host name to the training address.
   **This sends a request for that host name, without a password:**

    ```bash
    curl -i -H "Host: <YOUR_NAMESPACE>.training.local" http://<TRAINING_HOST>/
    ```

    ✅ **Expected result:** `401 Unauthorized`. Traefik asks for a login **before** the request reaches your app.

4. **This sends the same request, with user and password:**

    ```bash
    curl -s -u trainee:traefik123 -H "Host: <YOUR_NAMESPACE>.training.local" http://<TRAINING_HOST>/ | head -n 5
    ```

    ✅ **Expected result:** HTML starting with `<!doctype html>`. That's your frontend.

    > In real projects, a DNS record like `todo.example.com` points to the load balancer, and the browser sends the host name by itself.
    > Module 4 had a login **inside the app**. This login is in **Traefik**: it works for any app, even one without its own login.

### Step 4: Add a header to every answer

**The problem:** you want every answer to carry an extra header, for example security settings, or "which server answered". Changing the app for that means: new code, new image, new deployment.

**The solution:** a Traefik **Middleware**. It is a step **between** the browser and the app: it can change the request or the answer. The app doesn't know about it.

1. **This creates two Middlewares** from [`middlewares.yaml`](middlewares.yaml): `todo-app-headers` (adds a header) and `todo-app-ratelimit` (used in step 5).
   They do **nothing yet**: a Middleware only works when a route uses it.

    ```bash
    kubectl apply -f middlewares.yaml
    kubectl get middleware
    ```

    ✅ **Expected result:** `todo-app-headers` and `todo-app-ratelimit` in the list.

2. Open [`api-route-with-middlewares.yaml`](api-route-with-middlewares.yaml) and replace every `<YOUR_NAMESPACE>`. It is the **same** route as `api-route.yaml` (same name `todo-app-api`), plus **2 lines**:

    ```yaml
          middlewares:
            - name: todo-app-strip-prefix
            - name: todo-app-headers        # step 4: adds the header X-Served-By (middlewares.yaml)
            - name: todo-app-ratelimit      # step 5: max 2 requests per second (middlewares.yaml)
    ```

3. **This replaces the route from step 2** with the new version, which uses both Middlewares:

    ```bash
    kubectl apply -f api-route-with-middlewares.yaml
    ```

    ✅ **Expected result:** `ingressroute.traefik.io/todo-app-api configured` (changed, not new).

4. **This calls the API and shows the headers of the answer:**

    ```bash
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** a new header `X-Served-By: traefik-training`. Traefik changed the answer, not the app.

### Step 5: Protect the backend from too many requests

**The problem:** one user, a broken script or an attacker sends hundreds of requests per second. Your backend gets slow for **everybody**, or crashes.

**The solution:** a **rate limit** in Traefik: each client may send only a few requests per second. Everything above that is refused **before** it reaches your backend.
It is already on: the Middleware `todo-app-ratelimit` came with `api-route-with-middlewares.yaml` in step 4. The limit: 2 requests per second, short peaks up to 4.

1. **This sends 20 requests as fast as possible** and prints only the status code of each answer:

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 20); do curl -s -o /dev/null -w "%{http_code} " http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info; done; echo
    ```

    **Windows PowerShell**

    ```powershell
    1..20 | ForEach-Object { curl.exe -s -o NUL -w "%{http_code} " http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info }
    ```

    ✅ **Expected result:** a mix of `200` (OK) and `429` (= Too Many Requests). The `429` requests never reached your backend.

### Step 6: Test a new version with only a few users

**The problem:** you have a **new version** of your app. If you switch everybody to it and it has a bug, **all** users see the bug.

**The solution:** send only a **small part** of the users to the new version, for example 25%. If it works, give it more. If not, set it back to 0%. This is called a **canary**.
Here the "new version" is a tiny test app called `whoami`: it answers with its own name, so you can see who answered.

1. Open [`split.yaml`](split.yaml) and replace every `<YOUR_NAMESPACE>`. It has:
    - a Deployment and a Service `whoami`: the "new version"
    - an IngressRoute for `/<YOUR_NAMESPACE>/split` with **two** Services: `todo-app-frontend` with `weight: 3`, and `whoami` with `weight: 1`
    - 3 + 1 = 4, so 3 of 4 requests (75%) go to the todo app and 1 of 4 (25%) to whoami

2. **This creates whoami and the split route**, and shows the new Pod:

    ```bash
    kubectl apply -f split.yaml
    kubectl get pods
    ```

    ✅ **Expected result:** a `whoami-...` Pod, `Running`.

3. **This sends 8 requests to the split route** and prints the first line of each answer:

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 8); do curl -s http://<TRAINING_HOST>/<YOUR_NAMESPACE>/split/ | head -n 1; done
    ```

    **Windows PowerShell**

    ```powershell
    1..8 | ForEach-Object { curl.exe -s http://<TRAINING_HOST>/<YOUR_NAMESPACE>/split/ | Select-Object -First 1 }
    ```

    ✅ **Expected result:** mostly `<!doctype html>` (the todo app), about every 4th line `Hostname: whoami-...` (the new version).

4. Try it: in `split.yaml`, set both weights to `1` and apply again: now it's 50/50. Set whoami to `0`: nobody goes to the new version anymore.

### Step 7: See everything

**This lists all routes and Middlewares in your namespace:**

```bash
kubectl get ingressroute,middleware
```

✅ **Expected result:** 4 IngressRoutes (`todo-app`, `todo-app-api`, `todo-app-host`, `todo-app-split`) and 5 Middlewares.

| URL | Goes to | Extra | Step |
|---|---|---|---|
| `/<ns>/` | frontend | (from Helm) | |
| `/<ns>/api/...` | backend directly | header, rate limit | 2, 4, 5 |
| Host `<ns>.training.local` | frontend | login by Traefik | 3 |
| `/<ns>/split/` | 75% frontend, 25% whoami | | 6 |

## ❗ Common errors

| You see | Why | Fix |
|---|---|---|
| `404 page not found` | No route matches. Placeholder not replaced, or a typo in the namespace | `kubectl get ingressroute <name> -o yaml`, check `match` |
| Step 2: still `Server: nginx` | `api-route.yaml` not applied, or wrong namespace in `match` | Apply again, check `kubectl get ingressroute` |
| `404` or `500` after step 4 | The route uses a Middleware that doesn't exist yet | `kubectl get middleware`. Apply `middlewares.yaml` first |
| Step 3: `401` even with the password | Wrong user or password | User `trainee`, password `traefik123` |
| PowerShell: `Invoke-WebRequest: A parameter cannot be found` | You wrote `curl` | Write `curl.exe` |

## 🧹 Clean up (only at the very end)

**This deletes everything from this module, and then the app from module 9:**

```bash
kubectl delete -f split.yaml -f host-route.yaml -f middlewares.yaml -f api-route-with-middlewares.yaml
helm uninstall todo-app
```

## 🤔 Questions

1. What is the full DNS name of the Service `todo-app-frontend` in the namespace `max`?
2. Two IngressRoutes match the same request. Which one does Traefik use?
3. What is the difference between the login in module 4 and the login in step 3?
4. When would you use a 90/10 traffic split in a real project?

## 📚 Links

- [Traefik: IngressRoute](https://doc.traefik.io/traefik/routing/providers/kubernetes-crd/)
- [Traefik: Middlewares](https://doc.traefik.io/traefik/middlewares/overview/)
- [DNS for Services and Pods](https://kubernetes.io/docs/concepts/services-networking/dns-pod-service/)
- [NetworkPolicies](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

⬅️ Back to the [overview](../README.md)
