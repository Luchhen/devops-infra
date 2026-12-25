# DevOps Task – Infrastructure Repository

This repo has the infrastructure and platform part of the DevOps task:
**Terraform** (VM, network, registry), **Ansible** (k3s + Argo CD) and the **Helm chart** of the app.
It also has the full setup guide for the whole environment, step by step, with screenshots.

## Repositories

| Repository | Purpose |
| --- | --- |
| [devops-app](https://github.com/Luchhen/devops-app) | Frontend + backend app and the GitHub Actions CI/CD pipeline |
| [devops-infra](https://github.com/Luchhen/devops-infra) (this repo) | Terraform, Ansible playbooks and Helm charts |
| [devops-gitops](https://github.com/Luchhen/devops-gitops) | Argo CD applications, staging/production values, monitoring stack |

## Flow

```mermaid
flowchart LR
    A[Push to devops-app] --> B[GitHub Actions]
    B -->|develop / staging| S[staging env]
    B -->|main / prod| P[production env]
    S --> C[Build + push images to Docker Hub]
    P --> C
    C -->|update image tag| G[devops-gitops]
    G --> R[Argo CD]
    R --> K[k3s on VirtualBox VM]
    K --> APP[App: staging + production]
    K --> MON[Grafana, Prometheus, Loki, Alloy]
```

## Files in this repo

| File / folder | What it is |
| --- | --- |
| `README.md` | This guide: setup steps, screenshots, issues faced |
| `docs/screenshots/` | Screenshots of each step (system date/time visible) |

_More folders (`terraform/`, `ansible/`, `helm/`) are added in later steps._

## Setup steps

### Step 1 – Create the three repositories

Created three public, empty repositories on GitHub and cloned them on my laptop.

```bash
cd ~/myFiles/devops-assessment
git clone https://github.com/Luchhen/devops-app.git
git clone https://github.com/Luchhen/devops-infra.git
git clone https://github.com/Luchhen/devops-gitops.git
```

![GitHub repositories](docs/screenshots/01-github-repos.png)

### Step 2 – Test the app locally with Docker Compose

Before Kubernetes, I checked that both images build and work together on my laptop.

```bash
cd devops-app
docker compose up --build -d
docker compose ps
curl -s localhost:8080/api/hello
```

Result:

```
backend   running   5000/tcp
frontend  running   0.0.0.0:8080->8080/tcp
{"env":"local","message":"Hello from the backend","pod":"901fbf33138a","version":"dev"}
```

The browser request goes to the frontend (nginx), nginx sends `/api/` to the backend, and the backend answers.

![App running locally](docs/screenshots/02-app-local.png)

## Issues faced

_Filled in as I go._
