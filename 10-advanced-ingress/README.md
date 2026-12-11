# Module 10: Advanced Ingress & networking

## 🎯 Goal

- Understand the **full DNS name** of a Service, and reach a Service in **another namespace**
- Route by **path** and by **host name**
- Use Traefik **Middlewares**: extra headers, a login, a rate limit
- **Split traffic** between two apps by weight

## 📖 Concept

You start from module 9: the todo app installed with Helm (`todo-app-frontend`, `todo-app-backend`, IngressRoute `todo-app`).

**How Traefik picks a route:** every request is compared with all IngressRoutes in the cluster.
If more than one rule matches, the **longest rule wins**.

```text
Request: http://<TRAINING_HOST>/john-smith/api/info

  PathPrefix(`/john-smith`)        matches   (from Helm)
  PathPrefix(`/john-smith/api`)    matches   longer -> this one wins
```

**What you build in this module:**

| URL | Goes to | Extra | Step |
|---|---|---|---|
| `/<ns>/` | frontend | (from Helm) | |
| `/<ns>/api/...` | backend **directly** | headers, rate limit | 2, 4, 5 |
| Host `<ns>.training.local` | frontend | login by Traefik | 3 |
| `/<ns>/split/` | 75% frontend, 25% whoami | | 6 |

> 🪟 **Windows PowerShell:** write `curl.exe`, not `curl`. In PowerShell `curl` is a different command.

> `<TRAINING_HOST>` = the address from the trainer. `<YOUR_NAMESPACE>` = your namespace, for example `john-smith`.
> Not sure about your namespace? `kubectl config view --minify -o jsonpath='{..namespace}'` prints it.

## 🛠️ Steps

> `cd 10-advanced-ingress`

### Step 1: DNS names and other namespaces

1. Look at the **full name** of your backend Service:

    ```bash
    kubectl exec deploy/todo-app-frontend -- nslookup todo-app-backend
    ```

    ✅ **Expected result:** a line `Address 1: 172.20.x.x todo-app-backend.<YOUR_NAMESPACE>.svc.cluster.local`. (Ignore the line `can't resolve '(null)'`.)

    | Part | Meaning |
    |---|---|
    | `todo-app-backend` | the Service name |
    | `<YOUR_NAMESPACE>` | the namespace |
    | `svc.cluster.local` | "a Service in this cluster" |

2. Why does the short name `todo-app-backend` work? Look at the DNS settings of the container:

    ```bash
    kubectl exec deploy/todo-app-frontend -- cat /etc/resolv.conf
    ```

    ✅ **Expected result:** a line starting with `search <YOUR_NAMESPACE>.svc.cluster.local svc.cluster.local cluster.local`.
    A short name is tried with these endings, so `todo-app-backend` becomes `todo-app-backend.<YOUR_NAMESPACE>.svc.cluster.local`.

3. Call the backend of **another participant**. Ask your neighbor for their namespace:

    ```bash
    kubectl exec deploy/todo-app-frontend -- curl -s http://todo-app-backend.<NEIGHBOR_NAMESPACE>.svc.cluster.local/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`. It works!

    > A namespace separates **names** and **rights**, but **not the network**. Every Pod can call every Service in the cluster.
    > To block that, Kubernetes has **NetworkPolicies** ("only the frontend may call the backend"). They are not turned on in our training cluster.

### Step 2: `/api` straight to the backend

Right now `/api/...` goes: Traefik → frontend (nginx) → backend. Let's skip the frontend.

1. Call the API **through the frontend** and look at the headers:

    ```bash
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** a header `Server: nginx/1.16.1`. The answer went through the frontend's nginx.

2. Open [`api-route.yaml`](api-route.yaml), replace every `<YOUR_NAMESPACE>`, and apply it:

    ```bash
    kubectl apply -f api-route.yaml
    kubectl get ingressroute
    ```

3. Call it again:

    ```bash
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** `We <3 Kubernetes`, but **no** `Server: nginx` header anymore. Traefik sent it straight to the backend, because `/<YOUR_NAMESPACE>/api` is the longer rule.

    The app in the browser still works: its `/api` calls now also go straight to the backend.

### Step 3: Route by host name, with a login from Traefik

So far every route used the **path**. A route can also use the **host name**: the name in the URL before the first `/`.

1. Open [`host-route.yaml`](host-route.yaml), replace `<YOUR_NAMESPACE>`, and apply it:

    ```bash
    kubectl apply -f host-route.yaml
    ```

2. The name `<YOUR_NAMESPACE>.training.local` doesn't exist in DNS, so your browser can't open it. But `curl` can **send** that host name to the training address:

    ```bash
    curl -i -H "Host: <YOUR_NAMESPACE>.training.local" http://<TRAINING_HOST>/
    ```

    ✅ **Expected result:** `401 Unauthorized`. Traefik asks for a login **before** the request reaches your app.

