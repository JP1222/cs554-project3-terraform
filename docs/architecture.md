# Architecture

```mermaid
flowchart TB
  client["HTTP client on Docker host"]
  subgraph docker["Docker host"]
    subgraph bridge["Project bridge network"]
      api["Exercise 03 API"]
      redis["Redis"]
    end
    volume["Named Docker volume"]
  end
  client -->|Loopback host port to TCP 3000| api
  api -->|Docker DNS and TCP 6379| redis
  redis -->|Append-only files under /data| volume
```

Both containers join a user-defined bridge dedicated to their environment.
The API uses the Redis container's Docker DNS name. Redis has no Docker host
port binding. The API binds to `127.0.0.1` with its environment's chosen port.
The volume belongs to the Redis module and has a separate lifecycle from the
API container.
