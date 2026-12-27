# MIGRATION FROM CHEF TO ANSIBLE

**Executive Summary**
The repository contains three Chef cookbooks that provision a small web‑application stack:
- Caching services (memcached & Redis) with custom configuration tweaks
- A FastAPI Python application with PostgreSQL backend, systemd service, and virtual‑env setup
- A multi‑site Nginx reverse‑proxy with security hardening (fail2ban, ufw, sysctl, SSH hardening) and per‑site static content

All cookbooks target Ubuntu 18.04+ and CentOS 7+.  The migration to Ansible will involve translating Chef resources into Ansible modules, consolidating overlapping logic, and re‑creating the same idempotent behaviour.  With only three cookbooks and a modest set of external dependencies, the effort is **low‑to‑moderate** (≈ 2 weeks for a small team) and can be staged in three logical waves.

---

## Module Migration Plan

This repository contains **Chef** cookbooks that need individual migration planning:

### MODULE INVENTORY

| Module | Description | Path | Technology | Key Features |
|--------|-------------|------|------------|--------------|
| **cache** | Configures caching services – installs and configures **memcached** and **Redis**, creates Redis log directory, applies custom Redis config fixes via a Ruby block. | `cookbooks/cache` | Chef | Memcached install, Redis install with authentication, custom Redis config sanitisation, supports Ubuntu & CentOS |
| **fastapi-tutorial** | Deploys a FastAPI tutorial application: installs system packages, clones source repo, creates Python virtual‑env, installs Python deps, provisions PostgreSQL DB/user, writes `.env`, creates systemd service for the app. | `cookbooks/fastapi-tutorial` | Chef | Python 3 + venv, Git checkout, PostgreSQL DB & user creation, systemd service, environment file with cleartext credentials |
| **nginx-multisite** | Sets up an Nginx reverse‑proxy serving multiple static sites, applies security hardening (fail2ban, ufw, sysctl, SSH config), provisions SSL (template placeholders), and creates per‑site document roots with index.html files. | `cookbooks/nginx-multisite` | Chef | Nginx install, multi‑site configuration via attributes, fail2ban, ufw firewall rules, sysctl security tweaks, optional SSH root/password hardening |

**CRITICAL PATH VERIFICATION:** All paths above were confirmed from the repository tree and file reads.

---

### Infrastructure Files

| File | Purpose & Migration Considerations |
|------|------------------------------------|
| `Berksfile` | Declares cookbook dependencies (nginx, memcached, redisio). In Ansible these become role or collection requirements (e.g., `geerlingguy.nginx`, `geerlingguy.redis`). Must be mapped to appropriate Ansible Galaxy collections or custom roles. |
| `Vagrantfile` / `vagrant-provision.sh` | Provides a local VM development environment. Ansible can be used as the provisioner directly; the Vagrantfile may stay unchanged, but the provisioning script will be replaced with `ansible-playbook`. |
| `solo.json` / `solo.rb` | Chef Solo configuration for local runs. Not needed after migration; can be removed. |

---

## Target Details

- **Operating System**: Ubuntu 20.04 LTS (or CentOS 7) – both are explicitly supported in cookbook metadata.  Ansible playbooks will include OS‑specific package manager tasks (`apt` vs `yum`).  Default to **Ubuntu 20.04** for new environments.
- **Virtual Machine Technology**: Vagrant (VirtualBox/VMware).  No cloud‑specific tooling detected.
- **Cloud Platform**: Not specified.  Playbooks will be cloud‑agnostic; optional cloud modules can be added later.

---

## Migration Approach

### Key Dependencies to Address

| Dependency | Current Version | Ansible Equivalent |
|------------|----------------|--------------------|
| `nginx` (Chef Supermarket) | `~> 12.0` | `geerlingguy.nginx` role (latest) |
| `memcached` | `~> 6.0` | `geerlingguy.memcached` role |
| `redisio` | `~> 7.2.4` | `geerlingguy.redis` role (or community `redis` collection) |
| System packages (python3, git, postgresql, etc.) | apt/yum | Ansible `package` module with `state: present` |
| `fail2ban` & `ufw` | Chef resources | Ansible `community.general.fail2ban` and `ufw` modules |

