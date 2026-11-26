variable "name" {
  description = "Redis container name and DNS hostname on the configured Docker network."
  type        = string
}

variable "network_name" {
  description = "Name of the user-defined Docker network to join."
  type        = string
}

variable "image" {
  description = "Tagged Redis Docker image to use."
  type        = string
  default     = "redis:7.4.2-alpine"
}
