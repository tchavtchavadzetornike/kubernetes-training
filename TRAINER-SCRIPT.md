# Trainer script: slide by slide

**SAY** is what you tell the group. **DO** is what you do.
Slide numbers match `slides/kubernetes-training.pptx`.

---

## Before 12:00 on Thursday

- I recreate the cluster in the morning and give you the **new URL** and the **7 kubeconfig files**.
- Send each person their own `<name>.kubeconfig` **privately** in a Teams chat, never in the group chat.
- Open the deck, open a terminal with your own kubeconfig, and open the repo in your editor.
- Start the Teams meeting and share your screen.

---

# DAY 1 · Thursday

### Slide 1: Title (12:00)
**SAY:** "Welcome! Two afternoons, fully hands-on. We take a small Todo app from one Pod to a full app with a database, a login and health checks. Everyone has their own space on a real AWS cluster."
**DO:** Wait until everyone has joined.

### Slide 2: Why Kubernetes
**SAY:** "The main idea: you tell Kubernetes *what* should run. It starts it, and if something crashes, it starts it again. You don't fix things by hand."

### Slide 3: Agenda
**SAY:** "Today: basics, then modules 0 to 4. Every module is short theory, then you do it yourself with the README."

### Slide 4: Two days
**SAY:** "By tonight the app runs in your browser with a login. Tomorrow it keeps its data and Kubernetes checks its health."

### Slide 5: Today's times
**SAY:** "One 45-minute break at about 15:10, plus short breaks."
**DO:** Round of introductions (about 10 min): name, team, Kubernetes experience, what they want to learn. Note the beginners.

### Slide 6: "You say what you want"
**SAY:** "This is the most important slide of the day. You write the *wanted* state in YAML. Kubernetes keeps comparing it with what is really running and fixes every difference."

### Slide 7: What happens on kubectl apply
**SAY:** Walk 1→6: "You write YAML, apply sends it to the API server, it's stored in etcd, the scheduler picks a node, kubelet starts the containers, and controllers keep checking. That's why a deleted Pod comes back."

### Slide 8: The parts of a cluster
**SAY:** "Left: you, with kubectl. Middle: the control plane, the brain, which decides. Right: worker nodes, which run your containers. On EKS, AWS runs the brain for us. We only have the nodes."

### Slide 9: Who does what
**SAY:** Read each row with one sentence. Stress two of them: "**API server** is the only front door. **kubelet** is the worker on every node."

### Slide 10: Our cluster on AWS
**SAY:** "Frankfurt, 2 machines, no public IP. kubectl goes to the EKS API with your token. Your browser goes through the AWS load balancer to Traefik, then to your app."

### Slide 11: Resources
**SAY:** "4 CPU and 16 GB for all of us. You each get a share of 3 CPU and 5 GB. Every container reserves a little. Above 1 GB memory it gets killed: OOMKilled. If no node has room, the Pod stays Pending."

### Slide 12: Already running
**SAY:** "Before we start, some helpers already run: network, DNS, the disk driver and Traefik. You can't see or change them, and that's on purpose."

### Slide 13: Four parts of YAML
**SAY:** "Every object has apiVersion, kind, metadata and spec. Read one, and you can read all. Most errors come from wrong spaces: use 2 spaces, never tabs."

### Slide 14: The Todo app
**SAY:** "Three parts: the frontend web page, the Java backend and PostgreSQL. Today: frontend and backend. Tomorrow: the database."

### Slide 15: From one Pod to the full app
**SAY:** "Each module adds one piece. 1 to 4 today."

### Slide 16: Your playground
**SAY:** "Your namespace is your name. You can't break anything for others. The app URL is `http://<host>/<your-namespace>/`, and you need the slash at the end."
**DO:** Paste the real URL host in the group chat.

### Slide 17: How each module works
**SAY:** "Every README looks the same: goal, concept, steps, hint, checkpoint. Try first, then open the hint. cheatsheet.md and troubleshooting.md help too."

---

## Module 0 · Setup (13:00)

### Slide 18: Get connected
**SAY:** "kubectl talks to the cluster. Your kubeconfig says which cluster and who you are."

### Slide 19: Get connected (steps)
**DO:** Check that everyone got their kubeconfig. Let them do steps 1–4.
**DO:** Ask everyone to write "done" in the chat when `kubectl get pods` says `No resources found in <name> namespace.`
**If stuck:** On Windows PowerShell, use `$env:KUBECONFIG="C:\...\name.kubeconfig"`. Wrong file or path? Check `kubectl config view --minify`.

