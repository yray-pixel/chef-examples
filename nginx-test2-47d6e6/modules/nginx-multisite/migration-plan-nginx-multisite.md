---
source-path: cookbooks/nginx-multisite
---

# Migration Plan: nginx‑multisite

**TLDR**: This cookbook hardens the host (fail2ban, UFW, sysctl, SSH), installs Nginx, creates three site document roots, generates self‑signed SSL certificates for each site, and deploys per‑site Nginx configuration files with symlinks into `sites‑enabled`.

## Service Type and Instances

**Service Type**: Web Server (Nginx) – plus host‑level security hardening.

**Configured Instances**:
- **test.cluster.local**: primary web site  
  - Location/Path: `/opt/server/test`  
  - Port/Socket: 80 (HTTP), 443 (HTTPS)  
  - Key Config: SSL enabled, certificate `/etc/ssl/certs/test.cluster.local.crt`, key `/etc/ssl/private/test.cluster.local.key`
- **ci.cluster.local**: continuous‑integration site  
  - Location/Path: `/opt/server/ci`  
  - Port/Socket: 80, 443  
  - Key Config: SSL enabled, certificate `/etc/ssl/certs/ci.cluster.local.crt`, key `/etc/ssl/private/ci.cluster.local.key`
- **status.cluster.local**: status dashboard site  
  - Location/Path: `/opt/server/status`  
  - Port/Socket: 80, 443  
  - Key Config: SSL enabled, certificate `/etc/ssl/certs/status.cluster.local.crt`, key `/etc/ssl/private/status.cluster.local.key`

## File Structure

**MANDATORY: Preserve this section from the original plan.**

```
Recipes
cookbooks/nginx-multisite/recipes/default.rb
cookbooks/nginx-multisite/recipes/security.rb
cookbooks/nginx-multisite/recipes/nginx.rb
cookbooks/nginx-multisite/recipes/ssl.rb
cookbooks/nginx-multisite/recipes/sites.rb

Templates
cookbooks/nginx-multisite/templates/default/fail2ban.jail.local.erb
cookbooks/nginx-multisite/templates/default/nginx.conf.erb
cookbooks/nginx-multisite/templates/default/security.conf.erb
cookbooks/nginx-multisite/templates/default/site.conf.erb
cookbooks/nginx-multisite/templates/default/sysctl-security.conf.erb

Attributes
cookbooks/nginx-multisite/attributes/default.rb
```

## Module Explanation

The cookbook performs operations in this order:

1. **default** (`cookbooks/nginx-multisite/recipes/default.rb`):
   - Includes the following recipes in exact order:
     1. `nginx-multisite::security`
     2. `nginx-multisite::nginx`
     3. `nginx-multisite::ssl`
     4. `nginx-multisite::sites`

2. **security** (`cookbooks/nginx-multisite/recipes/security.rb`):
   - Installs packages `fail2ban` and `ufw`.
   - Enables and starts `fail2ban` service.
   - Renders `/etc/fail2ban/jail.local` from `fail2ban.jail.local.erb`.
   - Executes UFW commands to deny all inbound traffic, allow SSH, HTTP, and HTTPS, then enables the firewall.
   - Renders `/etc/sysctl.d/99-security.conf` from `sysctl-security.conf.erb` and reloads sysctl.
   - If `node['security']['ssh']['disable_root']` is true, runs an `execute` to disable root SSH login via `sed` on `/etc/ssh/sshd_config`.
   - If `node['security']['ssh']['password_auth']` is false, runs an `execute` to disable password authentication via `sed`.
   - Notifies the `ssh` service (no direct action, just a notification target).

3. **nginx** (`cookbooks/nginx-multisite/recipes/nginx.rb`):
   - Installs package `nginx`.
   - Renders global `/etc/nginx/nginx.conf` from `nginx.conf.erb`.
   - Renders `/etc/nginx/conf.d/security.conf` from `security.conf.erb`.
   - Enables and starts the `nginx` service.
   - **Loop over each site** (expanded):
     - **test.cluster.local**:
       - Creates directory `/opt/server/test`.
       - Deploys `index.html` into `/opt/server/test`.
     - **ci.cluster.local**:
       - Creates directory `/opt/server/ci`.
       - Deploys `index.html` into `/opt/server/ci`.
     - **status.cluster.local**:
       - Creates directory `/opt/server/status`.
       - Deploys `index.html` into `/opt/server/status`.

4. **ssl** (`cookbooks/nginx-multisite/recipes/ssl.rb`):
   - Installs packages `openssl` and `ca-certificates`.
   - Creates group `ssl-cert`.
   - Ensures directories `/etc/ssl/certs` and `/etc/ssl/private` exist.
   - **Loop over each site** (expanded):
     - **test.cluster.local**: Executes `openssl` command to generate `/etc/ssl/certs/test.cluster.local.crt` and `/etc/ssl/private/test.cluster.local.key`.
     - **ci.cluster.local**: Generates `/etc/ssl/certs/ci.cluster.local.crt` and `/etc/ssl/private/ci.cluster.local.key`.
     - **status.cluster.local**: Generates `/etc/ssl/certs/status.cluster.local.crt` and `/etc/ssl/private/status.cluster.local.key`.

