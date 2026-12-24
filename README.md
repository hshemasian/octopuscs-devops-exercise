# OctopusCS DevOps Exercise — Hello World Apples App

A containerized 3-tier web application ("Hello World" displaying the number of apples stored in MongoDB) fully defined as Infrastructure as Code (IaC) using **Docker**, **Docker Compose**, **Nginx**, **Node.js**, **MongoDB**, **Bash**, and **GitHub Actions**.

Everything can be provisioned from scratch on a clean Linux environment with a single command and no cloud credentials required.

---

## Architecture Overview

The stack uses a **3-tier architecture** with **4 containers** isolated across **2 Docker bridge networks** (following the principle of least privilege / network segmentation):

```mermaid
flowchart TB
    Client["User / Browser<br/>http://localhost:8080"]

    subgraph Host["Linux Host (Docker Engine & Compose)"]
        subgraph LB["Edge Tier (frontend-net)"]
            Nginx["nginx (nginx:1.30.9-alpine)<br/>Load Balancer / Reverse Proxy<br/>Exposed Port: 8080 -> 80"]
        end

        subgraph Apps["Application Tier (frontend-net + backend-net)"]
            App1["app1 (node:24.24.0-alpine)<br/>Node.js + Express<br/>Internal Port: 3000"]
            App2["app2 (node:24.24.0-alpine)<br/>Node.js + Express<br/>Internal Port: 3000"]
        end

        subgraph DB["Data Tier (backend-net)"]
            Mongo["mongo (mongo:7.0.50)<br/>MongoDB<br/>Internal Port: 27017"]
            Volume[("Volume: mongo-data<br/>/data/db")]
        end

        NginxConf["./nginx/nginx.conf (:ro)"]
        Seed["./db/init-mongo.js (:ro)"]
    end

    Client -->|"HTTP :8080"| Nginx
    NginxConf -.-> Nginx
    Nginx -->|"Round-Robin (frontend-net)"| App1
    Nginx -->|"Round-Robin (frontend-net)"| App2
    App1 -->|"mongodb://mongo:27017 (backend-net)"| Mongo
    App2 -->|"mongodb://mongo:27017 (backend-net)"| Mongo
    Seed -.->|"Auto-seed on first boot"| Mongo
    Mongo --- Volume
```

### Components & Network Topology

| Service | Image | Role | Docker Networks | Ports |
| :--- | :--- | :--- | :--- | :--- |
| `nginx` | `nginx:1.30.9-alpine` | Load Balancer / Reverse Proxy (Round-Robin) | `frontend-net` | `8080:80` (host-exposed) |
| `app1` | `octopuscs-apples-app:latest` | Node.js + Express web app (instance 1) | `frontend-net`, `backend-net` | `3000` (internal only) |
| `app2` | `octopuscs-apples-app:latest` | Node.js + Express web app (instance 2) | `frontend-net`, `backend-net` | `3000` (internal only) |
| `mongo` | `mongo:7.0.50` | MongoDB database with persistent volume & auto-seed | `backend-net` | `27017` (internal only) |

### Key Design Choices
* **Network Segmentation:** `nginx` cannot directly reach `mongo`. Only the application containers bridge `frontend-net` and `backend-net`.
* **Load Balancing (Bonus):** Two identical Node.js containers run behind Nginx in Round-Robin mode. Each page displays which container served the request (`Served by container: app1/app2`), and `/favicon.ico` returns `204` so browser icon requests do not skew alternation.
* **Dynamic Data & Auto-Seed:** `./db/init-mongo.js` is mounted read-only to `/docker-entrypoint-initdb.d/`, so MongoDB automatically seeds the 4 fruit documents into `fruits_db.fruits` on first boot. The app queries `qty` for `name: "apples"` dynamically from MongoDB (never hardcoded).
* **Security & Reliability:** The Node.js container runs as a non-root user (`USER node`), config/seed bind mounts are read-only (`:ro`), only port `8080` is exposed on the host (avoiding conflicts on port `80`), and `depends_on` uses real healthchecks (`mongosh` ping and the `/ready` endpoint).
* **Database Access:** MongoDB requires a login. The app connects as `apples_app`, which can only read `fruits_db`. `provision.sh` generates random passwords into a git-ignored `.env` file.
* **Liveness vs. Readiness:** `/health` answers "is the process alive?" and `/ready` answers "can it reach MongoDB?". Docker uses `/ready`, so an app without its database shows as unhealthy.
* **Failure Handling:** If an app container is down, Nginx gives up on it after 1 second and retries the request on the other one. If MongoDB is down, the page returns `503` after about 2 seconds.
* **Rolling Redeploy:** `provision.sh` replaces `app1`, waits until it is healthy, and only then replaces `app2`. The app finishes open requests on `SIGTERM` before it exits.
* **Reproducible Builds:** Image tags are pinned to exact versions and `npm ci` installs exactly what `package-lock.json` lists.
* **Layer Caching:** `Dockerfile` copies `package.json` and `package-lock.json` and runs `npm ci --omit=dev` before copying `server.js` to avoid reinstalling dependencies on code-only changes.