3. Now with user and password (from the Secret in `host-route.yaml`):

    ```bash
    curl -s -u trainee:traefik123 -H "Host: <YOUR_NAMESPACE>.training.local" http://<TRAINING_HOST>/ | head -n 5
    ```

    ✅ **Expected result:** HTML starting with `<!doctype html>`. That's your frontend.

    > In real projects, a DNS record like `todo.example.com` points to the load balancer, and the browser sends the host name by itself.
    > Module 4 had a login **inside the app**. This login is in **Traefik**: it works for any app, even one without its own login.

### Step 4: Add a header to every answer

1. Create the two Middlewares from [`middlewares.yaml`](middlewares.yaml). They do nothing yet:

    ```bash
    kubectl apply -f middlewares.yaml
    kubectl get middleware
    ```

2. Open [`api-route-with-middlewares.yaml`](api-route-with-middlewares.yaml), replace every `<YOUR_NAMESPACE>`, and read it. It is the same route as `api-route.yaml`, plus **2 lines**:

    ```yaml
          middlewares:
            - name: todo-app-strip-prefix
            - name: todo-app-headers        # step 4: adds the header X-Served-By (middlewares.yaml)
            - name: todo-app-ratelimit      # step 5: max 2 requests per second (middlewares.yaml)
    ```

3. Apply it and check:

    ```bash
    kubectl apply -f api-route-with-middlewares.yaml
    curl -i http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info
    ```

    ✅ **Expected result:** a new header `X-Served-By: traefik-training`. Traefik changed the answer, not the app.

### Step 5: Rate limit

The rate limit is already on: it came with `api-route-with-middlewares.yaml` in step 4.

1. Send 20 requests very fast:

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 20); do curl -s -o /dev/null -w "%{http_code} " http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info; done; echo
    ```

    **Windows PowerShell**

    ```powershell
    1..20 | ForEach-Object { curl.exe -s -o NUL -w "%{http_code} " http://<TRAINING_HOST>/<YOUR_NAMESPACE>/api/info }
    ```

    ✅ **Expected result:** a mix of `200` and `429` (= Too Many Requests). Traefik protects your backend from too many requests.

    > The limit in `middlewares.yaml`: 2 requests per second, short peaks up to 4.

### Step 6: Split traffic between two apps

You have a new version of an app and want to test it with only a few users first. This is called a **canary**. Here the "new version" is a tiny app called `whoami`.

1. Open [`split.yaml`](split.yaml), replace every `<YOUR_NAMESPACE>`, and apply it:

    ```bash
    kubectl apply -f split.yaml
    kubectl get pods
    ```

2. Look at the route in `split.yaml`. It has **two** Services, with `weight: 3` and `weight: 1`.

3. Call it 8 times and look at the first line of each answer:

    **macOS / Linux / Git Bash**

    ```bash
    for i in $(seq 1 8); do curl -s http://<TRAINING_HOST>/<YOUR_NAMESPACE>/split/ | head -n 1; done
    ```

    **Windows PowerShell**

    ```powershell
    1..8 | ForEach-Object { curl.exe -s http://<TRAINING_HOST>/<YOUR_NAMESPACE>/split/ | Select-Object -First 1 }
    ```

    ✅ **Expected result:** mostly `<!doctype html>` (the todo app), about every 4th line `Hostname: whoami-...` (whoami).

    > Change the weights to `1` and `1` and apply: now it's 50/50. Set whoami to `0`: no traffic to it.

### Step 7: See everything

```bash
kubectl get ingressroute,middleware
```

✅ **Expected result:** 4 IngressRoutes (`todo-app`, `todo-app-api`, `todo-app-host`, `todo-app-split`) and 5 Middlewares.

## ❗ Common errors

| You see | Why | Fix |
|---|---|---|
| `404 page not found` | No route matches. Placeholder not replaced, or a typo in the namespace | `kubectl get ingressroute <name> -o yaml`, check `match` |
| Step 2: still `Server: nginx` | `api-route.yaml` not applied, or wrong namespace in `match` | Apply again, check `kubectl get ingressroute` |
| `404` or `500` after adding a Middleware to a route | The route uses a Middleware that doesn't exist | `kubectl get middleware`. Step 4: apply `middlewares.yaml` first |
| Step 3: `401` even with the password | Wrong user or password | User `trainee`, password `traefik123` |
| PowerShell: `Invoke-WebRequest: A parameter cannot be found` | You wrote `curl` | Write `curl.exe` |

## 🧹 Clean up (only at the very end)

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