5. **sites** (`cookbooks/nginx-multisite/recipes/sites.rb`):
   - **Loop over each site** (expanded):
     - **test.cluster.local**:
       - Renders `/etc/nginx/sites-available/test.cluster.local` from `site.conf.erb` with variables `server_name`, `document_root`, `ssl_enabled`, `cert_file`, `key_file`.
       - Creates symlink `/etc/nginx/sites-enabled/test.cluster.local` → `/etc/nginx/sites-available/test.cluster.local`.
     - **ci.cluster.local**:
       - Renders `/etc/nginx/sites-available/ci.cluster.local`.
       - Symlinks `/etc/nginx/sites-enabled/ci.cluster.local`.
     - **status.cluster.local**:
       - Renders `/etc/nginx/sites-available/status.cluster.local`.
       - Symlinks `/etc/nginx/sites-enabled/status.cluster.local`.
   - Deletes default site file `/etc/nginx/sites-enabled/default`.

## Dependencies

- **External cookbook dependencies**: None.
- **System package dependencies**: `nginx`, `fail2ban`, `ufw`, `openssl`, `ca-certificates`.
- **Service dependencies**: `nginx`, `fail2ban`, `ssh`.

## Credentials

**Detection Summary**: 0 credentials detected across 0 files.

**Source**:
  - **Provider**: None detected
  - **URL**: N/A
  - **Path**: N/A

No credentials or secrets were detected in this cookbook. All configuration values appear to be non‑sensitive.

## Checks for the Migration

**Files to verify**:
- `/etc/nginx/nginx.conf`
- `/etc/nginx/conf.d/security.conf`
- `/etc/nginx/sites-available/test.cluster.local`
- `/etc/nginx/sites-available/ci.cluster.local`
- `/etc/nginx/sites-available/status.cluster.local`
- `/etc/nginx/sites-enabled/test.cluster.local` (symlink)
- `/etc/nginx/sites-enabled/ci.cluster.local` (symlink)
- `/etc/nginx/sites-enabled/status.cluster.local` (symlink)
- `/etc/fail2ban/jail.local`
- `/etc/sysctl.d/99-security.conf`
- `/etc/ssl/certs/test.cluster.local.crt`
- `/etc/ssl/certs/ci.cluster.local.crt`
- `/etc/ssl/certs/status.cluster.local.crt`
- `/etc/ssl/private/test.cluster.local.key`
- `/etc/ssl/private/ci.cluster.local.key`
- `/etc/ssl/private/status.cluster.local.key`
- Document roots:
  - `/opt/server/test/index.html`
  - `/opt/server/ci/index.html`
  - `/opt/server/status/index.html`

**Service endpoints to check**:
- HTTP (port 80) – each site should respond.
- HTTPS (port 443) – each site should respond with its self‑signed certificate.
- `fail2ban` service (`systemctl status fail2ban`).
- UFW status (`ufw status` – should show allow rules for SSH, HTTP, HTTPS).
- SSH daemon (`systemctl status ssh` – root login and password auth disabled).

**Templates rendered** (render count per site):
- `fail2ban.jail.local.erb` → `/etc/fail2ban/jail.local` (once)
- `nginx.conf.erb` → `/etc/nginx/nginx.conf` (once)
- `security.conf.erb` → `/etc/nginx/conf.d/security.conf` (once)
- `sysctl-security.conf.erb` → `/etc/sysctl.d/99-security.conf` (once)
- `site.conf.erb` → each of the three site files in `/etc/nginx/sites-available/` (3 renders)

## Pre‑flight Checks:
```bash
# 1. Verify required packages are installed
dpkg -l | grep -E 'nginx|fail2ban|ufw|openssl|ca-certificates'

# 2. Verify services are enabled and running
systemctl is-enabled --quiet nginx && echo "nginx enabled"
systemctl is-active --quiet nginx && echo "nginx running"
systemctl is-enabled --quiet fail2ban && echo "fail2ban enabled"
systemctl is-active --quiet fail2ban && echo "fail2ban running"
systemctl is-active --quiet ssh && echo "ssh running"

# 3. Verify firewall rules
ufw status verbose | grep -E 'OpenSSH|http|https'

# 4. Verify SSH hardening settings
grep -E '^PermitRootLogin|^PasswordAuthentication' /etc/ssh/sshd_config
# Expected:
# PermitRootLogin no
# PasswordAuthentication no

# 5. Verify sysctl security settings
sysctl -a | grep -E 'net.ipv4.ip_forward|net.ipv4.conf.all.rp_filter'

# 6. Verify each site's document root and placeholder page
for site in test ci status; do
    root="/opt/server/${site}"
    echo "Checking ${root}"
    [ -d "${root}" ] && echo "  Directory exists"
    [ -f "${root}/index.html" ] && echo "  index.html present"
done

# 7. Verify generated SSL certificates and keys
for site in test.cluster.local ci.cluster.local status.cluster.local; do
    cert="/etc/ssl/certs/${site}.crt"
    key="/etc/ssl/private/${site}.key"
    echo "Checking cert/key for ${site}"
    openssl x509 -noout -subject -in "${cert}"
    openssl rsa -check -in "${key}"
done

# 8. Verify Nginx site configuration files
for site in test.cluster.local ci.cluster.local status.cluster.local; do
    conf="/etc/nginx/sites-available/${site}"
    echo "Testing Nginx config for ${site}"
    nginx -t -c /etc/nginx/nginx.conf -g "include ${conf};"
done

# 9. Test HTTP endpoints (plain)
for site in test.cluster.local ci.cluster.local status.cluster.local; do
    echo "HTTP check for ${site}"
    curl -I -s http://${site} | head -n 1
done

# 10. Test HTTPS endpoints (ignore self‑signed verification)
for site in test.cluster.local ci.cluster.local status.cluster.local; do
    echo "HTTPS check for ${site}"
    curl -k -I -s https://${site} | head -n 1
done

# 11. Confirm default site is removed
[ ! -e /etc/nginx/sites-enabled/default ] && echo "Default site disabled"
```