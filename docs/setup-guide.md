# Detailed setup guide

Every step of the DevOps task in order, with the commands and screenshots (system date and time visible).
Short version: [README](../README.md).

## Files in this repo

| File / folder | What it is |
| --- | --- |
| `README.md` | Short guide: set up and run the environment |
| `docs/setup-guide.md` | This file: every step in detail with screenshots |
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

![GitHub repositories](screenshots/01-github-repos.png)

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

![App running locally](screenshots/02-app-local.png)

### Step 3 – Install the tools

Installed Terraform (HashiCorp apt repo) and Ansible (Ubuntu repo) on the laptop,
and created a Docker Hub access token (stored only as an environment variable / GitHub secret).

```bash
sudo apt install -y terraform ansible
terraform version   # Terraform v1.17.3
ansible --version   # ansible [core 2.16.3]
```

![Tools installed](screenshots/03-tools-installed.png)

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

![Terraform plan](screenshots/04-terraform-plan.png)

Apply complete. The VM is running at `10.10.0.4` and SSH is reachable on `127.0.0.1:2222`.

![Terraform apply](screenshots/05-terraform-apply.png)

### Step 5 – Install Kubernetes and Argo CD with Ansible

Ansible connects to the VM over SSH (`127.0.0.1:2222`) and installs everything.

Created a read-only **deploy key** for Argo CD and added the public key to the `devops-gitops` repository
(Settings → Deploy keys). The private key stays only in `ansible/keys/` (not committed).

```bash
cd ansible
ssh-keygen -t ed25519 -N "" -C "argocd" -f keys/argocd_deploy_key
```

![Deploy key](screenshots/06-deploy-key.png)

Install k3s and Helm, then use `kubectl` from the laptop:

```bash
ansible all -m ping
ansible-playbook playbooks/k3s.yml
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
```

![k3s installed](screenshots/07-k3s-installed.png)

Install Argo CD with Helm and add the GitOps repository secret:

```bash
ansible-playbook playbooks/argocd.yml
kubectl get pods -n argocd
```

![Argo CD installed](screenshots/08-argocd-installed.png)

Argo CD UI: http://argocd.127.0.0.1.nip.io:8081 (user `admin`, password from the
`argocd-initial-admin-secret`). The GitOps repository connects with the deploy key:

![Argo CD repository connected](screenshots/09-argocd-repo.png)

### Step 6 – Helm chart for the app

The chart `helm/devops-app` creates the backend and frontend **Deployments**, **Services**,
an **Ingress**, **HPA** and **PodDisruptionBudget**. Staging and production use the same chart
with different values (from the GitOps repo).

```bash
helm lint helm/devops-app
helm template demo helm/devops-app | grep -E '^kind:'
```

![Helm chart](screenshots/10-helm-chart.png)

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

![GitHub Environment](screenshots/11-github-environment.png)

Push to `main` → production run:

![Production pipeline](screenshots/12-pipeline-production.png)

Push to `develop` → staging run:

```bash
git checkout -b develop
git push -u origin develop
```

![Staging pipeline](screenshots/13-pipeline-staging.png)

The pipeline wrote the new image tags into the GitOps repo:

![GitOps commits](screenshots/14-gitops-commits.png)

### Step 8 – Deploy the app with Argo CD (app of apps)

Ansible applies one **root** application ([ansible/templates/root-app.yaml](../ansible/templates/root-app.yaml)).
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

![Argo CD applications](screenshots/15-argocd-apps.png)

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

![Monitoring applications](screenshots/16-monitoring-apps.png)

Grafana: http://grafana.127.0.0.1.nip.io:8081 (user `admin`).

Pod stdout logs in Loki – `{namespace="staging", container="backend"}`:

![Loki stdout logs](screenshots/17-loki-stdout-logs.png)

App log file in Loki – `{job="app-log-file"}`:

![Loki file logs](screenshots/18-loki-file-logs.png)

