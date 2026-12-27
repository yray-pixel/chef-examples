# MIGRATION FROM CHEF TO ANSIBLE

**Executive Summary**
The repository is a Chef-based infrastructure-as-code collection consisting of three primary cookbooks (`cache`, `fastapi-tutorial`, `nginx-multisite`) plus supporting Vagrant provisioning files.  All cookbooks target Linux (Ubuntu ≥ 18.04 and CentOS ≥ 7) and rely on a modest set of external community cookbooks (nginx, memcached, redisio).  The migration to Ansible will involve translating Chef resources (packages, services, templates, execute blocks, etc.) into Ansible modules, consolidating configuration data into Ansible variables, and re‑creating the orchestration flow with Ansible playbooks and roles.

Given the limited number of cookbooks and the clear separation of concerns, the effort is **medium** (≈ 2 weeks for a small team) with low‑to‑moderate risk.  The biggest challenges are handling hard‑coded secrets, custom Ruby logic (e.g., the Redis config hack), and ensuring idempotency of firewall/SSH hardening steps.

---

## Module Migration Plan

This repository contains **Chef** cookbooks that need individual migration planning:

### MODULE INVENTORY

- **cache**
  - **Description**: Sets up caching services – installs and configures Memcached and Redis, creates Redis log directory, and applies a series of ad‑hoc text‑substitutions to the Redis configuration file to remove unwanted defaults.
  - **Path**: `cookbooks/cache`
  - **Technology**: Chef
  - **Key Features**:
    - Inclusion of community cookbooks `memcached` and `redisio`
    - Redis authentication (`requirepass` hard‑coded)
    - Custom Ruby block that mutates `/etc/redis/6379.conf`
    - Directory creation with proper ownership/permissions

- **fastapi-tutorial**
  - **Description**: Deploys a Python FastAPI tutorial application. Installs system packages, clones the source repo, creates a Python virtual environment, installs Python dependencies, provisions a PostgreSQL database/user, writes an `.env` file with DB credentials, creates a systemd service unit, and ensures the service is enabled and started.
  - **Path**: `cookbooks/fastapi-tutorial`
  - **Technology**: Chef
  - **Key Features**:
    - Multi‑package installation (Python, PostgreSQL, git, etc.)
    - Git checkout of external repo
    - Virtualenv management via `execute`
    - Inline PostgreSQL commands with hard‑coded DB password
    - Systemd unit file templating
    - Environment file generation containing clear‑text credentials

- **nginx-multisite**
  - **Description**: Provides a full‑stack Nginx reverse‑proxy with multi‑site support, SSL, and security hardening. Installs Nginx, renders configuration templates, manages site directories and index files, configures Fail2Ban, UFW firewall rules, sysctl security settings, and optionally disables SSH root login and password authentication.
  - **Path**: `cookbooks/nginx-multisite`
  - **Technology**: Chef
  - **Key Features**:
    - Separate recipe files for `security`, `nginx`, `ssl`, and `sites`
    - Template‑driven Nginx configuration (`nginx.conf.erb`, `security.conf.erb`, `site.conf.erb`)
    - Firewall management with UFW and Fail2Ban
    - Sysctl hardening (`99-security.conf`)
    - Conditional SSH hardening based on node attributes
    - Multi‑site definition driven by node attribute `node['nginx']['sites']`

**CRITICAL PATH VERIFICATION:**
All modules listed above were discovered directly from the repository tree and verified by reading their primary entrypoint files (`recipes/default.rb` or equivalent) and metadata.

---

### Infrastructure Files

- **Berksfile** – Declares cookbook dependencies (local cookbooks and external community cookbooks). Will need to be translated into Ansible Galaxy/requirements.yml equivalents.
- **Vagrantfile** – Defines a Vagrant development environment (likely VirtualBox). Provides clues about the target OS and provisioning steps.
- **solo.json / solo.rb** – Chef Solo configuration used for local runs; will be replaced by Ansible inventory and configuration.
- **vagrant-provision.sh** – Shell script executed by Vagrant to bootstrap Chef Solo; will become an Ansible playbook entry point for the Vagrant VM.

---

## Target Details

- **Operating System**: The cookbooks declare support for Ubuntu ≥ 18.04 and CentOS ≥ 7.  No OS‑specific logic beyond package manager differences is present, so the Ansible target can be a mixed‑OS inventory with appropriate `ansible_os_family` conditionals.  If a single platform must be chosen, default to **Red Hat Enterprise Linux 9** (compatible with CentOS 8‑stream) as a safe baseline.
- **Virtual Machine Technology**: Vagrant is used; the underlying provider is not explicit but most Vagrant boxes default to VirtualBox.  Migration will keep Vagrant for local testing, but production provisioning will likely move to a cloud or bare‑metal inventory.
- **Cloud Platform**: No cloud‑specific resources (AWS, Azure, GCP) are detected.

---

