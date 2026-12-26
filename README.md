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
| `README.md` | This guide: setup steps and screenshots |
| `docs/screenshots/` | Screenshots of each step (system date/time visible) |
| `terraform/versions.tf` | Terraform version and the Docker Hub provider |
| `terraform/variables.tf` | All settings (network range, VM size, Docker Hub user) |
| `terraform/network.tf` | The "VPC + subnet": a VirtualBox NAT network with DHCP and port forwards |
| `terraform/vm.tf` | Downloads Ubuntu 24.04 and creates/starts the VM (like EC2) |
| `terraform/registry.tf` | Docker Hub repositories for the backend and frontend images |
| `terraform/outputs.tf` | SSH command, app URL and registry names printed after apply |
| `terraform/terraform.tfvars.example` | Example values file (copy to `terraform.tfvars`) |
| `ansible/ansible.cfg` | Ansible settings (which inventory to use) |
| `ansible/inventory.ini` | The server Ansible manages: the VM on `127.0.0.1:2222` |
| `ansible/group_vars/all.yml` | Variables, e.g. the GitOps repository URL |
| `ansible/playbooks/k3s.yml` | Installs Kubernetes (k3s) and Helm on the VM |
| `ansible/playbooks/argocd.yml` | Installs Argo CD with Helm, adds the GitOps repository access, creates the Grafana secret and applies the root app |
| `ansible/templates/argocd-values.yaml` | Argo CD Helm settings (ingress, small setup) |
| `ansible/templates/root-app.yaml` | Root Argo CD application, applied once to start GitOps |
| `ansible/templates/gitops-repo-secret.yaml.j2` | Argo CD repository secret (SSH deploy key) |
| `ansible/templates/grafana-admin-secret.yaml.j2` | Grafana admin login secret (random password, kept only on the laptop) |
| `helm/devops-app/Chart.yaml` | Chart name and version |
| `helm/devops-app/values.yaml` | Default settings: images, replicas, resources, ingress host, HPA, PDB |
| `helm/devops-app/templates/deployment.yaml` | Backend and frontend Deployments (probes, env, log volume) |
| `helm/devops-app/templates/service.yaml` | Services for backend and frontend |
| `helm/devops-app/templates/ingress.yaml` | Ingress: opens the frontend on a host name |
| `helm/devops-app/templates/hpa.yaml` | HorizontalPodAutoscaler for both (CPU based) |
| `helm/devops-app/templates/pdb.yaml` | PodDisruptionBudget for both |
| `.gitignore` | Keeps Terraform state, downloads and keys out of git |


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

### Step 3 – Install the tools

Installed Terraform (HashiCorp apt repo) and Ansible (Ubuntu repo) on the laptop,
and created a Docker Hub access token (stored only as an environment variable / GitHub secret).

```bash
sudo apt install -y terraform ansible
terraform version   # Terraform v1.17.3
ansible --version   # ansible [core 2.16.3]
```

![Tools installed](docs/screenshots/03-tools-installed.png)

### Step 4 – Create the infrastructure with Terraform

