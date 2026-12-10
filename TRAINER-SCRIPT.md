# Trainer script: slide by slide

Lines in quotes are what you can say. → means do this.
Slide numbers match `slides/kubernetes-training.pptx`.

---

## Before 12:00 on Thursday

- I recreate the cluster in the morning and give you the new URL and the 7 kubeconfig files.
- Send everyone their own kubeconfig in a private chat, not the group chat.
- Open the deck, a terminal and the repo. Share your screen.

---

# DAY 1 · Thursday

### Slide 1: Title (12:00)
"Hello everyone, welcome. For the next two days we will build an app on Kubernetes, step by step. We start with one Pod. At the end we have a full app with a database, a login and health checks. Everyone has their own namespace on a real AWS cluster."
→ Wait a minute until everyone has joined.

### Slide 2: Why Kubernetes
"Why Kubernetes? You tell it what should run. Kubernetes starts it and keeps it running. If a container crashes, Kubernetes starts it again."

### Slide 3: Agenda
"Today we do the basics and modules 0 to 4. Each module: I explain a little, then you do the exercise yourself."

### Slide 4: Two days
"At the end of today, the app runs in your browser with a login. Tomorrow we add a database and health checks."

### Slide 5: Today's times
"We have one long break at about 15:10 and some short breaks."
→ Introduction round: name, team, Kubernetes experience, what they want to learn. Note who is new to Kubernetes.

### Slide 6: "You say what you want"
"This is the most important idea. You write in YAML what you want. Kubernetes checks all the time what is really running. If something is different, it fixes it."

### Slide 7: What happens on kubectl apply
"What happens when you run kubectl apply? The YAML goes to the API server and is saved in etcd. The scheduler picks a node. The kubelet on that node starts the containers. The controllers keep checking. This is why a deleted Pod comes back."

### Slide 8: The parts of a cluster
"A cluster has two parts. The control plane decides. The worker nodes run your containers. On EKS, AWS runs the control plane for us. We only use the nodes."

### Slide 9: Who does what
"Here is what each part does."
→ One sentence per row.
"The two most important: the API server is the only way into the cluster. The kubelet runs on every node and starts the containers."

### Slide 10: Our cluster on AWS
"Our cluster runs in Frankfurt on two machines. Your kubectl talks to the EKS API with your token. Your browser goes through an AWS load balancer to Traefik, and then to your app."

### Slide 11: Resources
"The cluster has 4 CPUs and 16 GB memory in total. Each of you can use up to 3 CPUs and 5 GB. A container that uses more than 1 GB memory is stopped. You will see OOMKilled. If there is no space on any node, the Pod stays Pending."

### Slide 12: Already running
"Some things already run on the cluster: networking, DNS, the disk driver and Traefik. You can't see or change them."

### Slide 13: Four parts of YAML
"Every YAML file has four parts: apiVersion, kind, metadata and spec. If you can read one, you can read all of them. Most errors come from wrong spaces. Use two spaces, never tabs."

### Slide 14: The Todo app
"This is our app. The frontend is a web page. The backend is a Java API. PostgreSQL stores the data. Today we use the frontend and backend. The database comes tomorrow."

### Slide 15: From one Pod to the full app
"Each module adds one part. Today we do 1 to 4."

### Slide 16: Your playground
"Your namespace has your name. You can't break anything for others, so feel free to try things. Your app is at this URL. Don't forget the slash at the end."
→ Paste the real URL in the chat.

### Slide 17: How each module works
"Every README has the same structure. Try it yourself first. Open the hint only if you are stuck. You also have a cheatsheet and a troubleshooting page."

---

## Module 0 · Setup (13:00)

### Slide 18: Get connected
"First we connect to the cluster. kubectl is the tool. Your kubeconfig file says which cluster and who you are."

### Slide 19: Get connected (steps)
"Please do these four steps. Write 'done' in the chat when kubectl get pods shows: No resources found."
→ Windows: $env:KUBECONFIG="C:\...\name.kubeconfig"
→ Error? Usually a wrong path. kubectl config view --minify shows which file is used.

