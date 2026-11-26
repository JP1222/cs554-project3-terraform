output "hostname" {
  description = "Docker DNS hostname that callers on the same network can use."
  value       = docker_container.redis.name
}

output "port" {
  description = "Private Redis TCP port."
  value       = 6379
}

output "volume_name" {
  description = "Docker volume that Redis uses for persistent data."
  value       = docker_volume.data.name
}
