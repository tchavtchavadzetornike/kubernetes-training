# Trainer script: slide by slide

Just talk like normal. Lines in quotes are ideas for what to say, not something to read out. → means do this.
Slide numbers match `slides/kubernetes-training.pptx`.

---

## Before 12:00 on Thursday

- I recreate the cluster in the morning and give you the new URL and the 7 kubeconfig files.
- Send everyone their own kubeconfig in a private chat, not the group chat.
- Open the deck, a terminal and the repo. Share your screen.

---

# DAY 1 · Thursday

### Slide 1: Title (12:00)
"Hey everyone, welcome! So for the next two afternoons we're just going to build stuff. We start with one Pod and end up with a full app: database, login, health checks. Everyone gets their own corner of a real AWS cluster, so go wild."
→ Give people a minute to join.

### Slide 2: Why Kubernetes
"Basically: you tell Kubernetes what you want running, and it takes care of the rest. Container crashes? It just starts it again. You're not babysitting servers anymore."

### Slide 3: Agenda
"Today's the basics plus modules 0 to 4. Every module's the same deal: I talk for a few minutes, then you do it yourself."

### Slide 4: Two days
"Goal for tonight: the app running in your browser, with a login. Tomorrow we give it a database and make Kubernetes watch its health."

### Slide 5: Today's times
"Long break around 3, plus a few short ones. Shout if you need one earlier."
→ Quick intro round: name, team, have you used Kubernetes before, what do you want out of this. Remember who's new.

### Slide 6: "You say what you want"
"If you remember one thing today, make it this. You don't tell Kubernetes *how* to do stuff, you tell it *what* you want. It keeps checking reality against that and fixes whatever's off."

### Slide 7: What happens on kubectl apply
"So what actually happens when you hit apply? You write YAML, it goes to the API server, gets saved in etcd, the scheduler finds a node with space, kubelet starts the containers. And the controllers keep checking forever. That's why when you delete a Pod, it just comes back."

### Slide 8: The parts of a cluster
"Big picture: there's the control plane, that's the brain, it decides stuff. And there are worker nodes, which actually run your containers. On EKS, Amazon runs the brain for us, so we only deal with the nodes."

### Slide 9: Who does what
"Quick tour of who does what." → One line per row, don't go deep.
"Main two to remember: the API server is the only way in, everything goes through it. And kubelet is the little worker sitting on every node."

### Slide 10: Our cluster on AWS
"Our cluster's in Frankfurt, two machines, not exposed to the internet directly. Your kubectl talks to the EKS API with your token. Your browser goes through a load balancer, then Traefik, then your app."

### Slide 11: Resources
"We've got 4 CPUs and 16 gigs for all of us. You each get a slice: 3 CPU, 5 gigs. If a container goes over 1 gig of memory it gets killed, that's OOMKilled. And if there's no space anywhere, your Pod just sits in Pending."

### Slide 12: Already running
"Just so you're not surprised: some stuff is already running before we start. Networking, DNS, the disk driver, Traefik. You can't see it or touch it, and that's on purpose."

### Slide 13: Four parts of YAML
"Every YAML file looks the same: apiVersion, kind, metadata, spec. Once you can read one, you can read them all. Heads up: most errors today will be spaces. Two spaces, no tabs."

### Slide 14: The Todo app
"Here's the app. Frontend's a web page, backend's a Java API, and Postgres for the data. Today it's frontend and backend, the database comes tomorrow."

### Slide 15: From one Pod to the full app
"Every module adds one piece. Today we do 1 to 4."

### Slide 16: Your playground
"Your namespace is just your name. You literally can't break anything for anyone else, so experiment. Your app lives at this URL, and don't forget the slash at the end, it matters."
→ Paste the real URL in the chat.

### Slide 17: How each module works
"Every README follows the same pattern. Try it yourself first, open the hint only if you're stuck. There's also a cheatsheet and a troubleshooting page."

---

## Module 0 · Setup (13:00)

### Slide 18: Get connected
"Alright, let's get everyone connected. kubectl is how you talk to the cluster, and your kubeconfig tells it where to go and who you are."

### Slide 19: Get connected (steps)
"Go through these four, and drop a 'done' in the chat when kubectl get pods says No resources found."
→ Windows people: $env:KUBECONFIG="C:\...\name.kubeconfig"
→ Weird error? Probably the wrong path. kubectl config view --minify shows what it's using.

