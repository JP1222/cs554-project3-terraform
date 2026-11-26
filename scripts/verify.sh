#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
export TF_IN_AUTOMATION=1
for tool in terraform docker curl python3; do
  command -v "$tool" >/dev/null || { printf 'Required command: %s\n' "$tool" >&2; exit 1; }
done

# Both Docker and Terraform should address the daemon on this host.
export DOCKER_HOST="${DOCKER_HOST:-$(docker context inspect --format '{{.Endpoints.docker.Host}}')}"
unset DOCKER_CONTEXT
case "$DOCKER_HOST" in
  unix://*) ;;
  *) printf 'Run on the Docker host with a local Unix socket.\n' >&2; exit 1 ;;
esac

mkdir -p evidence
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
trap 'printf "\nVerification stopped. See the latest log in evidence/. Cleanup commands are in README.md.\n" >&2' ERR

run() {
  printf '\n$'
  printf ' %q' "$@"
  printf '\n'
  "$@"
}

workspace() {
  if ! run terraform workspace select "$1"; then
    run terraform workspace new "$1"
  fi
}

assert_empty_state() {
  local state status=0
  printf '\n$ terraform state list\n'
  state=$(terraform state list 2>&1) || status=$?
  if [[ "$status" -ne 0 && "$state" == *"No state file was found"* ]]; then
    printf 'This workspace has no state file yet.\n'
    return 0
  fi
  [[ -z "$state" ]] || { printf 'Expected empty state, found:\n%s\n' "$state" >&2; return 1; }
  [[ "$status" -eq 0 ]]
}

apply_plan() {
  local plan="$scratch/next.tfplan"
  run terraform plan -input=false -no-color -out="$plan" "$@"
  run terraform apply -input=false -no-color "$plan"
}

apply_api_change() {
  local actions=$1 plan="$scratch/api-change.tfplan"
  shift
  run terraform plan -input=false -no-color -out="$plan" "$@"
  terraform show -json "$plan" | python3 -c '
import json, sys
changes = {
    resource["address"]: resource["change"]["actions"]
    for resource in json.load(sys.stdin)["resource_changes"]
    if resource["change"]["actions"] != ["no-op"]
}
print("Observed resource changes:", changes)
assert changes == {"docker_container.api": sys.argv[1].split(",")}, changes
' "$actions"
  run terraform apply -input=false -no-color "$plan"
}

http_request() {
  local endpoint=$1 output=$2
  run curl --fail --silent --show-error --noproxy '*' --retry 20 --retry-connrefused \
    --retry-delay 1 --max-time 5 --output "$output" "$endpoint/"
  cat "$output"
  printf '\n'
}

assert_counts() {
  run python3 - "$@" <<'PY'
import json
import sys
from pathlib import Path

before = json.loads(Path(sys.argv[1]).read_text())
assert before["redisError"] is None and before["redisCount"] > 0, before
assert before["localCount"] > 0, before
if len(sys.argv) == 2:
    print("HTTP request successfully incremented the Redis counter.")
else:
    after = json.loads(Path(sys.argv[2]).read_text())
    assert after["redisError"] is None, after
    assert after["redisCount"] == before["redisCount"] + 1, (before, after)
    if sys.argv[3] == "replacement":
        assert after["hostname"] != before["hostname"], (before, after)
        assert after["localCount"] == 1, after
    else:
        assert after["localCount"] == before["localCount"] + 1, (before, after)
    print("Counter and container assertions passed.")
PY
}

assert_no_changes() {
  run terraform plan -input=false -no-color -detailed-exitcode "$@"
}

assert_unreachable() {
  local endpoint=$1
  local curl_status=0
  run curl --fail --silent --show-error --noproxy '*' --max-time 3 "$endpoint/" || curl_status=$?
  [[ "$curl_status" -eq 7 ]] || {
    printf 'Expected connection refusal for %s, got curl exit %s\n' "$endpoint" "$curl_status" >&2
    return 1
  }
}

assert_redis_private() {
  local published
  published=$(docker port "$1")
  run docker port "$1"
  [[ -z "$published" ]] || { printf 'Redis unexpectedly published a port.\n' >&2; return 1; }
}

assert_removed() {
  local name=$1
  assert_empty_state
  run docker ps -a --filter "name=^${name}-(api|redis)$" --format '{{.Names}}'
  run docker network ls --filter "name=^${name}-private$" --format '{{.Name}}'
  run docker volume ls --filter "name=^${name}-redis-data$" --format '{{.Name}}'
  local containers network volumes
  containers=$(docker ps -a --format '{{.Names}}')
  network=$(docker network ls --format '{{.Name}}')
  volumes=$(docker volume ls --format '{{.Name}}')
  if grep -Fxq -e "${name}-api" -e "${name}-redis" <<< "$containers" ||
     grep -Fxq "${name}-private" <<< "$network" ||
     grep -Fxq "${name}-redis-data" <<< "$volumes"; then
    printf 'Project-owned resources are still present.\n' >&2
    return 1
  fi
  printf 'Verified that both containers, the private network, and the Redis volume are absent.\n'
}

dev=(-var-file=environments/dev.tfvars.example)
changed=("${dev[@]}" -var=host_port=18084)
test=(-var-file=environments/test.tfvars.example)

