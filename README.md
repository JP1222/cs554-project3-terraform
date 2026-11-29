# Project 3 · Reproducible Infrastructure with Terraform

Jiapeng Chen · CS 554 Cloud Computing · Fall 2026

Terraform runs the course's existing HTTP API and Redis on one Docker host.
The HTTP API publishes only a loopback port. Redis uses a private network
address and a named volume. See the [architecture diagram](docs/architecture.md)
and the [evidence index](evidence/README.md).

## Results from the Oracle run

The verification ran on an Ubuntu 24.04 ARM64 VM in Oracle Cloud. Terraform and
Docker both ran on that VM. The tools were Terraform 1.10.5, Docker CLI and
Engine 29.1.2, Docker provider 4.6.0, curl 8.5.0, and Python 3.12.3.

| Check | Result |
| --- | --- |
| Dev deploy | Terraform created six resources. Two HTTP requests returned Redis counts of 1 and 2. |
| Port change | Moving from 18083 to 18084 replaced only the API. The old port refused connections. |
| API replacement | The API's local count went from 2 to 1. Redis went from 4 to 5, and the Redis container and volume stayed in place. |
| Drift | After manual API removal, the plan added one container. After apply, the API responded and the next plan showed no changes. |
| Teardown and test | Dev was destroyed before test started on 18085. Each destroy removed six Terraform-managed resources and left an empty state. |

## Prerequisites

- A running Docker Engine or Docker Desktop with a local Unix socket and
  permission to build images and manage containers, networks, and volumes.
- Terraform CLI 1.5 or newer within the 1.x series. The Docker provider
  is pinned to the course starter's version, `4.6.0`.
- Bash, curl, and Python 3 for the verification script.
- Internet for the first provider and image downloads. Free loopback TCP ports
  18083, 18084, and 18085 for the verification run.

