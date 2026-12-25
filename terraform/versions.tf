# Terraform version and the providers (plugins) we use
terraform {
  required_version = ">= 1.6"

  required_providers {
    # Docker Hub provider: creates the image repositories (our container registry)
    docker = {
      source  = "docker/docker"
      version = "~> 0.4"
    }
  }
}

# Docker Hub login. The token is NOT written here:
# it is read from the DOCKER_PASSWORD environment variable.
provider "docker" {
  username = var.dockerhub_username
}