Terraform creates the local "cloud": a VirtualBox NAT network (VPC + subnet `10.10.0.0/24`),
an Ubuntu 24.04 VM (4 CPU, 6 GB RAM) and two Docker Hub repositories (container registry).

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # set dockerhub_username
read -s DOCKER_PASSWORD && export DOCKER_PASSWORD   # Docker Hub token, hidden
terraform init
terraform plan
terraform apply
```

Plan: 5 resources to add.

![Terraform plan](docs/screenshots/04-terraform-plan.png)

Apply complete. The VM is running at `10.10.0.4` and SSH is reachable on `127.0.0.1:2222`.

![Terraform apply](docs/screenshots/05-terraform-apply.png)

### Step 5 – Install Kubernetes and Argo CD with Ansible

Ansible connects to the VM over SSH (`127.0.0.1:2222`) and installs everything.

Created a read-only **deploy key** for Argo CD and added the public key to the `devops-gitops` repository
(Settings → Deploy keys). The private key stays only in `ansible/keys/` (not committed).

```bash
cd ansible
ssh-keygen -t ed25519 -N "" -C "argocd" -f keys/argocd_deploy_key
```

![Deploy key](docs/screenshots/06-deploy-key.png)

Install k3s and Helm, then use `kubectl` from the laptop:

```bash
ansible all -m ping
ansible-playbook playbooks/k3s.yml
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
```

![k3s installed](docs/screenshots/07-k3s-installed.png)

Install Argo CD with Helm and add the GitOps repository secret:

```bash
ansible-playbook playbooks/argocd.yml
kubectl get pods -n argocd
```

![Argo CD installed](docs/screenshots/08-argocd-installed.png)

Argo CD UI: http://argocd.127.0.0.1.nip.io:8081 (user `admin`, password from the
`argocd-initial-admin-secret`). The GitOps repository connects with the deploy key:

![Argo CD repository connected](docs/screenshots/09-argocd-repo.png)

### Step 6 – Helm chart for the app

The chart `helm/devops-app` creates the backend and frontend **Deployments**, **Services**,
an **Ingress**, **HPA** and **PodDisruptionBudget**. Staging and production use the same chart
with different values (from the GitOps repo).

```bash
helm lint helm/devops-app
helm template demo helm/devops-app | grep -E '^kind:'
```

![Helm chart](docs/screenshots/10-helm-chart.png)

### Step 7 – CI/CD pipeline with GitHub Actions

The pipeline is in [devops-app/.github/workflows/ci-cd.yml](https://github.com/Luchhen/devops-app/blob/main/.github/workflows/ci-cd.yml).

| Git branch | Environment |
| --- | --- |
| `develop` or `staging` | staging |
| `main` or `prod` | production |

What it does: detect the environment from the branch → build both images → push them to Docker Hub
with the commit ID as tag → update the tag in `devops-gitops/environments/<env>/values.yaml`.

Setup:
- Created a second deploy key on `devops-gitops`, **with write access**, for the pipeline.
- Created a Docker Hub token (Read & Write) for the pipeline.
- Created two GitHub Environments in `devops-app`: `staging` and `production`, each with the **same names**:
  variables `DOCKERHUB_USERNAME`, `GITOPS_REPO` and secrets `DOCKERHUB_TOKEN`, `GITOPS_DEPLOY_KEY`.

![GitHub Environment](docs/screenshots/11-github-environment.png)

Push to `main` → production run:

![Production pipeline](docs/screenshots/12-pipeline-production.png)

Push to `develop` → staging run:

```bash
git checkout -b develop
git push -u origin develop
```

![Staging pipeline](docs/screenshots/13-pipeline-staging.png)

The pipeline wrote the new image tags into the GitOps repo:

![GitOps commits](docs/screenshots/14-gitops-commits.png)

### Step 8 – Deploy the app with Argo CD (app of apps)

Ansible applies one **root** application ([ansible/templates/root-app.yaml](ansible/templates/root-app.yaml)).
It watches the folder `argocd/apps/` in the GitOps repo and creates every application it finds there:

| Application | Deploys | Namespace |
| --- | --- | --- |
| `root` | everything in `devops-gitops/argocd/apps/` | argocd |
| `app-staging` | Helm chart `helm/devops-app` + `environments/staging/values.yaml` | staging |
| `app-production` | Helm chart `helm/devops-app` + `environments/production/values.yaml` | production |

All applications sync automatically (`prune` + `selfHeal`), so Git is the only place to change anything.

```bash
cd ansible
ansible-playbook playbooks/argocd.yml
```

![Argo CD applications](docs/screenshots/15-argocd-apps.png)

The app is running:

| Environment | URL |
| --- | --- |
| staging | http://app-staging.127.0.0.1.nip.io:8081 |
| production | http://app.127.0.0.1.nip.io:8081 |

### Step 9 – Monitoring with Argo CD (Prometheus, Grafana, Loki, Alloy)

Monitoring is deployed the same GitOps way: three more applications in `devops-gitops/argocd/apps/`,
with their settings in `devops-gitops/monitoring/`.

| Application | Chart | Job |
| --- | --- | --- |
| `monitoring-prometheus` | kube-prometheus-stack | Prometheus stores metrics, Grafana shows them |
| `monitoring-loki` | loki | Stores logs |
| `monitoring-alloy` | alloy | Collects pod stdout logs, the app log file and app metrics |

How the data flows:

```mermaid
flowchart LR
  A[App pods] -- stdout logs --> AL[Alloy]
  A -- /var/log/app/app.log --> AL
  A -- /metrics --> AL
  AL -- logs --> L[Loki]
  AL -- metrics --> P[Prometheus]
  L --> G[Grafana]
  P --> G
```

The Grafana password is not in Git. Ansible creates a random password, keeps it in
`ansible/keys/grafana_admin_password` (ignored by git) and stores it as a Kubernetes Secret.

```bash
cd ansible
ansible-playbook playbooks/argocd.yml     # creates the Grafana secret
```

All applications are synced:

![Monitoring applications](docs/screenshots/16-monitoring-apps.png)

Grafana: http://grafana.127.0.0.1.nip.io:8081 (user `admin`).

Pod stdout logs in Loki – `{namespace="staging", container="backend"}`:

![Loki stdout logs](docs/screenshots/17-loki-stdout-logs.png)

App log file in Loki – `{job="app-log-file"}`:

![Loki file logs](docs/screenshots/18-loki-file-logs.png)

App metrics in Prometheus – `sum by (namespace) (app_requests_total)`:

![Prometheus metrics](docs/screenshots/19-prometheus-metrics.png)