All external cookbooks will be replaced by well‑maintained Ansible Galaxy roles or native modules.  Where a role does not exist (e.g., custom Redis config fixes), a small custom role will be created.

### Security Considerations

1. **Plaintext credentials** – The `fastapi-tutorial` cookbook writes a PostgreSQL password (`fastapi_password`) and the FastAPI `.env` file directly in the recipe.  In Ansible these should be stored in **Ansible Vault** and templated into the `.env` file.
2. **Redis authentication** – The Redis password is hard‑coded (`redis_secure_password_123`).  Move to Vault and reference via a variable.
3. **SSH hardening** – The Nginx‑multisite cookbook conditionally edits `/etc/ssh/sshd_config`.  Ensure Ansible tasks use the `lineinfile` module with `validate` to keep idempotence.
4. **Firewall rules** – UFW commands are executed via `execute`.  Ansible provides the `ufw` module which is safer and idempotent.
5. **Systemd service files** – The FastAPI service file is created with a `file` resource.  In Ansible, use the `systemd` module with a `template` for the unit file.

### Technical Challenges

| Challenge | Description | Mitigation |
|-----------|-------------|------------|
| **Ruby‑block custom Redis config sanitisation** | Direct file manipulation with Ruby is not directly translatable. | Use Ansible `replace` or `lineinfile` to remove the unwanted lines, or ship a cleaned template. |
| **Attribute‑driven multi‑site Nginx configuration** | The cookbook iterates over `node['nginx']['sites']` to create per‑site directories and files. | Represent sites as a list variable in Ansible and loop with `with_items`/`loop`. |
| **Conditional SSH hardening based on node attributes** | Chef uses node attributes (`node['security']['ssh']['disable_root']`). | Define equivalent variables in Ansible `group_vars`/`host_vars` and conditionally apply tasks with `when`. |
| **Mix of package managers** | Supports both Ubuntu and CentOS. | Use Ansible `package` module with `ansible_facts['os_family']` to select the correct package manager. |

### Migration Order

1. **Foundation Layer** – Create a common `base` role that installs required system packages, sets up Python, and configures firewall basics (ufw). This provides a consistent baseline for all other roles.
2. **Cache Role** – Migrate the `cache` cookbook (memcached & Redis). Validate Redis authentication handling and the custom config cleanup.
3. **Web‑Server Role** – Migrate `nginx-multisite` (Nginx install, site provisioning, security hardening). Test multi‑site rendering.
4. **Application Role** – Migrate `fastapi-tutorial` (application deployment, PostgreSQL provisioning, systemd service). Ensure Vault‑protected credentials are correctly injected.
5. **Integration Playbook** – Orchestrate the above roles in a top‑level playbook that mirrors the original Chef run order.

---

## Assumptions

- The repository only contains the three cookbooks listed; no hidden Puppet, PowerShell, or Salt modules exist.
- All external cookbook functionality can be satisfied by existing Ansible Galaxy roles; custom logic is limited to the Redis config fix and Nginx site loop.
- The target environment will continue to be a VM provisioned via Vagrant; no cloud‑specific services are required.
- Secrets currently stored in cleartext will be migrated to Ansible Vault before production use.
- No additional hidden dependencies (e.g., custom Ruby libraries) are present beyond what is declared in the `Berksfile`.

---

**Next Steps**
1. Scaffold an Ansible project (`ansible-galaxy init`) with a `base`, `cache`, `nginx_multisite`, and `fastapi_tutorial` role.
2. Translate each cookbook's entrypoint (`default.rb` and related recipes) into role tasks, using the mapping table above.
3. Replace hard‑coded secrets with Vault variables and test locally via the existing Vagrant environment.
4. Run the integrated playbook, validate service health, and iterate.

---

*Prepared by the Migration Planning Agent*