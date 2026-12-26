# DevOps Task – Infrastructure Repository

This repo has the infrastructure and platform part of the DevOps task:
**Terraform** (VM, network, registry), **Ansible** (k3s + Argo CD) and the **Helm chart** of the app.
This README shows how to set up and run the complete environment. Every step with screenshots is in [docs/setup-guide.md](docs/setup-guide.md).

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

## Prerequisites

VirtualBox 7, Terraform ≥ 1.6, Ansible, kubectl, Helm, a Docker Hub account and access token, a GitHub account.

## Set up the environment

```bash
# 1. Infrastructure: network ("VPC + subnet"), VM, Docker Hub repositories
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

# 3. Kubernetes + Argo CD. Argo CD then deploys the app and the monitoring stack from devops-gitops.
ansible-playbook playbooks/k3s.yml
ansible-playbook playbooks/argocd.yml
export KUBECONFIG=$PWD/kubeconfig
kubectl get applications -n argocd                  # all Synced / Healthy
```

4. **CI/CD:** in `devops-app` create GitHub Environments `staging` and `production`, each with the same names:
   variables `DOCKERHUB_USERNAME`, `GITOPS_REPO` and secrets `DOCKERHUB_TOKEN`, `GITOPS_DEPLOY_KEY`
   (an SSH key with write access to `devops-gitops`).

## Run and use it

| Action | How |
| --- | --- |
| Deploy to staging | push to `develop` (or `staging`) in `devops-app` |
| Deploy to production | merge into `main` (or `prod`) and push |
| Roll back | `git revert` the "Deploy …" commit in `devops-gitops` and push |
| Remove everything | `cd terraform && terraform destroy` |

| URL | Login |
| --- | --- |
| Argo CD – http://argocd.127.0.0.1.nip.io:8081 | `admin` / `kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d` |
| Grafana – http://grafana.127.0.0.1.nip.io:8081 | `admin` / `cat ansible/keys/grafana_admin_password` |
| App staging – http://app-staging.127.0.0.1.nip.io:8081 | – |
| App production – http://app.127.0.0.1.nip.io:8081 | – |

Grafana has Prometheus (metrics) and Loki (logs) as data sources. Alloy collects pod stdout logs,
the app log file and the app metrics.

## Detailed guide

Every step with commands and screenshots, the release and rollback test, the files in this repo and the
key decisions: **[docs/setup-guide.md](docs/setup-guide.md)**

## Issues faced

| Problem | Fix |
| --- | --- |
| The community Terraform VirtualBox provider (`terra-farm/virtualbox`) has no NAT network resource, so it could not build the "VPC + subnet" | Used Terraform `terraform_data` resources that run `VBoxManage` (create on apply, delete on destroy) |
| Argo CD showed "remote repository is empty" for `devops-gitops` | The SSH key was already working; the repo just had no commit yet. After the first commit the connection showed **Successful** |
| Helm warned that the kubeconfig was readable by other users | Made it private (`chmod 600`) and added a task to `k3s.yml` that does this automatically |
| The 🚀 in the v2 heading showed as `ðŸš€` in staging | The page had no `<meta charset="utf-8">`, so the browser read it as Latin-1. Added the tag and shipped the fix through staging before production |
