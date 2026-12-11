variable "location" {
  description = "Azure region for the VPS."
  type        = string
  default     = "southeastasia"
}

variable "resource_group_name" {
  description = "New resource group. Apply does not modify a VM created earlier in the portal."
  type        = string
  default     = "mern-todo-tf"
}

variable "project_name" {
  description = "Prefix for Azure resource names."
  type        = string
  default     = "mern-todo"
}

variable "vm_size" {
  description = "B2s has 2 GB RAM so the full Compose stack (app + Prometheus + Grafana) can stay up."
  type        = string
  default     = "Standard_B2s"
}

variable "admin_username" {
  description = "SSH user Ansible uses."
  type        = string
  default     = "azureuser"
}

variable "ssh_public_key" {
  description = "SSH public key text (the .pub file, not the private .pem)."
  type        = string
}

variable "ssh_source_cidr" {
  description = "Who may open port 22. Tighten this to your public IP when you can."
  type        = string
  default     = "0.0.0.0/0"
}

variable "app_source_cidr" {
  description = "Who may open the app and monitoring ports."
  type        = string
  default     = "0.0.0.0/0"
}

variable "inbound_rules" {
  description = "Ports the security group opens. 27017 stays closed."
  type = list(object({
    name     = string
    port     = number
    priority = number
  }))
  default = [
    { name = "ssh", port = 22, priority = 100 },
    { name = "app", port = 3080, priority = 110 },
    { name = "api", port = 8000, priority = 120 },
    { name = "prometheus", port = 9090, priority = 130 },
    { name = "grafana", port = 3001, priority = 140 },
  ]
}
