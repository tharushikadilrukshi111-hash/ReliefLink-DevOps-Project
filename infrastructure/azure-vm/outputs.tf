output "resource_group_name" {
  description = "Existing resource group used by the deployment"
  value       = data.azurerm_resource_group.existing.name
}

output "vm_name" {
  description = "ReliefLink staging virtual machine"
  value       = azurerm_linux_virtual_machine.relieflink.name
}

output "public_ip_address" {
  description = "Authorized SSH access endpoint"
  value       = azurerm_public_ip.relieflink.ip_address
}

output "private_ip_address" {
  description = "Private application VM address"
  value       = azurerm_network_interface.relieflink.private_ip_address
}

output "ssh_command" {
  description = "SSH connection command"
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.relieflink.ip_address}"
}

output "vm_principal_id" {
  description = "Managed identity principal for future registry permissions"
  value       = azurerm_linux_virtual_machine.relieflink.identity[0].principal_id
}

output "application_url" {
  description = "Public ReliefLink application URL"
  value       = "http://${azurerm_public_ip.relieflink.ip_address}"
}

output "admin_username" {
  description = "Linux administrator used by Ansible"
  value       = var.admin_username
}
