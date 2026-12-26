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

## Quick start (whole environment)

**Needs on the laptop:** VirtualBox 7, Terraform ≥ 1.6, Ansible, kubectl, Helm, a Docker Hub account and token, a GitHub account.

```bash
# 1. Infrastructure: network, VM, Docker Hub repositories
cd terraform
cp terraform.tfvars.example terraform.tfvars          # set dockerhub_username
read -s DOCKER_PASSWORD && export DOCKER_PASSWORD     # Docker Hub token, hidden
terraform init && terraform apply

# 2. Keys (kept only in ansible/keys/, never committed)
cd ../ansible
mkdir -p keys
curl -fsSL -o keys/vagrant_key https://raw.githubusercontent.com/hashicorp/vagrant/main/keys/vagrant  # login key of the Ubuntu box
chmod 600 keys/vagrant_key
ssh-keygen -t ed25519 -N "" -C "argocd" -f keys/argocd_deploy_key   # add .pub to devops-gitops as read-only deploy key

# 3. Kubernetes + Argo CD (Argo CD then deploys the app and monitoring from devops-gitops)
ansible-playbook playbooks/k3s.yml
ansible-playbook playbooks/argocd.yml
export KUBECONFIG=$PWD/kubeconfig
kubectl get applications -n argocd
```

4. CI/CD: in `devops-app` create GitHub Environments `staging` and `production` with the same names
   (see [Step 7](#step-7--cicd-pipeline-with-github-actions)), then push to `develop` or `main`.

| What | URL | Login |
| --- | --- | --- |
| Argo CD | http://argocd.127.0.0.1.nip.io:8081 | `admin` / `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d` |
| Grafana | http://grafana.127.0.0.1.nip.io:8081 | `admin` / `cat ansible/keys/grafana_admin_password` |
| App – staging | http://app-staging.127.0.0.1.nip.io:8081 | – |
| App – production | http://app.127.0.0.1.nip.io:8081 | – |

Remove everything: `cd terraform && terraform destroy`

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
The monitoring stack uses the **official Helm charts** (pinned versions) straight from the Grafana and
Prometheus community repositories, so only our values live in Git – no copied charts to maintain.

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

### Step 10 – Test the full flow: release, then rollback

**1. Change the code and push to `develop` → staging only.**
Changed the page heading, background colour and backend message (v2).

Before (staging, version `f3276fa`):

![Staging before](docs/screenshots/20-staging-before.png)

The pipeline ran for `develop` → staging:

![Pipeline v2 staging](docs/screenshots/21-pipeline-v2-staging.png)

Argo CD did a rolling update (new ReplicaSet rev:2, old one scaled to 0):

![Argo CD staging rollout](docs/screenshots/22-argocd-staging-rollout.png)

Staging showed v2, but the emoji was broken (page had no UTF-8 charset):

![Staging v2 emoji bug](docs/screenshots/23-staging-v2-emoji-bug.png)

Fixed it with one more commit (`<meta charset="utf-8">`), same flow:

![Staging v2 fixed](docs/screenshots/24-staging-v2-fixed.png)

**2. Release to production: merge `develop` into `main`.**

```bash
git checkout main && git pull
git merge develop
git push
git checkout develop
```

![Production v2](docs/screenshots/25-production-v2.png)

**3. Rollback test: revert the deploy commit in `devops-gitops`.**
No rebuild is needed – the old image is still in Docker Hub. Argo CD deploys the old tag in seconds.

```bash
cd devops-gitops
git pull
git revert --no-edit <deploy-production-commit>
git push
```

![Argo CD production rollback](docs/screenshots/26-argocd-production-rollback.png)

![Production rolled back](docs/screenshots/27-production-rolled-back.png)

Roll forward again (revert the revert): `git revert --no-edit HEAD && git push`.
Every release and rollback is a commit in the GitOps repository:

![GitOps rollback history](docs/screenshots/28-gitops-rollback-history.png)

## Issues faced

| Problem | Fix |
| --- | --- |
| The community Terraform VirtualBox provider (`terra-farm/virtualbox`) has no NAT network resource, so it could not build the "VPC + subnet" | Used Terraform `terraform_data` resources that run `VBoxManage` (create on apply, delete on destroy) |
| Argo CD showed "remote repository is empty" for `devops-gitops` | The SSH key was already working; the repo just had no commit yet. After the first commit the connection showed **Successful** |
| Helm warned that the kubeconfig was readable by other users | Made it private (`chmod 600`) and added a task to `k3s.yml` that does this automatically |
| The 🚀 in the v2 heading showed as `ðŸš€` in staging | The page had no `<meta charset="utf-8">`, so the browser read it as Latin-1. Added the tag and shipped the fix through staging before production |
