# Redis module

The module starts one Redis container with append-only persistence on a named
volume mounted at `/data`. It waits for `redis-cli ping` to pass before reporting
the container ready. The caller supplies a user-defined network shared with its
client. Redis listens on Docker TCP port 6379 without a host port mapping.

| Input | Meaning |
| --- | --- |
| `name` | Unique container name and Docker DNS hostname |
| `network_name` | Name of the caller-created Docker network |
| `image` | Redis image tag, with `redis:7.4.2-alpine` as the default |

| Output | Meaning |
| --- | --- |
| `hostname` | Redis hostname for clients on the same Docker network |
| `port` | Redis TCP port, 6379 |
| `volume_name` | Name of the managed volume mounted at `/data` |

Destroying the module removes the container and volume, including stored
data. The image stays cached in Docker.
