# Container registry: one Docker Hub repository per image

resource "docker_hub_repository" "backend" {
  namespace   = var.dockerhub_username
  name        = "devops-backend"
  description = "Backend image of the DevOps task app"
  private     = false
}

resource "docker_hub_repository" "frontend" {
  namespace   = var.dockerhub_username
  name        = "devops-frontend"
  description = "Frontend image of the DevOps task app"
  private     = false
}