## Migration Approach

### Key Dependencies to Address

| Dependency | Current Source | Ansible Replacement |
|------------|----------------|---------------------|
| `nginx` community cookbook | Berksfile (`cookbook 'nginx', '~> 12.0'`) | `geerlingguy.nginx` role from Ansible Galaxy or custom role using `ansible.builtin.package` and `ansible.builtin.template` |
| `memcached` community cookbook | Berksfile (`cookbook 'memcached', '~> 6.0'`) | `geerlingguy.memcached` role or `ansible.builtin.package` + config template |
| `redisio` community cookbook | Berksfile (`cookbook 'redisio', '~> 7.2.4'`) | `geerlingguy.redis` role or custom role using `ansible.builtin.package` and `ansible.builtin.template` |
| Ruby block for Redis config | `cookbooks/cache/recipes/default.rb` | Ansible `lineinfile`/`replace` modules or a Jinja2 template that renders the desired config without post‑install mutation |
| PostgreSQL commands | `cookbooks/fastapi-tutorial/recipes/default.rb` | `community.postgresql.postgresql_user`, `community.postgresql.postgresql_db` modules |
| Systemd service for FastAPI | Inline file resource | `ansible.builtin.systemd` with a Jinja2 template for the unit file |
| UFW firewall rules | `cookbooks/nginx-multisite/recipes/security.rb` | `community.general.ufw` module |
| Fail2Ban configuration | Template resource | `ansible.builtin.template` + `ansible.builtin.service` |
| SSH hardening (sed commands) | Conditional `execute` resources | `ansible.builtin.lineinfile` or `ansible.builtin.replace` with `when` clauses |

### Security Considerations

- **Hard‑coded credentials**:
  - Redis password (`redis_secure_password_123`) in `cache` cookbook.
  - PostgreSQL user/password (`fastapi` / `fastapi_password`) in `fastapi-tutorial`.
  - These should be moved to Ansible Vault or an external secret manager (e.g., HashiCorp Vault, AWS Secrets Manager) and referenced via `{{ vault_... }}` variables.
- **SSL/TLS**: The `nginx-multisite` cookbook references SSL configuration but does not include certificate handling.  Verify where certificates are sourced; in Ansible they should be managed via `ansible.builtin.copy` from a secure location or via a dedicated TLS role.
- **Firewall & SSH**: Ensure that UFW/Fail2Ban rules are idempotent in Ansible and that any SSH configuration changes are audited for compliance.
- **File permissions**: All file resources set explicit modes/ownership; replicate these with Ansible `mode`, `owner`, `group` attributes.

### Technical Challenges

1. **Ruby‑specific logic** – The `ruby_block` that manually edits the Redis config file is non‑idiomatic for Ansible.  We'll replace it with a clean Jinja2 template or a series of `replace` tasks, ensuring idempotence.
2. **Conditional attribute‑driven behavior** – The Nginx cookbook uses node attributes (`node['nginx']['sites']`, `node['security']['ssh']`).  In Ansible this translates to variables defined in group/host vars or inventory files.  Mapping the attribute hierarchy to Ansible variable scopes will require careful design.
3. **Multi‑OS package management** – Packages are installed via the generic `package` resource in Chef, which abstracts apt/yum.  Ansible will need OS‑specific package names or use the `package` module with `state: present` and `use` the appropriate package manager via `ansible_pkg_mgr`.
4. **Vagrant provisioning transition** – The existing `vagrant-provision.sh` runs Chef Solo.  We'll need to replace it with an Ansible playbook call (`ansible-playbook -i inventory.yml site.yml`).  Maintaining the same developer workflow may require updating the Vagrantfile to use the `ansible` provisioner.

### Migration Order

1. **Foundational Services** – Migrate `cache` cookbook first (memcached & Redis) because other services (e.g., FastAPI) depend on Redis.
2. **Application Stack** – Migrate `fastapi-tutorial` next, leveraging the already‑available PostgreSQL and Redis services.
3. **Web Front‑End** – Finally migrate `nginx-multisite`, which ties together SSL, firewall, and site configuration.

---

## Assumptions

- The repository contains **only** the three cookbooks listed; no hidden Puppet, PowerShell, or Salt modules are present.
- All external community cookbooks are stable and can be replaced by equivalent Ansible Galaxy roles or straightforward Ansible tasks.
- Secrets that appear in clear text will be migrated to Ansible Vault; no additional secret stores are currently used.
- The target production environment will continue to be Linux‑based (Ubuntu/CentOS) and will have access to the same package repositories as the Vagrant development box.
- No cloud‑specific resources (e.g., AWS ELB, Azure Load Balancer) are required; networking is handled locally via UFW.
- The existing Vagrant development workflow will be retained for testing, but the final production provisioning will be driven by Ansible inventory files rather than Chef Solo.

---

**Prepared by:** Migration Planning Agent
**Date:** 2026‑12‑27