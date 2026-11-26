variable "stack_name" {
  description = "Prefix for the Docker network, containers, and Redis volume."
  type        = string
  default     = "cs554-dev"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,30}$", var.stack_name))
    error_message = "Use 1 to 31 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "host_port" {
  description = "Unprivileged loopback TCP port for the HTTP API."
  type        = number
  default     = 18083

  validation {
    condition     = var.host_port >= 1024 && var.host_port <= 65535 && floor(var.host_port) == var.host_port
    error_message = "host_port must be a whole number between 1024 and 65535."
  }
}

variable "api_image" {
  description = "Explicitly tagged image built locally from the unchanged course application."
  type        = string
  default     = "cs454-project3-api:1.0"

  validation {
    condition     = can(regex(":[^/:]+$", var.api_image)) && !endswith(var.api_image, ":latest")
    error_message = "Specify an explicit API image tag other than latest."
  }
}