### Slide 20: What's in your kubeconfig
"This is your kubeconfig file, as you see it with cat. The token is hidden here. It has three parts."
"Part 1, clusters: which cluster. server is the address of our cluster on AWS. The certificate proves it is really our cluster, like HTTPS in the browser."
"Part 2, users: who you are. The token is like your password. Never share it, never put it in Git."
"Part 3, contexts: puts it together: this cluster, this user, this namespace. Your namespace is your name, so you don't need -n in every command."
"current-context says which context kubectl uses now. You have only one."
→ In your real file the names have quotes, like "apiVersion". That's the same thing.

### Slide 21: Six commands
"You need these six commands today. If something doesn't work, run describe and look at the Events at the bottom. This finds most problems."

---

## Module 1 · Pods (13:20)

### Slide 22: The smallest thing
"A Pod is the smallest thing Kubernetes runs. It is one or more containers on one machine."

### Slide 23: What a Pod is
"The containers in a Pod share one machine and one IP. They talk to each other over localhost. If you delete a Pod, it is gone. That's why in real projects you don't create Pods yourself."

### Slide 24: Your first YAML, line by line
"Before you start, let's read the YAML together, line by line."
"apiVersion v1 is the core API. Pods, Services and Secrets use v1. A Deployment uses apps/v1. You can't choose it, each kind has its own. kubectl explain pod shows it."
"kind is the type of object. kubectl api-resources shows all kinds."
"The name is your choice. You use it in commands like kubectl logs todo-app. Labels are tags. Today they are only for filtering. From module 2 they are very important."
"spec is what should run. containers is a list, each dash is one container. image is user, repository and tag. The tag is the version. If the tag doesn't exist, you get ImagePullBackOff."
→ Open todo-app-pod.yaml on screen. Every line has a comment with more details.

### Slide 25: When a Pod isn't Running
"If a Pod doesn't work, check in this order: status, then describe, then logs. In the exercise you will see ImagePullBackOff. The error is there on purpose."

### Slide 26: How to read kubectl describe
"kubectl describe gives you a long output. Don't read all of it. Start at the bottom, with Events. They are sorted oldest first. A line with Warning is the error."
"Then look at each container: State and Reason tell you if it runs, and why not. Restart Count above 0 means it crashed before. If Image ID is empty, the image download failed."
"Requests and Limits: you didn't write them. The cluster added them for you."
"Every line is explained in the README of module 1, under step 3."
→ Optional: run kubectl describe pod todo-app on your screen and show these parts.

### Slide 27: Your turn
"Now it's your turn. Go to 01-pods and follow the README. You have about 35 minutes."
→ If someone is stuck, ask them to share their screen.
→ curl gives exit 7? Java is still starting. Wait one minute.
"Who has 2/2 Running and sees 'We <3 Kubernetes'?"
14:10: short break, 10 min

---

## Module 2 · Deployments (14:20)

### Slide 28: Say it once
"A deleted Pod is gone. A Deployment solves this. It watches its Pods and creates a new one when one is missing."

### Slide 29: Who owns which Pod
"The Deployment creates a ReplicaSet. The ReplicaSet creates the Pods. They find each other by labels."

### Slide 30: Labels connect everything
"These two label blocks must be the same, or you get an error. You can't change the selector later. To change it, delete and apply again."
→ Optional: delete a Pod and run kubectl get pods -w. Show that a new Pod starts.

### Slide 31: Your turn
"Go to 02-deployments. You have about 35 minutes. When you are done, leave everything running. We need it later."
15:10: long break, 45 min. "We continue at 15:55."

---

## Module 3 · Networking (15:55)

### Slide 32: Pods come and go
"Every new Pod gets a new IP. So we can't use Pod IPs. A Service gives your Pods one name that does not change."

### Slide 33: Browser to backend
"This is the way from your browser to the backend: browser, Traefik, frontend Service, frontend Pod, backend Service, backend Pod. We build this now."

### Slide 34: Pod IPs change
"Before we build anything, let's see the problem. Right now the frontend finds the backend through hostAliases. That is an IP written by hand: 127.0.0.1, the frontend Pod itself. Since module 2 the backend is in its own Pod, so this doesn't work."
→ Show it live: kubectl get pods -o wide. Point at the IP column.
→ Call the backend by name from the frontend: error. Call it by the backend Pod IP: works.
→ Delete the backend Pod. Show the new IP. Call the old IP: error.
"A Pod IP lives only as long as the Pod. Delete, crash, update: new Pod, new IP. We need a name that stays. That is a Service."

