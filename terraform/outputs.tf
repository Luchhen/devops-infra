# Values printed after "terraform apply"

output "vm_ssh" {
  value = "ssh -p 2222 vagrant@127.0.0.1"
}

output "app_url" {
  value = "http://127.0.0.1:8081"
}

output "registry_repositories" {
  value = [
    "${var.dockerhub_username}/${docker_hub_repository.backend.name}",
    "${var.dockerhub_username}/${docker_hub_repository.frontend.name}",
  ]
}
