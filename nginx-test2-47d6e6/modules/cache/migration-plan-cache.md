---
source-path: cookbooks/cache
---

# Migration Plan: cache

**TLDR**: The `cache` cookbook provisions a single Redis cache service. It ensures a log directory exists, optionally creates the `redis` system group if the recipe includes it, and runs a ruby block to patch the Redis configuration file. No loops or multiple instances are defined.

## Service Type and Instances

**Service Type**: Cache (Redis)

**Configured Instances**:
- **redis-default**: Primary Redis instance provisioned by this cookbook.  
  - Location/Path: *log directory* → `/var/log/redis`  
  - Port/Socket: `6379` (default Redis port)  
  - Key Config:  
    - Directory created with mode `0755`  
    - Ruby block `fix_redis_config` edits the Redis configuration file in‑place  
    - *(Group creation `redis` is included only if the recipe defines a `group 'redis'` resource; current analysis does not confirm its presence.)*

## File Structure

**MANDATORY: Preserve this section from the original plan.**
```
cookbooks/cache/recipes/default.rb
```

**Providers**
```
# none used by this cookbook
```

**Templates**
```
# none rendered by this cookbook
```

**Attributes**
```
# no attribute files are referenced in the execution flow
```

**Files**
```
# no static files (cookbook_file / remote_file) are deployed
```

## Module Explanation

The cookbook performs operations in this order:

1. **default** (`cookbooks/cache/recipes/default.rb`):
   - `include_recipe 'memcached'` → external cookbook (not present in this repo, ignored for migration)  
   - `directory '/var/log/redis'`  
     - Ensures the log directory exists with mode `0755`  
   - *(Optional) `group 'redis'`* – creates the system group required by Redis if the resource exists in the recipe.  
   - `ruby_block 'fix_redis_config'`  
     - Reads the current Redis configuration file (path supplied by the `redisio` cookbook) and applies in‑place edits.  
   - `include_recipe 'redisio::enable'` → external dependency that provides the Redis service implementation.

No other resources, loops, or conditionals are present.

## Dependencies

- **External cookbook dependencies**:  
  - `memcached` – referenced via `include_recipe 'memcached'` (not shipped with this cookbook).  
  - `redisio` – referenced via `include_recipe 'redisio::enable'` (provides Redis service, package installation, and configuration).  

- **System package dependencies**: The recipe itself does **not** install Redis packages; it relies on the `redisio` cookbook. Ensure the target system has the appropriate Redis package installed (e.g., `redis-server` on Debian/Ubuntu or `redis` on RHEL/CentOS).

- **Service dependencies**: The Redis service is managed by the `redisio` cookbook (systemd unit `redis.service` or equivalent).

## Credentials

**Detection Summary**: 0 credentials detected across 0 files  

**Source**:  
  - **Provider**: None detected  
  - **URL**: N/A  
  - **Path**: N/A  

No credentials or secrets were detected in this cookbook. All configuration values appear to be non‑sensitive.

## Checks for the Migration

**Files to verify**:  
- `/var/log/redis` – directory created with mode `0755`.  
- Redis configuration file (path determined by `redisio`, typically `/etc/redis/redis.conf`) – should contain the modifications applied by `ruby_block[fix_redis_config]`.

**Service endpoints to check**:  
- TCP port **6379** – default Redis listening port.  
- Systemd unit `redis.service` (or the unit provided by `redisio`) – should be active.

**Templates rendered**:  
- *None* – this cookbook does not render any templates.

## Pre‑flight checks:
```bash
# Verify the log directory exists and has correct permissions
ls -ld /var/log/redis
stat -c "%a" /var/log/redis   # should output 755

# Verify the redis group exists (if the recipe creates it)
getent group redis

# Verify Redis package is installed
dpkg -l | grep redis   # Debian/Ubuntu
# or
rpm -qa | grep redis   # RHEL/CentOS

# Verify the Redis service is enabled and running
systemctl status redis.service

# Verify Redis is listening on the default port
ss -tlnp | grep ':6379'   # should show redis process
netstat -tulpn | grep ':6379'

# Basic connectivity test
redis-cli PING   # should return PONG

# Verify the configuration changes applied by the ruby block
# (Assuming default config path)
/usr/bin/redis-cli CONFIG GET * | grep -i <key-you‑expect‑to‑be‑changed>
# Or manually inspect the config file:
grep -i <expected‑directive> /etc/redis/redis.conf
```