{
  run date -u
  run uname -sm
  run terraform version
  run docker version --format 'Client {{.Client.Version}} | Engine {{.Server.Version}}'
  run curl --version
  run python3 --version
  run docker build -t cs454-project3-api:1.0 ./app
  run terraform init -input=false -no-color
  run terraform fmt -check -recursive
  run terraform validate -no-color
} 2>&1 | tee evidence/01-setup.txt

{
  workspace dev
  assert_removed cs554-dev
  apply_plan "${dev[@]}"
  run terraform output -no-color
  run terraform state list
  run docker network inspect --format '{{.Driver}} {{range .Containers}}{{.Name}} {{end}}' cs554-dev-private

  dev_url=$(terraform output -raw api_url)
  redis=$(terraform output -raw redis_container)
  http_request "$dev_url" "$scratch/dev-first.json"
  http_request "$dev_url" "$scratch/dev-second.json"
  assert_counts "$scratch/dev-first.json" "$scratch/dev-second.json" consecutive
  run docker exec "$redis" redis-cli GET requests
  run docker inspect --format '{{range .Mounts}}{{.Name}} -> {{.Destination}}{{println}}{{end}}' "$redis"
  assert_redis_private "$redis"
} 2>&1 | tee evidence/02-dev-deploy.txt

{
  workspace dev
  dev_url=$(terraform output -raw api_url)
  printf 'Expected: changing the published port replaces the API container only.\n'
  apply_api_change delete,create "${changed[@]}"
  new_url=$(terraform output -raw api_url)
  run terraform output -raw api_url
  printf '\n'
  [[ "$new_url" == "http://127.0.0.1:18084" ]]
  assert_unreachable "$dev_url"
  http_request "$new_url" "$scratch/after-port.json"
  assert_counts "$scratch/after-port.json"
} 2>&1 | tee evidence/03-port-change.txt

{
  workspace dev
  api=$(terraform output -raw api_container)
  redis=$(terraform output -raw redis_container)
  volume=$(terraform output -raw redis_volume)
  url=$(terraform output -raw api_url)
  api_id=$(docker inspect --format '{{.Id}}' "$api")
  redis_id=$(docker inspect --format '{{.Id}}' "$redis")
  volume_created=$(docker volume inspect --format '{{.CreatedAt}} {{.Name}}' "$volume")

  http_request "$url" "$scratch/before-replace.json"
  run docker exec "$redis" redis-cli GET requests
  apply_api_change delete,create "${changed[@]}" -replace=docker_container.api
  http_request "$url" "$scratch/after-replace.json"
  run docker exec "$redis" redis-cli GET requests

  api_after=$(docker inspect --format '{{.Id}}' "$api")
  redis_after=$(docker inspect --format '{{.Id}}' "$redis")
  volume_after=$(docker volume inspect --format '{{.CreatedAt}} {{.Name}}' "$volume")
  printf 'API container ID before and after\n%s\n%s\n' "$api_id" "$api_after"
  printf 'Redis container ID before and after\n%s\n%s\n' "$redis_id" "$redis_after"
  printf 'Redis volume creation and name before and after\n%s\n%s\n' "$volume_created" "$volume_after"
  [[ "$api_after" != "$api_id" && "$redis_after" == "$redis_id" && "$volume_after" == "$volume_created" ]]
  assert_counts "$scratch/before-replace.json" "$scratch/after-replace.json" replacement
} 2>&1 | tee evidence/04-api-replacement.txt

{
  workspace dev
  api=$(terraform output -raw api_container)
  redis=$(terraform output -raw redis_container)
  url=$(terraform output -raw api_url)
  redis_id=$(docker inspect --format '{{.Id}}' "$redis")

  printf 'Expected baseline: no changes.\n'
  assert_no_changes "${changed[@]}"

  printf 'Drift: remove only the disposable dev API container outside Terraform.\n'
  run docker rm -f "$api"
  run terraform state list
  assert_unreachable "$url"

  printf 'Expected reconciliation: create one API container; leave Redis intact.\n'
  apply_api_change create "${changed[@]}"
  http_request "$url" "$scratch/after-drift.json"
  assert_counts "$scratch/after-drift.json"
  [[ "$(docker inspect --format '{{.Id}}' "$redis")" == "$redis_id" ]]
  assert_no_changes "${changed[@]}"
} 2>&1 | tee evidence/05-drift.txt

{
  workspace dev
  run terraform destroy -auto-approve -input=false -no-color "${changed[@]}"
  assert_removed cs554-dev
  assert_unreachable http://127.0.0.1:18084

  workspace test
  assert_removed cs554-test
  apply_plan "${test[@]}"
  run terraform output -no-color
  run terraform state list
  url=$(terraform output -raw api_url)
  redis=$(terraform output -raw redis_container)
  [[ "$url" == "http://127.0.0.1:18085" && "$redis" == "cs554-test-redis" ]]
  http_request "$url" "$scratch/test-first.json"
  assert_counts "$scratch/test-first.json"
  assert_redis_private "$redis"

  run terraform destroy -auto-approve -input=false -no-color "${test[@]}"
  assert_removed cs554-test
  assert_unreachable "$url"

  run terraform workspace select default
  printf 'Verification completed. The dev and test resources were destroyed.\n'
} 2>&1 | tee evidence/06-teardown-and-test.txt
