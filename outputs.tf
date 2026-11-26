output "api_url" {
  description = "HTTP endpoint on the Docker host."
  value       = "http://127.0.0.1:${docker_container.api.ports[0].external}"
}

output "api_container" {
  description = "Name of the exercise API container."
  value       = docker_container.api.name
}

output "redis_container" {
  description = "Name of the Redis container on the Docker bridge."
  value       = module.redis.hostname
}

output "redis_volume" {
  description = "Docker volume mounted at /data in the Redis container."
  value       = module.redis.volume_name
}