App metrics in Prometheus – `sum by (namespace) (app_requests_total)`:

![Prometheus metrics](screenshots/19-prometheus-metrics.png)

### Step 10 – Test the full flow: release, then rollback

**1. Change the code and push to `develop` → staging only.**
Changed the page heading, background colour and backend message (v2).

Before (staging, version `f3276fa`):

![Staging before](screenshots/20-staging-before.png)

The pipeline ran for `develop` → staging:

![Pipeline v2 staging](screenshots/21-pipeline-v2-staging.png)

Argo CD did a rolling update (new ReplicaSet rev:2, old one scaled to 0):

![Argo CD staging rollout](screenshots/22-argocd-staging-rollout.png)

Staging showed v2, but the emoji was broken (page had no UTF-8 charset):

![Staging v2 emoji bug](screenshots/23-staging-v2-emoji-bug.png)

Fixed it with one more commit (`<meta charset="utf-8">`), same flow:

![Staging v2 fixed](screenshots/24-staging-v2-fixed.png)

**2. Release to production: merge `develop` into `main`.**

```bash
git checkout main && git pull
git merge develop
git push
git checkout develop
```

![Production v2](screenshots/25-production-v2.png)

**3. Rollback test: revert the deploy commit in `devops-gitops`.**
No rebuild is needed – the old image is still in Docker Hub. Argo CD deploys the old tag in seconds.

```bash
cd devops-gitops
git pull
git revert --no-edit <deploy-production-commit>
git push
```

![Argo CD production rollback](screenshots/26-argocd-production-rollback.png)

![Production rolled back](screenshots/27-production-rolled-back.png)

Roll forward again (revert the revert): `git revert --no-edit HEAD && git push`.
Every release and rollback is a commit in the GitOps repository:

![GitOps rollback history](screenshots/28-gitops-rollback-history.png)

## Approach

**How I worked.** I built the environment in small steps (Steps 1–10). After each step I checked
the result (for example `kubectl get pods`, the Argo CD sync status, the app URL, a Grafana query),
took a screenshot and committed the change. Nothing was squashed, so the commit history shows the real order of work,
including the fixes.

**References.** Official documentation of Terraform, Ansible, k3s, Helm, Argo CD, kube-prometheus-stack,
Loki and Grafana Alloy, and AI tools.

**Key decisions**

| Decision | Why |
| --- | --- |
| Local VirtualBox VM instead of a cloud account | No cost; Terraform still builds the same building blocks (network/"VPC + subnet", VM, registry) |
| k3s | Light, single-node Kubernetes that fits in 6 GB, with Traefik ingress built in |
| Three repositories | App code, infrastructure and deployment state change for different reasons and by different people |
| Pull-based GitOps (Argo CD), pipeline only writes to Git | The pipeline never needs cluster credentials; Git is the single source of truth and the audit log |
| App of apps + multi-source applications | One bootstrap step; the chart stays in this repo, environment values stay in the GitOps repo |
| Image tag = commit ID | Every deployment is traceable to its code, and a rollback is just the previous tag |
| Alloy pushes app metrics to Prometheus (remote write) | One collector on each node for logs and metrics |
| Secrets never in Git | Docker Hub token as an environment variable, GitHub Environment secrets, SSH deploy keys (read-only for Argo CD, write for CI), Grafana password created by Ansible as a Kubernetes Secret |

**What I would add for a real production setup**

- Protected `main` branch: changes through pull requests with review and required checks
- Promote the exact image tested in staging to production, instead of building it again from `main`
- `git pull --rebase` with retry in the pipeline before pushing to the GitOps repo, so parallel deploys do not fail
- TLS with cert-manager, and Sealed Secrets or External Secrets for secrets managed through Git
- Grafana dashboards and alert rules (Alertmanager) for error rate, latency and pod restarts
- Remote Terraform state with locking (for example S3 + DynamoDB) and a real cloud VPC with public/private subnets
- Separate cluster (or at least separate nodes) for production