### Slide 35: With a Service, the name stays
"Same test, now with a Service. We delete the backend Pod again. The name todo-app-backend still works. In describe you see Endpoints: that is the IP of the new Pod. The Service finds the Pods by their labels and updates itself."

### Slide 36: Your laptop can't reach a Service
"The Service has an IP too, the CLUSTER-IP. Try to open it in your browser: nothing. This IP exists only inside the cluster."
"So we need a way in from outside. The cluster has one public address for all of you. Traefik is already installed and receives everything that comes there. Your IngressRoute tells it: my namespace path goes to my Service."
"The app doesn't know your namespace. The stripPrefix part cuts it off the URL."

### Slide 37: Two ports
"port is the port others call. targetPort is the port of the container. If you see 'Endpoints: none', the labels don't match. This is the most common mistake."

### Slide 38: Your turn
"Go to 03-networking. You have about one hour. At the end you open the app in your browser."
"Start with step 2: see with your own eyes that Pod IPs change. Then build the Services and the IngressRoute."
→ 404? Check the namespace and path in the IngressRoute, and the slash at the end of the URL.
→ Still stuck? Use port-forward.
"Please open your app and add a todo. Leave it running."
17:15: short break, 10 min

---

## Module 4 · Configuration (17:25)

### Slide 39: Same image everywhere
"We use the same image everywhere. Only the settings change. Normal settings go in environment variables. Passwords go in Secrets."

### Slide 40: Three ways
"There are three ways. Choose by: is it secret or not? Always put quotes around values like "on" and "true". Without quotes, YAML reads them wrong."

### Slide 41: Environment variable
"An environment variable is a name and a value. You set it in the Deployment. The container reads it once, when it starts."
"Kubernetes doesn't decide the names. The app does. Our frontend reads TODO_APP_AUTH. If it is on, the app asks for a login."
→ Optional: run kubectl exec deploy/todo-app-frontend -- env and show the list.

### Slide 42: Three things about Secrets
"Three things about Secrets. First: base64 is not encryption. Anyone can decode it. Second: access rights protect the Secret. Third: environment variables are read only at start. If you change the Secret, restart the Pod."

### Slide 43: Secret as env
"The Pod only points to the Secret. The password is not in the Deployment. Use echo -n so you don't add a newline. If the browser remembers the old login, use a private window."

### Slide 44: When the app sees a change
"If you change env in the Deployment, Kubernetes starts new Pods for you. You only apply."
"If you change the Secret, nothing happens. The Pods keep the old value. You must restart them with rollout restart."

### Slide 45: Common errors
"These are the errors you will most likely see in this module. CreateContainerConfigError means the Secret or the key name is wrong. Look at kubectl describe pod, at the Events."
"The same table is in the README of module 4."

### Slide 46: Your turn
"Go to 04-configuration. You have about 45 minutes."
"Why do we need step 5?" → Because environment variables are read only at start.

---

## Wrap-up day 1 (18:30)

### Slide 47: What you built
"Today you used five objects, and the app runs in your browser. What was the hardest part?"

### Slide 48: Tomorrow
"Tomorrow we add a database with a disk, StatefulSets, health checks and jobs."

### Slide 49: Leave your app running
"Please don't delete anything. We continue from here tomorrow at 12:00. Any questions?"

---

# DAY 2 · Friday

### Before 12:00 on Friday
- The cluster stays on overnight, so the URL and kubeconfigs are the same.

### Slide 50: Title (12:00)
"Good morning, welcome back. Today the app keeps its data, and Kubernetes checks if the app is healthy."

### Slide 51: Where we stopped
"A short recap. I ask, you answer."
→ Ask the 4 questions before you show the answers.

### Slide 52: Agenda · Slide 53: Times
"Today we do modules 5 to 8. The long break is at 14:45."

### Slide 54: Is your app still running?
"Please open your app and write 'ok' in the chat."
→ Not working? Apply the Services and IngressRoute from 03-networking again.

