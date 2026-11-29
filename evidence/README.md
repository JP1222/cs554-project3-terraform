# Verification evidence

The transcripts are from a complete run on Oracle on November 28, 2026
(Central Time). The screenshots show excerpts opened in a macOS Terminal window
over SSH. The full commands and output are in the transcripts.

| Transcript | Screenshot | What it records |
| --- | --- | --- |
| [Setup](01-setup.txt) | [PNG](screenshots/01-setup.png) | Tool versions, image build, Terraform initialization, formatting check, and validation |
| [Dev deploy](02-dev-deploy.txt) | [PNG](screenshots/02-dev-deploy.png) | Initial plan and apply, HTTP counter increments, state list, and Redis volume and port checks |
| [Port change](03-port-change.txt) | [PNG](screenshots/03-port-change.png) | API replacement after the port change from 18083 to 18084, plus endpoint checks |
| [API replacement](04-api-replacement.txt) | [PNG](screenshots/04-api-replacement.png) | Redis counter continuity and unchanged Redis container and volume |
| [Drift](05-drift.txt) | [PNG](screenshots/05-drift.png) | Baseline plan, manual API deletion, recovery, and clean follow-up plan |
| [Teardown and test](06-teardown-and-test.txt) | [PNG](screenshots/06-teardown-and-test.png) | Dev cleanup, separate test workspace and endpoint, and test cleanup |

Run `./scripts/verify.sh` from the repository root to regenerate the
transcripts. See the [README](../README.md) for prerequisites and manual steps.