### Slide 20: Six commands
**SAY:** Read the table. "If something breaks: `describe`, look at Events at the bottom. That's 80% of debugging."

---

## Module 1 · Pods (13:20)

### Slide 21: The smallest thing
**SAY:** "A Pod is one or more containers on one machine, with one IP."

### Slide 22: What a Pod is
**SAY:** "One node, one IP, one life. The containers talk via localhost. A deleted Pod is gone. That's why tomorrow nobody creates Pods directly."

### Slide 23: When a Pod isn't Running
**SAY:** "Remember the order: status, then describe, then logs. You'll see ImagePullBackOff in a minute, on purpose."

### Slide 24: Your turn
**DO:** "cd 01-pods, 35 minutes. Go." If someone is stuck, ask them to share their screen.
**Watch for:** `curl` gives exit 7 → Java isn't started yet. Wait 30–60 s and try again.
**Check:** Ask "Who has 2/2 Running and sees 'We <3 Kubernetes'?"

**14:10: short break, 10 min**

---

## Module 2 · Deployments (14:20)

### Slide 25: Say it once
**SAY:** "A Deployment watches its Pods. A Pod is gone? It makes a new one."

### Slide 26: Who owns which Pod
**SAY:** "Deployment → ReplicaSet → Pods. The labels in the template must match the selector."

### Slide 27: Labels connect everything
**SAY:** Point at selector and template labels. "If they're different, you get an error. The selector can't be changed later: delete and apply again."
**DO (optional, 2 min demo):** Delete a Pod live and show `kubectl get pods -w`.

### Slide 28: Your turn
**DO:** "cd 02-deployments, 35 minutes."
**Check:** "Two Deployments, frontend 1/1, backend 1/1. **Leave them running.**"

**15:10: long break, 45 min.** Say: "Back at 15:55."

---

## Module 3 · Networking (15:55)

### Slide 29: Pods come and go
**SAY:** "Every new Pod gets a new IP. A Service is a fixed name in front of them."

### Slide 30: Browser to backend
**SAY:** Follow the arrows: "Browser → Traefik (IngressRoute) → frontend Service → frontend Pod → backend Service → backend Pod."

### Slide 31: Two ports
**SAY:** "port is what others call. targetPort is the container's port. `Endpoints: <none>` means the labels don't match. That's the most common mistake."

### Slide 32: Your turn
**DO:** "cd 03-networking, 60 minutes."
**Watch for:** 404 means the path or namespace in the IngressRoute is wrong, or the `/` at the end is missing. Plan B: `kubectl port-forward`.
**Check:** "Everybody open your app and add a todo. **Leave it running.**"

**17:15: short break, 10 min**

---

## Module 4 · Configuration (17:25)

### Slide 33: Same image everywhere
**SAY:** "The image stays the same. Only settings change: env vars for settings, Secrets for passwords."

### Slide 34: Three ways
**SAY:** "env value, ConfigMap, Secret. And always put quotes around "on", "true" and numbers."

### Slide 35: Three things about Secrets
**SAY:** "base64 is NOT encryption. RBAC protects Secrets. And env is read only at start, so after a change you need a rollout restart."

### Slide 36: Secret as env
**SAY:** "The Pod only points to the Secret. Use `echo -n` so there's no newline. If the browser remembers the old login, use a private window."

### Slide 37: Your turn
**DO:** "cd 04-configuration, 45 minutes."
**Check:** Ask "Why is step 5 needed?" Answer: env is read only at start.

---

## Wrap-up day 1 (18:30)

### Slide 38: What you built
**SAY:** Read the 5 objects. Ask: "Which one was hardest?"

### Slide 39: Tomorrow
**SAY:** "Tomorrow: a database with a disk, StatefulSets, health checks and jobs."

### Slide 40: Leave your app running
**SAY:** "Don't delete anything. We continue from here tomorrow at 12:00. Questions?"
**DO:** Questions until 19:00.

---

# DAY 2 · Friday

### Before 12:00 on Friday
- The cluster stays up overnight, so the URL and kubeconfigs are the same as Thursday.

### Slide 41: Title (12:00)
**SAY:** "Welcome back. Today the app keeps its data, and Kubernetes checks its health."

