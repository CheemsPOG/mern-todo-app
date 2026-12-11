output "public_ip" {
  description = "Put this value in ansible/inventory/hosts.ini as ansible_host."
  value       = azurerm_public_ip.main.ip_address
}

output "ssh_command" {
  description = "SSH command for the new VPS."
  value       = "ssh -i <private-key.pem> ${var.admin_username}@${azurerm_public_ip.main.ip_address}"
}

output "deploy_url" {
  description = "Public todo app. No domain or HTTPS is required."
  value       = "http://${azurerm_public_ip.main.ip_address}:3080"
}

output "monitoring_urls" {
  value = {
    api        = "http://${azurerm_public_ip.main.ip_address}:8000/health"
    prometheus = "http://${azurerm_public_ip.main.ip_address}:9090"
    grafana    = "http://${azurerm_public_ip.main.ip_address}:3001"
  }
}
