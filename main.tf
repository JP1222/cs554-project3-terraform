resource "docker_network" "private" {
  name   = "${var.stack_name}-private"
  driver = "bridge"
}

module "redis" {
  source = "./modules/redis"

  name         = "${var.stack_name}-redis"
  network_name = docker_network.private.name
}

resource "docker_image" "api" {
  name         = var.api_image
  keep_locally = true
}

resource "docker_container" "api" {
  name  = "${var.stack_name}-api"
  image = docker_image.api.image_id

  env = [
    "REDIS_HOST=${module.redis.hostname}",
    "REDIS_PORT=${module.redis.port}",
    "SERVICE_NAME=${var.stack_name}-api",
  ]

  networks_advanced {
    name = docker_network.private.name
  }

  ports {
    internal = 3000
    external = var.host_port
    ip       = "127.0.0.1"
  }
}
