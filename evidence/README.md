# Verification evidence

Run `./scripts/verify.sh` from the repository root to regenerate these
plain-text command transcripts. See the [setup and teardown guide](../README.md)
for the exact commands and prerequisites.

| Transcript | What it records |
| --- | --- |
| `01-setup.txt` | Tool versions, image build, Terraform initialization, formatting check, and validation |
| `02-dev-deploy.txt` | Initial plan and apply, HTTP counter increments, Terraform state list, and Redis mount and port inspection |
| `03-port-change.txt` | Plan and apply for the loopback port change from 18083 to 18084, then endpoint verification |
| `04-api-replacement.txt` | Explicit API replacement, Redis counter continuity, and unchanged Redis container and volume |
| `05-drift.txt` | Baseline plan, API deletion outside Terraform, observed change set, restored endpoint, and clean follow-up plan |
| `06-teardown-and-test.txt` | Dev cleanup, separate test workspace and endpoint, test cleanup, and endpoint checks |