### Slide 20: Six commands
"These six commands will get you through the whole day. And when something's broken: describe, scroll down to Events. That solves like 80% of problems."

---

## Module 1 · Pods (13:20)

### Slide 21: The smallest thing
"Let's start small. A Pod is one or more containers living together on one machine."

### Slide 22: What a Pod is
"Same machine, same IP, same life. Containers in a Pod just talk over localhost. Delete it, it's gone for good. That's why nobody really makes Pods by hand. But we start here so you get it."

### Slide 23: When a Pod isn't Running
"When something's wrong: check the status, then describe, then logs. Spoiler: you're about to see ImagePullBackOff, and it's on purpose."

### Slide 24: Your turn
"Okay, your turn. cd into 01-pods and follow the README, about 35 minutes."
→ Stuck? Ask them to share their screen.
→ curl gives exit 7? Java is just slow to start. Give it a minute.
"Who's got 2/2 Running and sees 'We <3 Kubernetes'?"
14:10: break, 10 min

---

## Module 2 · Deployments (14:20)

### Slide 25: Say it once
"So deleted Pods are gone forever, which kind of sucks. A Deployment fixes that. It watches your Pods and replaces any that disappear."

### Slide 26: Who owns which Pod
"Deployment makes a ReplicaSet, the ReplicaSet makes the Pods. The labels are how they find each other."

### Slide 27: Labels connect everything
"These two label blocks have to match, otherwise it complains. Also the selector is locked once you create it. Want to change it? Delete and apply again."
→ Optional: delete a Pod live and run kubectl get pods -w, so they see it come back.

### Slide 28: Your turn
"cd 02-deployments, about 35 minutes. And when you're done, leave everything running, we build on it."
15:10: long break, 45 min. "See you at 15:55!"

---

## Module 3 · Networking (15:55)

### Slide 29: Pods come and go
"Every new Pod gets a new IP, so you can't really rely on them. A Service gives your Pods one name that never changes."

### Slide 30: Browser to backend
"Here's the full path: browser, Traefik, frontend Service, frontend Pod, backend Service, backend Pod. We're wiring all of that up now."

### Slide 31: Two ports
"port is what others call, targetPort is what the container actually listens on. And if you see Endpoints: none, your labels don't match. Pretty much everyone hits that once."

### Slide 32: Your turn
"cd 03-networking, about an hour. At the end you open it in your browser."
→ 404? The namespace or path in the IngressRoute is off, or the slash at the end is missing.
→ Totally stuck? Use port-forward.
"Okay, everyone open your app and add a todo. Leave it running!"
17:15: break, 10 min

---

## Module 4 · Configuration (17:25)

### Slide 33: Same image everywhere
"Same image everywhere, you only change the settings. Normal settings go in env vars, passwords go in Secrets."

### Slide 34: Three ways
"Three options, and pick depending on whether it's secret. Small tip: always put quotes around stuff like "on" and "true", or YAML gets clever and breaks it."

### Slide 35: Three things about Secrets
"Three things about Secrets. base64 is NOT encryption, anyone can decode it. Access rights are what actually protect it. And env vars only load at startup, so if you change the Secret, you have to restart."

### Slide 36: Secret as env
"The Pod just points at the Secret, the password never sits in your Deployment. Use echo -n so you don't sneak in a newline. And if your browser remembers the old login, just use a private window."

### Slide 37: Your turn
"cd 04-configuration, about 45 minutes."
"So why did we need step 5?" → Because env is only read at start.

---

## Wrap-up day 1 (18:30)

### Slide 38: What you built
"Look at that, five objects and you've got an app in your browser. What was the hardest part?"

### Slide 39: Tomorrow
"Tomorrow: a real database with a disk, StatefulSets, health checks and jobs."

### Slide 40: Leave your app running
"Don't delete anything, we pick up right here tomorrow at 12. Any questions?"

---

# DAY 2 · Friday

### Before 12:00 on Friday
- The cluster stays up overnight, so it's the same URL and the same kubeconfigs.

### Slide 41: Title (12:00)
"Morning, welcome back! Today the app learns to remember things and Kubernetes starts watching it."

### Slide 42: Where we stopped
"Quick warm-up, I'll ask and you shout." → Ask the 4 questions before showing the answers.