Use the [official Terraform installer](https://developer.hashicorp.com/terraform/install)
if the CLI is missing. The test can run directly on Linux or locally on
macOS with Docker Desktop. Run all HTTP tests on the Docker host. No cloud
account or provisioning operation is required.

The `app/` directory is the unchanged [course Project 3 starter application](https://github.com/UAH-Computer-Science/cs454-Course-Exercises/tree/e0410c5199210151d3e538ff93a6e0abd3959a9b/project-3-starter/app),
which packages the Exercise 03 API. Build it locally before the first
Terraform plan. Terraform manages the infrastructure and records both
explicit image tags.

## Run the project

From the project root, run the complete demonstration:

```bash
./scripts/verify.sh
```

It initializes Terraform, runs dev, changes its port, replaces the API,
induces and corrects drift, and destroys dev before running and destroying test.
Each stage records commands and actual output in `evidence/`. It checks that
the named project resources and workspace state are empty before provisioning.
Retain the generated `.terraform.lock.hcl` when preparing the submission.

For a manual walkthrough, run the following in Bash. The provider and Docker
CLI use the same Unix socket. If `DOCKER_HOST` is already set, it must identify
the local daemon you intend to use.

```bash
export DOCKER_HOST="${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}"
unset DOCKER_CONTEXT

docker build -t cs454-project3-api:1.0 ./app
terraform init
terraform fmt -check -recursive
terraform validate
terraform workspace select dev || terraform workspace new dev

terraform plan -var-file=environments/dev.tfvars.example -out=dev.tfplan
terraform apply dev.tfplan
terraform state list
curl --fail --silent --show-error "$(terraform output -raw api_url)/"
curl --fail --silent --show-error "$(terraform output -raw api_url)/"
docker exec "$(terraform output -raw redis_container)" redis-cli GET requests
```

Both HTTP requests should return JSON with a numeric `redisCount` and
`redisError: null`. The counter increments once per request. Docker DNS
resolves `REDIS_HOST` to the Redis container, and the API connects to TCP 6379
inside the bridge network. The API depends on the module's Redis hostname
output. Terraform waits for Redis to pass its `PING` health check before
creating the API, and the HTTP test retries while the API starts.
`docker port "$(terraform output -raw redis_container)"` prints no published port.

| Profile | Workspace | Docker name prefix | API endpoint |
| --- | --- | --- | --- |
| Dev baseline | `dev` | `cs554-dev` | `http://127.0.0.1:18083` |
| Dev after the controlled change | `dev` | `cs554-dev` | `http://127.0.0.1:18084` |
| Test | `test` | `cs554-test` | `http://127.0.0.1:18085` |

Both profiles use the same root configuration and the [Redis module](modules/redis/README.md).
The sample variable files are safe to track and load explicitly using
`-var-file`. The Docker name prefix comes from `stack_name` and
the published port comes from `host_port`. The `api_image` input selects the
local image tag, and `terraform output -raw api_url` prints the active URL.

## Controlled port change and API replacement

```bash
changed=(-var-file=environments/dev.tfvars.example -var=host_port=18084)
terraform plan -no-color "${changed[@]}" -out=port.tfplan
terraform apply port.tfplan
curl --fail --silent --show-error "$(terraform output -raw api_url)/"

terraform plan "${changed[@]}" -replace=docker_container.api -out=replace.tfplan
terraform apply replace.tfplan
curl --fail --silent --show-error "$(terraform output -raw api_url)/"
```

Docker establishes published ports at container creation, so the expected port
plan replaces just the API container. An explicit `-replace` then demonstrates
the same API lifecycle while keeping the port fixed. The script checks that
the API container ID changes, the API's in-memory `localCount` restarts at 1,
and the next `redisCount` equals the previous count plus one. The unchanged
Redis container ID and volume creation timestamp show that the datastore and
its mount survived.

To test **Redis-container durability**, record `redis-cli GET requests` and
confirm the append-only file is up to date. Replace
`module.redis.docker_container.redis` while retaining
`module.redis.docker_volume.data`. Confirm a new Redis container ID, the same
volume, and the same `GET requests` result immediately after Redis is healthy.
Then send one HTTP request and check that it increments the saved count. This
tests Redis reading the AOF from disk after a Redis container replacement.

## State and drift

Configuration declares the desired resources and their relationships. State
records which Docker objects Terraform associates with each resource address.
A provisioned workspace owns:

- `docker_network.private`
- `docker_image.api`
- `docker_container.api`
- `module.redis.docker_image.redis`
- `module.redis.docker_volume.data`
- `module.redis.docker_container.redis`

The drift experiment removes only the disposable dev API with
`docker rm -f cs554-dev-api`. Its Terraform state entry is still present
until Terraform reconciles it. The expected normal plan refreshes Docker,
finds the missing object, and proposes one API creation. Applying that plan
restores the endpoint. The script compares the observed change set against
that expectation, checks that Redis kept its container ID, and runs a final
no-change plan. If a manual modification is intentional, review and change the
configuration so the next plan reflects the new desired behavior.

Local workspaces maintain separate state for dev and test. Select the matching
workspace and variable file before every operation. Workspaces share one
Docker daemon, so unique resource names and host ports still matter. State,
binary plans, and container environments can expose secrets even when an
output is marked sensitive. Keep those files private, never commit real
credentials, and use a secret manager with narrowly scoped permissions for
production. A team using shared infrastructure should use a backend with
locking, encryption, and access controls, review plans, and serialize applies
against an environment. This local exercise uses no remote backend.

## Teardown and test profile

From the dev workspace, use the same profile and port override that were last
applied. Omit the port override if dev still uses the baseline port.

```bash
terraform workspace select dev
terraform destroy -var-file=environments/dev.tfvars.example -var=host_port=18084
terraform state list

terraform workspace select test || terraform workspace new test
terraform plan -var-file=environments/test.tfvars.example -out=test.tfplan
terraform apply test.tfplan
curl --fail --silent --show-error "$(terraform output -raw api_url)/"
terraform destroy -var-file=environments/test.tfvars.example
terraform state list
terraform workspace select default
```

Destroy removes both containers, the bridge network, and the Redis volume,
including the sample counts. Cached API and Redis images stay in Docker
because their image resources set `keep_locally = true`. The verification
script checks actual Docker inventory and endpoint connection refusal after
teardown. If a run stops early, select the affected workspace and run the
appropriate destroy command above before retrying. Remove any local
`*.tfplan` files once finished.

## Terraform and Docker Compose

Both tools describe containers, networking, ports, and volumes. Compose is
convenient for running an application stack with `docker compose up` and
tearing it down with `docker compose down`. Its project naming keeps each
application's resources grouped, and named volumes remain until explicitly
removed with `down -v` or another volume removal command.

Terraform links Docker resource identities to state addresses and previews
the changes it proposes before applying them. That makes replacement and
drift visible and supports the same plan/apply workflow across different
providers. Terraform destroy removes the Redis volume in this project
because the volume is an explicit resource in the managed configuration.

## Corresponding cloud services

| Local concept | AWS example | Azure example |
| --- | --- | --- |
| API and Redis container workloads | Amazon ECS services on AWS Fargate | Azure Container Apps in one environment |
| Private network and service discovery | VPC private subnets, security groups, and AWS Cloud Map | VNet-integrated Container Apps environment with internal Redis TCP ingress |
| Persistent Redis data | Amazon EFS volume mounted at `/data` | Azure Files volume mounted at `/data` |
| Client-facing HTTP endpoint | Application Load Balancer routes to the API service | Container Apps external HTTPS ingress routes to the API |

These are conceptual mappings for a single Redis replica. Production
deployments would need to account for security, backups, availability, and
storage behavior, including Redis AOF requirements. [AWS ECS load balancing](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/service-load-balancing.html) ·
[AWS ECS storage](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/efs-volumes.html) ·
[Azure Container Apps ingress](https://learn.microsoft.com/azure/container-apps/ingress-overview) ·
[Azure Container Apps storage](https://learn.microsoft.com/azure/container-apps/storage-mounts)