### Slide 42: Where we stopped
**SAY:** Ask the 4 questions to the group and wait for answers before you show them. It's a good warm-up.

### Slide 43: Agenda · Slide 44: Times
**SAY:** "Modules 5 to 8. Long break at 14:45."

### Slide 45: Is your app still running?
**DO:** Everyone opens their URL and types "ok" in the chat.
**If broken:** Apply the Services and IngressRoute from 03-networking again.

---

## Module 5 · Persistence (12:20)

### Slide 46: Containers forget
**SAY:** "A new container starts with empty files. Data you want to keep goes on a disk."

### Slide 47: Where the data lives
**SAY:** "PVC means 'I need a disk of 1 GB'. AWS creates a real disk: the PV. The Pod mounts it into a folder."

### Slide 48: What survives what
**SAY:** "We'll go step by step. First memory: lost. Then Postgres without a disk: lost when the DB restarts. Then with a disk: kept."
**Important:** "Without a disk the new database is empty, even the tables are gone, so you'll see a 500 error. Restart the backend."

### Slide 49: Mounting the PVC
**SAY:** "volumeMounts in the container, volumes in the Pod. The names must match. subPath because a new disk has a lost+found folder. A Pending PVC is normal until a Pod uses it."

### Slide 50: Your turn
**DO:** "cd 05-persistence, 55 minutes."
**Watch for:** A 500 error after a DB restart without a PVC is expected. The README explains it. With the PVC the backend reconnects by itself.

**13:35: short break, 10 min**

---

## Module 6 · StatefulSets (13:45)

### Slide 51: Fixed name, own disk
**SAY:** "Deployment Pods are all the same. StatefulSet Pods have fixed names: -0, -1, and each has its own disk."

### Slide 52: Deployment or StatefulSet
**SAY:** "Frontend and backend: Deployment. Databases: StatefulSet. PVCs stay when you delete, so your data is safe."

### Slide 53: volumeClaimTemplates
**SAY:** "No separate PVC file. Kubernetes makes one per Pod. And replicas: 2 does NOT mean replication. It's two separate, empty databases."

### Slide 54: Your turn
**DO:** "cd 06-statefulsets, 45 minutes."
**Watch for:** The new StatefulSet has a new empty disk, so the old todos from module 5 are gone. That's expected.

**14:45: long break, 45 min.** Say: "Back at 15:30."

---

## Module 7 · Probes (15:30)

### Slide 55: Running doesn't mean working
**SAY:** "A container can run and still not work. Probes are health checks."

### Slide 56: Three questions
**SAY:** "Startup: has it started? Readiness: can it get traffic? If not, no traffic, no restart. Liveness: is it stuck? If yes, restart."

### Slide 57: Liveness checks only itself
**SAY:** "Never put the database in liveness. DB down → all backends restart, again and again. Readiness may check the DB."

### Slide 58: Backend probes
**SAY:** "Java starts slowly, so the startupProbe gives it up to 150 seconds. In the exercise you break it on purpose with port 9999."

### Slide 59: Your turn
**DO:** "cd 07-probes, 55 minutes."
**Check:** "Did you see READY 0/1 *and* RESTARTS going up?"

**16:45: short break, 10 min**

---

## Module 8 · Jobs & CronJobs (16:55)

### Slide 60: Run, then stop
**SAY:** "Backups, reports, cleanups. A Job runs once, and a CronJob runs on a schedule."

### Slide 61: Schedule
**SAY:** Read 2–3 schedule examples. "Forbid means: if the last run isn't done, skip."

### Slide 62: Your turn
**DO:** "cd 08-jobs, 40 minutes."
**Watch for:** `hello-now` may already be gone (ttl), and that's fine.

---

## Wrap-up (17:50)

### Slide 63: You made it
**SAY:** "From one broken Pod to a full app. Well done."

### Slide 64: What you built
**SAY:** "You wrote or finished the YAML for every box here."

### Slide 65: Where to go next
**SAY:** "Helm to package it, autoscaling for load, GitOps so Git controls the cluster."

### Slide 66: Clean up
**DO:** Everyone runs the cleanup from 08-jobs README, deletes the PVCs, then checks `kubectl get all,pvc` → empty.

### Slide 67: Thank you
**SAY:** "What was good? Too fast? Missing? The repo stays online."
**DO:** Collect feedback, questions until 19:00.

### Slide 68: Closing
**DO:** Stop sharing. After the meeting, tell me to **destroy the cluster**.
