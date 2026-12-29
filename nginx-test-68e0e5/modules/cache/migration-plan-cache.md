---
source-path: cookbooks/cache
---

# Migration Plan: cache

**TLDR**: This cookbook provisions a single Redis instance (port 6379) with a hard‑coded password defined in an attribute. It ensures the log directory exists and runs a `ruby_block` to patch the Redis configuration file. The actual Redis installation, configuration template, and service management are provided by external `redisio` and `memcached` cookbooks.

## Service Type and Instances

**Service Type**: Cache (Redis)

**Configured Instances**:
- **redis-server-1**: Primary Redis instance
  - Port/Socket: 6379/tcp
  - Key Config:
    - `requirepass` – hard‑coded credential (see Credentials section)
    - `replicaservestaledata`: none
    - Log Directory: `/var/log/redis`

## File Structure

**MANDATORY: Preserve this section from the original plan.**

**Recipes**
```
cookbooks/cache/recipes/default.rb
```

**Providers**
```
# No providers are defined in this cookbook.
```

**Templates**
```
# No templates are rendered by this cookbook directly.
```

**Attributes**
```
# The attribute is set inline in the default recipe (see execution tree).
# If an attributes/default.rb file exists in the repository it would contain the same default value.
```

**Files**
```
# No static files are deployed by this cookbook (no cookbook_file or remote_file resources).
```

## Attributes

| Attribute Path                              | Resolved Value                                                                                 | Precedence | Source File                                                   |
|--------------------------------------------|--------------------------------------------------------------------------------------------------|------------|--------------------------------------------------------------|
| `node['redisio']['servers']`               | `[ { 'port' => '6379', 'requirepass' => '<redacted>', 'replicaservestaledata' => nil } ]`      | default    | `cookbooks/cache/recipes/default.rb` (inline assignment)   |

## Module Explanation

The cookbook performs its actions in the following order:

1. **default** (`cookbooks/cache/recipes/default.rb`):
   - **Attribute Assignment** (default precedence)  
     ```ruby
     node.default['redisio']['servers'] = [
       {
         'port' => '6379',
         'requirepass' => '<redacted>',   # hard‑coded password
         'replicaservestaledata' => nil
       }
     ]
     ```
   - **Resources**
     1. `directory '/var/log/redis'` – creates the log directory (mode/owner not explicitly set in the recipe).
     2. `ruby_block 'fix_redis_config'` – patches the Redis configuration file in‑place.

No `group` resource is defined in this cookbook; any required system group is expected to be created by the external `redisio` dependency.

## Dependencies

**External cookbook dependencies**
- `memcached`
- `redisio`
- `redisio::enable`

**System package dependencies**
- `redis-server` (provided by the `redisio` role)
- `memcached` (provided by the `memcached` role, if used)

**Service dependencies**
- The Redis service itself, managed by the `redisio` role.

## Credentials

**Detection Summary**: 1 credential detected across 1 file.

**Source**
- **Provider**: None (hard‑coded in the cookbook)
- **URL**: N/A
- **Path**: N/A

### Redis password
- **Variable(s)**: `node['redisio']['servers'][0]['requirepass']`
- **Inputs**: Hard‑coded plain‑text value in the attribute assignment (`cookbooks/cache/recipes/default.rb`).
- **Source file(s)**: `cookbooks/cache/recipes/default.rb`
- **Current storage**: Plain text in attribute (not encrypted).
- **Usage context**: Consumed by the external `redisio` cookbook to populate the `requirepass` directive in `redis.conf`.

> **Security Recommendation** – Replace the hard‑coded password with an Ansible Vault‑encrypted variable or retrieve it from a secret manager (e.g., HashiCorp Vault, AWS Secrets Manager).

## Checks for the Migration

**Files to verify**
- `/var/log/redis` – directory must exist.
- `/etc/redis/redis.conf` (rendered by the `redisio` role) – must contain a `requirepass` line with the supplied password.

**Service endpoints to check**
- **Port**: `6379/tcp` – Redis must be listening.

**Templates rendered**
- None directly from this cookbook; all configuration templates are rendered by the external `redisio` role.

## Pre‑flight Checks
```bash
# Verify the log directory exists
ls -ld /var/log/redis

# Verify the Redis service is running (service name may be redis or redis@6379)
systemctl status redis  # or systemctl status redis@6379

# Verify Redis is listening on the expected port
ss -tlnp | grep ':6379'

# Verify the password is set (replace <password> with the vault variable or secret manager reference)
redis-cli -a "{{ redis_password }}" PING   # should return PONG

# Verify the configuration file contains the requirepass directive
grep -E '^requirepass' /etc/redis/redis.conf

# Basic health check (use the same password placeholder)
redis-cli -a "{{ redis_password }}" INFO | grep -i version
```