# "VPC + subnet": a VirtualBox NAT network.
# Like a cloud VPC it is a private network with its own IP range, DHCP
# and a NAT gateway to the internet. Port forwards let the laptop reach the VM.
# Terraform runs the VBoxManage commands to create and delete it.

resource "terraform_data" "vpc" {
  input = {
    name = var.vpc_name
    cidr = var.vpc_cidr
    ip   = var.vm_ip
  }

  # Create the network
  provisioner "local-exec" {
    command = <<-EOT
      VBoxManage natnetwork add --netname ${self.input.name} --network ${self.input.cidr} --enable --dhcp on
      VBoxManage natnetwork modify --netname ${self.input.name} --port-forward-4 "ssh:tcp:[127.0.0.1]:2222:[${self.input.ip}]:22"
      VBoxManage natnetwork modify --netname ${self.input.name} --port-forward-4 "http:tcp:[127.0.0.1]:8081:[${self.input.ip}]:80"
      VBoxManage natnetwork modify --netname ${self.input.name} --port-forward-4 "kubeapi:tcp:[127.0.0.1]:6443:[${self.input.ip}]:6443"
    EOT
  }

  # Delete the network on "terraform destroy"
  provisioner "local-exec" {
    when    = destroy
    command = "VBoxManage natnetwork remove --netname ${self.input.name}"
  }
}
