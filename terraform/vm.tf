# The virtual machine (like an EC2 instance).

# 1. Download the Ubuntu image once and unpack it into .cache/
resource "terraform_data" "image" {
  input = var.box_url

  provisioner "local-exec" {
    command = <<-EOT
      mkdir -p .cache/box
      [ -f .cache/box/box.ovf ] || (curl -L -o .cache/ubuntu.box "${self.input}" && tar -xf .cache/ubuntu.box -C .cache/box)
    EOT
  }
}

# 2. Create the VM from the image, attach it to the network and start it
resource "terraform_data" "vm" {
  depends_on = [terraform_data.vpc, terraform_data.image]

  input = {
    name   = var.vm_name
    cpus   = var.vm_cpus
    memory = var.vm_memory_mb
    vpc    = var.vpc_name
  }

  provisioner "local-exec" {
    command = <<-EOT
      VBoxManage import .cache/box/box.ovf --vsys 0 --vmname ${self.input.name} --cpus ${self.input.cpus} --memory ${self.input.memory}
      VBoxManage modifyvm ${self.input.name} --nic1 natnetwork --nat-network1 ${self.input.vpc}
      VBoxManage startvm ${self.input.name} --type headless
    EOT
  }

  # Stop and delete the VM on "terraform destroy"
  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      VBoxManage controlvm ${self.input.name} poweroff || true
      sleep 3
      VBoxManage unregistervm ${self.input.name} --delete
    EOT
  }
}
