# All settings in one place. Change values in terraform.tfvars.

variable "dockerhub_username" {
  description = "Docker Hub account name"
  type        = string
}

variable "vpc_name" {
  description = "Name of the VirtualBox NAT network (our 'VPC')"
  type        = string
  default     = "devops-vpc"
}

variable "vpc_cidr" {
  description = "IP range of the network (our 'subnet')"
  type        = string
  default     = "10.10.0.0/24"
}

variable "vm_name" {
  description = "Name of the virtual machine"
  type        = string
  default     = "devops-vm"
}

variable "vm_ip" {
  description = "IP the VM gets from the network DHCP (first free address)"
  type        = string
  default     = "10.10.0.4"
}

variable "vm_cpus" {
  type    = number
  default = 4
}

variable "vm_memory_mb" {
  type    = number
  default = 6144
}

variable "box_url" {
  description = "Ubuntu 24.04 VirtualBox image (Vagrant box from Bento)"
  type        = string
  default     = "https://vagrantcloud.com/bento/boxes/ubuntu-24.04/versions/202510.26.0/providers/virtualbox/amd64/vagrant.box"
}
