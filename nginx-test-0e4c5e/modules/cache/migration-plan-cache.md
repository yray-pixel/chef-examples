---
source-path: cookbooks/cache
---

# Migration Plan: cache

**TLDR**: The reachable recipe configures a Redis server entry for port `6379`, creates `/var/log/redis`, and includes Memcached and Redis dependency recipes. The dependency recipe files are not present in the supplied execution tree, so their package installation and service behavior cannot be confirmed. The recipe also contains a Redis configuration `ruby_block`, but its file checks and line-removal behavior are unverified against the available analysis.

## Service Type and Instances

**Service Type**: Cache

**Configured Instances**:

- **Redis on port 6379**: Redis server configuration with password authentication.
  - Location/Path: `/etc/redis/6379.conf` is identified in the original plan but is unverified against the available analysis.
  - Port/Socket: TCP port `6379`; bind address and Unix socket are not specified.
  - Key Config: The recipe-time server entry sets `port` to `'6379'`, configures `requirepass` with a hardcoded value (omitted), and sets `replicaservestaledata` to `nil`.
- **Memcached**: The recipe includes the `memcached` recipe but does not configure a Memcached instance directly. Its port and configuration are unavailable from the supplied execution tree.

## File Structure

Only the selected cookbook’s reachable recipe file is present in the supplied directory listing. Dependency recipe files, providers, templates, and deployed static files are not listed or included here.

```text
Recipes:
cookbooks/cache/recipes/default.rb

Providers:

Templates:

Attributes:

Files:
No static files deployed by this cookbook are identified.
```

## Attributes

### Default-level

- No effective cookbook attribute files or effective cookbook attribute values are identified in the available analysis.
- The recipe makes a recipe-time write to `node.default['redisio']['servers']`; this is not mapped to an Ansible `defaults/main.yml` value. The write and its source are documented under Module Explanation.
- Reset notes: No attribute reset is identified.

### Override-level

- No override-level attributes are identified.
- Reset notes: No attribute reset is identified.

## Module Explanation

The cookbook performs operations in this order:

1. **default** (`cookbooks/cache/recipes/default.rb`):
   - Includes the `memcached` recipe. Its file is not present in the supplied execution tree, so its resources and effects are unknown.
   - Assigns `node.default['redisio']['servers']` a Redis server entry:
     - **Redis server on port `6379`**: `port` is `'6379'`, `requirepass` is hardcoded in the recipe (value omitted), and `replicaservestaledata` is `nil`.
     - Source file: `cookbooks/cache/recipes/default.rb`.
     - Chef precedence: recipe-time `default`.
   - Declares one `directory` resource for `/var/log/redis`. Its mode, owner, group, and recursive setting are unverified against the available analysis.
   - Includes the `redisio` recipe. Its file is not present in the supplied execution tree, so its resources and effects are unknown.
   - Declares `ruby_block[fix_redis_config]`. The block’s file checks and line-removal patterns are unverified against the available analysis.
   - Includes `redisio::enable`. Its file is not present in the supplied execution tree, so service-enabling behavior cannot be confirmed.
   - Resources identified in the available analysis: `directory` (1), `ruby_block` (1). No service restart or reload notification is identified.

   **Execution order:** `memcached` include → Redis server attribute assignment → `/var/log/redis` directory → `redisio` include → `fix_redis_config` Ruby block → `redisio::enable` include.

## Dependencies

**External cookbook dependencies**:
- `memcached`, version constraint `~> 6.0`
- `redisio`, no version constraint specified

**System package dependencies**: Not determinable from the selected cookbook’s reachable recipe content. The included dependency recipe files are not present in the supplied execution tree.

**Service dependencies**: Redis is the intended service, but the exact service name and whether it is enabled or started are unconfirmed because the `redisio` and `redisio::enable` recipe files are unavailable. Memcached behavior is likewise unconfirmed.

## Credentials

**Detection Summary**: 1 credential detected in 1 file.

**Source**:
  - **Provider**: Internal / hardcoded in cookbook code
  - **URL**: None detected
  - **Path**: No external secret-store path detected

### Redis authentication password
- **Variable(s)**: `node.default['redisio']['servers']` entry field `requirepass`
- **Inputs**: `node.default['redisio']['servers']` contains a server entry with `port` set to `'6379'`, `requirepass` set to a hardcoded value (omitted), and `replicaservestaledata` set to `nil`.
- **Source file(s)**: Defined and consumed in `cookbooks/cache/recipes/default.rb`.
- **Current storage**: Hardcoded in a recipe attribute assignment.
- **Usage context**: Configures password authentication for the Redis server on port `6379`.
- **Secret-store authentication**: None detected. The cookbook does not retrieve this credential from a secret store.

No data bag, Chef Vault, CyberArk, Conjur, environment-variable secret, TLS certificate, or database connection credential usage is identified in the reachable cookbook flow.

## Checks for the Migration

**Files to verify**:
- `cookbooks/cache/recipes/default.rb`
- `/var/log/redis`
- `/etc/redis/6379.conf` (identified in the original plan; its use and modification by the Ruby block are unverified against the available analysis)

**Service endpoints to check**:
- Redis on port `6379`
- Bind address: Not specified
- Unix socket: Not specified
- Memcached endpoint: Not specified by the selected cookbook’s reachable recipe content

**Templates rendered**: None identified (0).

## Pre-flight checks:

```bash
# Check for Redis-related service units; the exact service name is not established
systemctl list-units --type=service --all | grep -i redis

# Check whether Redis is listening on the configured port
ss -ltnp | grep ':6379'

# Check Redis authentication and connectivity.
# Supply REDIS_PASSWORD through an approved secret mechanism; do not put its value in the command line.
REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli -p 6379 PING
# Expected: PONG

# Verify Redis responds to an INFO request
REDISCLI_AUTH="$REDIS_PASSWORD" redis-cli -p 6379 INFO server

# Verify the log directory exists; its expected ownership and mode are unverified
stat -c '%a %U:%G %n' /var/log/redis

# Check whether the Redis configuration path identified in the original plan exists
test -f /etc/redis/6379.conf

# Inspect Redis logs using the service's actual log configuration
journalctl --since '30 minutes ago' | grep -i redis
```

The supplied cookbook data does not establish the Redis service unit name, log file path, Memcached port, or Memcached service status. Confirm these details from the installed dependency cookbooks and target host before adding service-specific checks.