---

## Project Structure

```text
octopuscs-devops-exercise/
├── .github/
│   └── workflows/
│       └── ci.yml           # GitHub Actions CI pipeline
├── app/
│   ├── .dockerignore        # Excludes node_modules and logs from build context
│   ├── Dockerfile           # Builds the Node.js application image
│   ├── package.json         # App metadata and dependencies (express, mongodb)
│   ├── package-lock.json    # Exact dependency versions used by npm ci
│   └── server.js            # Express server, MongoDB query, /health and /ready, HTML view
├── db/
│   └── init-mongo.js        # Seeds 4 fruit documents and creates the read-only app user
├── nginx/
│   └── nginx.conf           # Nginx upstream pool and reverse proxy config
├── scripts/
│   ├── provision.sh         # One-command build, startup, and automated verification
│   └── teardown.sh          # Full cleanup (containers, networks, and volume)
├── .env.example             # Template for the MongoDB credentials
├── .gitignore               # Excludes local files (node_modules, .env, logs)
├── docker-compose.yml       # Full IaC definition (services, networks, volume, healthchecks)
└── README.md                # Documentation, architecture diagram, and AI disclosure
```

---

## Prerequisites

* Linux environment (or WSL2 on Windows)
* **Docker** and **Docker Compose v2** (`docker compose`)
* **curl**
* Free host port `8080`

---

## Quick Start (Provision from Scratch)

1. **Clone the repository:**
   ```bash
   git clone https://github.com/hshemasian/octopuscs-devops-exercise.git
   cd octopuscs-devops-exercise
   ```

2. **Provision and verify the entire stack:**
   ```bash
   ./scripts/provision.sh
   ```

   What `provision.sh` does:
   * Verifies `docker`, `docker compose`, and `curl` are available.
   * Creates `.env` with random MongoDB passwords if it does not exist.
   * Builds the app image and starts the services one at a time, waiting for each to be healthy.
   * Waits for `http://localhost:8080` to respond.
   * Verifies that MongoDB holds the expected apples count (`5`) and that the HTML page displays the same value.
   * Sends multiple HTTP requests and confirms Nginx distributes traffic across both `app1` and `app2`.

3. **Open in browser:**
   Navigate to `http://localhost:8080` and refresh a few times to see `Served by container: app1` and `app2` alternate.

4. **Clean up completely (including DB volume):**
   ```bash
   ./scripts/teardown.sh
   ```

**Changing the seed data:** `db/init-mongo.js` runs only when the database volume is empty. After editing it, run `./scripts/teardown.sh` (this deletes the data) and then `EXPECTED_APPLES=<count> ./scripts/provision.sh`.

**Upgrading from a version without MongoDB login:** run `./scripts/teardown.sh` once first, because the old volume has no users.

---

## CI Pipeline (Bonus)

A GitHub Actions workflow (`.github/workflows/ci.yml`) runs automatically on every **push** and **Pull Request** targeting `main`. On a fresh `ubuntu-latest` runner, it executes:
1. Checkout repository
2. Run `./scripts/provision.sh` (full build, seed, startup, and automated verification)
3. Dump container logs on failure
4. Always clean up with `./scripts/teardown.sh`

There is no deployment (CD) step yet. The next step would be to push the image to a registry and deploy it to a cloud provider.

This repository also demonstrates a standard **branch + Pull Request** workflow (`feature/ci-and-docs` merged into `main` after passing CI).

---

## AI Usage Disclosure

I used **Google Gemini** as a learning and development assistant while working on this exercise. Specifically, Gemini helped with:
* Planning the 3-tier architecture (separating `frontend-net` and `backend-net`, adding Nginx load balancing, and setting up healthchecks).
* Explaining unfamiliar components step by step (MongoDB seeding, Node.js/Express `package.json` and `server.js`, Docker Compose options, and GitHub Actions syntax).
* Generating boilerplate code and configs (`server.js`, `Dockerfile`, `nginx.conf`, `docker-compose.yml`, Bash scripts, `ci.yml`, and this `README.md` with its Mermaid diagram).
* Troubleshooting syntax issues (such as case sensitivity in `init-mongo.js`).

A later review Pull Request (failover, readiness, MongoDB login, rolling redeploy, pinned versions and stricter checks) was written with **Claude Code** (Anthropic).

All other setup steps, Docker/WSL integration, local testing, from-scratch teardown/provisioning verification, Git commits, branching, and Pull Request execution were performed and verified by me on my own environment.
