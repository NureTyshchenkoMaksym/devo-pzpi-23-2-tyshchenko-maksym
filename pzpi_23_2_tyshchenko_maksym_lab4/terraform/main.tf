terraform {
  required_version = ">= 1.4.0, < 2.0.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "retro_garage" {
  name = "retro-garage-lab4-net"
}

resource "docker_image" "nginx" {
  name         = "nginx:alpine"
  keep_locally = true
}

resource "docker_container" "nginx" {
  name  = "terraform-managed-nginx"
  image = docker_image.nginx.image_id

  networks_advanced {
    name = docker_network.retro_garage.name
  }

  ports {
    internal = 80
    external = 8082
    ip       = "127.0.0.1"
  }
}

output "nginx_url" {
  value = "http://127.0.0.1:8082"
}