---

## Module 5 · Persistence (12:20)

### Slide 55: Containers forget
"When a container is replaced, its files are gone. If you want to keep data, you need a disk."

### Slide 56: Where the data lives
"With a PVC you ask for a disk, for example 1 GB. AWS creates the disk. The Pod uses it as a folder."

### Slide 57: What survives what
"We go step by step. First, the todos are in memory. A restart deletes them. Then PostgreSQL without a disk. A database restart deletes them. Then PostgreSQL with a disk. Now the todos stay."
"Important: without a disk, the new database is empty. Even the tables are gone, so you get a 500 error. This is expected. Restart the backend to fix it."

### Slide 58: Mounting the PVC
"volumeMounts is in the container. volumes is in the Pod. The names must be the same. We use subPath because a new disk has a lost+found folder, and PostgreSQL needs an empty folder. A PVC in Pending is normal until a Pod uses it."

### Slide 59: Your turn
"Go to 05-persistence. You have about 55 minutes."
→ A 500 error after a database restart without a disk is expected. The README explains it.
13:35: short break, 10 min

---

## Module 6 · StatefulSets (13:45)

### Slide 60: Fixed name, own disk
"In a Deployment all Pods are the same. In a StatefulSet each Pod has a fixed name, like -0 and -1, and its own disk."

### Slide 61: Deployment or StatefulSet
"Use a Deployment for frontend and backend. Use a StatefulSet for databases. When you delete a StatefulSet, the disks stay. Your data is safe."

### Slide 62: volumeClaimTemplates
"You don't need a PVC file. Kubernetes creates one PVC per Pod. Important: 2 replicas does not mean the data is copied. It is two separate databases."

### Slide 63: Your turn
"Go to 06-statefulsets. You have about 45 minutes."
→ The todos from module 5 are gone because this is a new disk. This is expected.
14:45: long break, 45 min. "We continue at 15:30."

---

## Module 7 · Probes (15:30)

### Slide 64: Running doesn't mean working
"Running does not mean the app works. Probes are health checks."

### Slide 65: Three questions
"There are three probes. Startup: has the app started? Readiness: can it get traffic? If not, Kubernetes sends no traffic, but doesn't restart it. Liveness: is the app stuck? If yes, Kubernetes restarts it."

### Slide 66: Liveness checks only itself
"Don't check the database in the liveness probe. If the database is down, all backends restart again and again. The readiness probe can check the database. The liveness probe checks only the app itself."

### Slide 67: Backend probes
"Java starts slowly. The startupProbe gives it up to 150 seconds. In the exercise you break the probes on purpose with port 9999."

### Slide 68: Your turn
"Go to 07-probes. You have about 55 minutes."
"Did everyone see READY 0/1 and RESTARTS going up?"
16:45: short break, 10 min

---

## Module 8 · Jobs & CronJobs (16:55)

### Slide 69: Run, then stop
"Some work runs and then stops, like backups or reports. A Job runs once. A CronJob runs on a schedule."

### Slide 70: Schedule
"The schedule uses the cron format, like on Linux."
→ Read 2 or 3 examples.
"Forbid means: if the last run is not finished, skip the next one."

### Slide 71: Your turn
"This is the last module. Go to 08-jobs. You have about 40 minutes."
→ hello-now already gone? That's because of ttlSecondsAfterFinished. It's OK.

---

## Wrap-up (17:50)

### Slide 72: You made it
"That's it. You started with one broken Pod and now you have a full app. Good work."

### Slide 73: What you built
"You wrote or finished the YAML for everything on this slide."

### Slide 74: Where to go next
"What to learn next: Helm to package your YAML files, autoscaling for more load, and GitOps to manage the cluster from Git."

### Slide 75: Clean up
"Now we clean up. Run the cleanup commands at the end of the 08-jobs README. Delete your PVCs. Then check that kubectl get all,pvc shows nothing."

### Slide 76: Thank you
"Thank you all. Please give me feedback: what was good, what was too fast, what was missing? The repo stays online, so you can do everything again."

### Slide 77: Closing
→ Stop sharing. Then tell me to delete the cluster.
