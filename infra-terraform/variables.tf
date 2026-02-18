variable "location" {
  type    = string
  default = "eastus"
}

variable "env" {
  type    = string
  default = "dev"
}

variable "resource_group_name" {
  type = string
}

variable "name_prefix" {
  type = string
}

variable "url_list" {
  type    = string
  default = "https://www.microsoft.com,https://learn.microsoft.com"
}

variable "latency_threshold_ms" {
  type    = number
  default = 1500
}

variable "alert_webhook_url" {
  type      = string
  sensitive = true
}
