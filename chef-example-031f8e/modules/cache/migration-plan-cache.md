---
source-path: cookbooks/cache
---

# Migration Plan: cache

**TLDR**: The `cache` cookbook configures caching services – it installs **memcached** (via the external `memcached` cookbook) and **Redis** (via the external `redisio` cookbook). It defines a single Redis instance listening on port **6379** with a hard‑coded password placeholder, creates the Redis log directory, and applies a ruby‑block hack to clean up a few Redis configuration lines.

## Service Type and Instances

**Service Type**: Cache (Memcached & Redis)

**Configured Instances**:
- **Redis instance `redis-6379`**
  - Port: 6379
  - Authentication: `requirepass` set to `<REDIS_PASSWORD>` (hard‑coded placeholder)
  - Log directory: `/var/log/redis`
  - Configuration file (post‑install cleanup): `/etc/redis/6379.conf`
  - Key Config: password, port; the ruby block removes the following directives if present:
    - `replica-serve-stale-data`
    - `replica-read-only`
    - `repl-ping-replica-period`
    - `client-output-buffer-limit`
    - `replica-priority`
- **Memcached**
  - No instance‑specific details are defined inside this cookbook; functionality is provided by the external `memcached` cookbook.

## File Structure

**MANDATORY: Preserve this section from the original plan.**
```
**Recipes:**
cookbooks/cache/recipes/default.rb

**Providers:**
# No custom providers are defined in this cookbook.

**Templates:**
# No templates are rendered by this cookbook.

**Attributes:**
# No attribute files are present in this cookbook (all defaults are set inline in the recipe).

**Files:**
# No static files are deployed by this cookbook.
```

## Module Explanation

The cookbook executes in the order shown below (external recipe files are part of other cookbooks and therefore not present in this repository):

1. **Include Memcached** (`cookbooks/cache/recipes/default.rb` line 2)  
   ```ruby
   include_recipe 'memcached'
   ```  
   *External dependency – installs and configures Memcached.*

2. **Set Redis server node attribute** (`cookbooks/cache/recipes/default.rb` lines 5‑11)  
   ```ruby
   node.default['redisio']['servers'] = [
     {
       'port' => '6379',
       'requirepass' => '<REDIS_PASSWORD>',
       'replicaservestaledata' => nil,
     }
   ]
   ```  
   *Defines a Redis server definition as a **node attribute set in the recipe** (no separate attribute file).*

3. **Create Redis log directory** (`cookbooks/cache/recipes/default.rb` lines 14‑19)  
   ```ruby
   directory '/var/log/redis' do
     owner 'redis'
     group 'redis'
     mode '0755'
     recursive true
   end
   ```  
   *Ensures the log directory exists with correct ownership and permissions.*

4. **Include RedisIO** (`cookbooks/cache/recipes/default.rb` line 22)  
   ```ruby
   include_recipe 'redisio'
   ```  
   *External dependency – installs Redis, creates the service, and writes the main configuration (including the password set above).*

5. **Ruby block – fix_redis_config** (`cookbooks/cache/recipes/default.rb` lines 25‑38)  
   ```ruby
   ruby_block "fix_redis_config" do
     block do
       config_file = "/etc/redis/6379.conf"
       if File.exist?(config_file)
         content = File.read(config_file)
         content.gsub!(/^replica-serve-stale-data.*$/, '')
         content.gsub!(/^replica-read-only.*$/, '')
         content.gsub!(/^repl-ping-replica-period.*$/, '')
         content.gsub!(/^client-output-buffer-limit.*$/, '')
         content.gsub!(/^replica-priority.*$/, '')
         File.write(config_file, content)
       end
     end
   end
   ```  
   *Removes several replica‑related directives from the generated Redis config file.*

6. **Enable Redis service** (`cookbooks/cache/recipes/default.rb` line 40)  
   ```ruby
   include_recipe 'redisio::enable'
   ```  
   *External dependency – ensures the Redis service is enabled and started (systemd, init, etc., handled by `redisio`).*

*Note: The `include_recipe` calls reference external cookbooks (`memcached`, `redisio`, `redisio::enable`). Those files are not part of this cookbook’s source tree, which is why they appear as “file not found” in a static analysis of this repository.*

## Dependencies

- **External cookbook dependencies** (from `metadata.rb`):
  - `memcached` (~> 6.0) – provides the `memcached` recipe.
  - `redisio` – provides the `redisio` and `redisio::enable` recipes.

- **System package dependencies** (installed by the external cookbooks):
  - `memcached` package (installed by the `memcached` cookbook).
  - `redis-server` package (installed by the `redisio` cookbook).

- **Service dependencies**:
  - `systemd` or init system (handled by `redisio::enable`).

## Credentials

**Detection Summary**: 1 credential detected across 1 file.

**Source**:
  - **Provider**: None detected within this cookbook (hard‑coded in recipe)
  - **URL**: N/A
  - **Path**: N/A

### Redis Password
- **Variable(s)**: `node['redisio']['servers'][0]['requirepass']`
- **Inputs**: Hard‑coded literal `<REDIS_PASSWORD>` set in `cookbooks/cache/recipes/default.rb` line 8; no lookup or external secret store used.
- **Source file(s)**: `cookbooks/cache/recipes/default.rb`
- **Current storage**: Plain text within the recipe (hard‑coded)
- **Usage context**: Consumed by the `redisio` cookbook to generate `/etc/redis/6379.conf` containing the `requirepass` directive.

## Checks for the Migration

**Files to verify**:
- `/var/log/redis` (directory exists, owned by `redis:redis`, mode `0755`)
- `/etc/redis/6379.conf` (contains `port 6379` and `requirepass <REDIS_PASSWORD>`; does **not** contain any of the stripped directives)

**Service endpoints to check**:
- **Redis** – TCP port **6379** listening on localhost (or bound address if overridden).
- **Memcached** – default port **11211** (if the external `memcached` recipe uses defaults).

**Templates rendered**:
- *None* – this cookbook does not render any `.erb` templates; configuration files are generated by the external `redisio` cookbook.

## Pre‑flight checks:
```bash
# ---------- Redis (instance redis-6379) ----------
# Service status
systemctl status redis-6379.service || systemctl status redis.service

# Port listening
ss -tlnp | grep ':6379'   # should show LISTEN on 6379

# Authentication test
redis-cli -a <REDIS_PASSWORD> -p 6379 ping
# Expected output: PONG

# Verify configuration file contents
grep -E '^port 6379|^requirepass <REDIS_PASSWORD>' /etc/redis/6379.conf
# Should show both lines, and NOT show any stripped directives:
! grep -E 'replica-serve-stale-data|replica-read-only|repl-ping-replica-period|client-output-buffer-limit|replica-priority' /etc/redis/6379.conf

# Log directory ownership & permissions
ls -ld /var/log/redis
# Expected: owner=redis, group=redis, mode=0755

# Service logs
journalctl -u redis-6379.service -f   # or redis.service

# ---------- Memcached (default instance) ----------
# Service status
systemctl status memcached.service

# Port listening (default 11211)
ss -tlnp | grep ':11211'

# Basic health check
echo "stats" | nc localhost 11211 | grep uptime
```