### Slide 43: Agenda · Slide 44: Times
"Modules 5 to 8 today, long break around quarter to 3."

### Slide 45: Is your app still running?
"Everyone open your app real quick and type 'ok' in the chat."
→ Broken? Apply the Services and IngressRoute from 03-networking again.

---

## Module 5 · Persistence (12:20)

### Slide 46: Containers forget
"Containers have zero memory. New container, empty files. If you want to keep data, it has to go on a disk."

### Slide 47: Where the data lives
"The PVC is you saying 'I need a 1 gig disk'. AWS creates a real disk for that, and the Pod mounts it into a folder."

### Slide 48: What survives what
"We do this step by step. First the todos are in memory, gone on restart. Then Postgres without a disk, also gone when the DB restarts. Then with a disk, finally they survive."
"Heads up: without a disk, the new database is totally empty, even the tables. So you'll get a 500 error. That's expected, just restart the backend."

### Slide 49: Mounting the PVC
"volumeMounts goes in the container, volumes goes in the Pod, and the names have to match. subPath is there because a new disk comes with a lost+found folder and Postgres hates that. A PVC stuck in Pending is fine, it waits until a Pod uses it."

### Slide 50: Your turn
"cd 05-persistence, about 55 minutes."
→ 500 after a DB restart without a disk is expected, the README explains it.
13:35: break, 10 min

---

## Module 6 · StatefulSets (13:45)

### Slide 51: Fixed name, own disk
"With a Deployment all Pods are the same. With a StatefulSet each one gets a fixed name, like -0 and -1, and its own disk."

### Slide 52: Deployment or StatefulSet
"Rule of thumb: frontend and backend use a Deployment, databases use a StatefulSet. And if you delete it, the disks stay, so your data's safe."

### Slide 53: volumeClaimTemplates
"No separate PVC file anymore, Kubernetes makes one per Pod for you. And careful: 2 replicas doesn't mean they copy each other. It's just two separate, empty databases."

### Slide 54: Your turn
"cd 06-statefulsets, about 45 minutes."
→ The old todos from module 5 are gone because it's a new disk. That's expected.
14:45: long break, 45 min. "Back at 15:30!"

---

## Module 7 · Probes (15:30)

### Slide 55: Running doesn't mean working
"Just because it says Running doesn't mean it actually works. Probes are how Kubernetes checks."

### Slide 56: Three questions
"Three questions. Startup: are you done booting? Readiness: can you take traffic? If not, no traffic, but no restart either. Liveness: are you stuck? If yes, you get restarted."

### Slide 57: Liveness checks only itself
"Classic mistake: putting the database check in liveness. DB goes down, every backend restarts, again and again. Readiness can check the DB, liveness only checks itself."

### Slide 58: Backend probes
"Java takes its time to start, so the startupProbe gives it up to two and a half minutes. In the exercise you'll break it on purpose with port 9999, which is the fun part."

### Slide 59: Your turn
"cd 07-probes, about 55 minutes."
"Did everyone see READY 0/1 and RESTARTS going up?"
16:45: break, 10 min

---

## Module 8 · Jobs & CronJobs (16:55)

### Slide 60: Run, then stop
"Not everything runs forever. Backups, reports, cleanups: they run and finish. A Job runs once, a CronJob runs on a schedule."

### Slide 61: Schedule
"Same cron syntax you might know from Linux." → Read 2–3 examples. "Forbid just means: if the last one isn't done yet, skip this one."

### Slide 62: Your turn
"Last one! cd 08-jobs, about 40 minutes."
→ hello-now already gone? That's the TTL, it's fine.

---

## Wrap-up (17:50)

### Slide 63: You made it
"And that's it, you made it! From one broken Pod to a full app. Seriously, nice work."

### Slide 64: What you built
"Everything on this slide, you wrote or finished yourself."

### Slide 65: Where to go next
"Where to go next: Helm to package all this up, autoscaling for when traffic goes up, and GitOps if you want Git to run your cluster."

### Slide 66: Clean up
"Let's clean up. Run the cleanup at the end of the 08-jobs README, delete your PVCs, and check that kubectl get all,pvc comes back empty."

### Slide 67: Thank you
"Thanks everyone! Honest feedback please: what was good, what was too fast, what was missing? The repo stays online, so you can redo everything."

### Slide 68: Closing
→ Stop sharing. Then tell me to delete the cluster.
