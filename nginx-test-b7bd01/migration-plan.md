# MIGRATION FROM CHEF TO ANSIBLE

**Executive Summary**

The repository is a Chef‑based configuration consisting of three main cookbooks (`cache`, `fastapi-tutorial`, `nginx-multisite`) plus supporting Vagrant and solo provisioning artifacts.  All cookbooks target Ubuntu ≥ 18.04 and CentOS ≥ 7 and rely on a small set of external Chef community cookbooks (`nginx`, `memcached`, `redisio`).  Migration to Ansible will involve translating each cookbook into one or more Ansible roles/playbooks, recreating the dependency graph, and handling a few hard‑coded secrets that are presently embedded in recipe code.

Given the modest module count and the fact that each cookbook is self‑contained with clear entry‑point recipes, the overall effort is estimated at **3–4 weeks** for a two‑person team (one focusing on Ansible role design, the other on testing & CI integration).  The plan below outlines the high‑level inventory, dependencies, security concerns, and a recommended migration order.

---

## Module Migration Plan

This repository contains Chef cookbooks that need individual migration planning:

### MODULE INVENTORY

| Module | Description | Path | Technology | Key Features |
|--------|-------------|------|------------|--------------|
| **cache** | Configures in‑memory caching services – installs Memcached, sets up Redis with authentication, creates log directories, and applies a ruby‑block hack to clean up unwanted Redis config lines. | `cookbooks/cache` | Chef | Memcached installation, Redis server with password, custom ruby_block for config cleanup |
| **fastapi-tutorial** | Deploys a FastAPI Python tutorial application: installs system packages, clones source code, creates a Python virtual environment, installs Python deps, provisions PostgreSQL database and user, writes a `.env` file with DB credentials, and registers a systemd service. | `cookbooks/fastapi-tutorial` | Chef | Python 3, virtualenv, PostgreSQL setup, systemd service, hard‑coded DB password |
| **nginx-multisite** | Sets up Nginx with multiple SSL‑enabled virtual hosts, includes security hardening (fail2ban, UFW, sysctl tweaks) and per‑site document roots.  Uses templates for `nginx.conf`, `security.conf`, `site.conf`, `fail2ban` jail, and sysctl security settings. | `cookbooks/nginx-multisite` | Chef | Nginx installation, multi‑site configuration, automated SSL (template‑driven), firewall (UFW), fail2ban, SSH hardening |

**CRITICAL PATH VERIFICATION:**
All module paths have been confirmed via the repository tree and direct `read_file` inspection of their entry‑point files.

### Infrastructure Files

- `Berksfile` – Declares local cookbook paths and external community dependencies (`nginx`, `memcached`, `redisio`).
- `Vagrantfile` – Defines a Vagrant VM for local development/testing; includes box selection and provisioning hooks.
- `solo.json` / `solo.rb` – Chef Solo configuration used by the Vagrant provision script.
- `vagrant-provision.sh` – Shell script invoked by Vagrant to run `chef-solo` with the above config.

Each of these files will need to be mapped to an Ansible‑compatible provisioning workflow (e.g., a Vagrant‐Ansible provisioner or a separate CI pipeline).

### Target Details

- **Operating System**: The cookbooks explicitly support Ubuntu ≥ 18.04 and CentOS ≥ 7.  For a unified target we recommend **Ubuntu 20.04 LTS** (or later) as the primary platform, with conditional tasks for CentOS if required.
- **Virtual Machine Technology**: Vagrant is used for local development; the same Vagrantfile can be retained, switching the provisioner from `chef-solo` to `ansible_local` or `ansible`.
- **Cloud Platform**: No cloud‑specific resources are detected (no AWS, Azure, GCP SDK usage).  Migration can remain cloud‑agnostic.

---

## Migration Approach

### Key Dependencies to Address

| Source Dependency | Version / Constraint | Ansible Equivalent / Migration Strategy |
|-------------------|----------------------|------------------------------------------|
| `nginx` (Chef cookbook) | `~> 12.0` | Use Ansible's `geerlingguy.nginx` role or a custom role replicating needed tasks. |
| `memcached` (Chef cookbook) | `~> 6.0` | Use Ansible's `geerlingguy.memcached` role. |
| `redisio` (Chef cookbook) | latest (no constraint) | Use Ansible's `geerlingguy.redis` role; ensure password handling matches the current `redis_secure_password_123`. |
| Ruby version / Chef version | `>= 16.0` | Not applicable; Ansible runs on Python. |

### Security Considerations

1. **Embedded Secrets**
   - Redis password (`redis_secure_password_123`) is hard‑coded in `cookbooks/cache/recipes/default.rb`.
   - PostgreSQL FastAPI user password (`fastapi_password`) is hard‑coded in the `fastapi-tutorial` recipe and written to `/opt/fastapi-tutorial/.env`.
   - Both secrets should be moved to Ansible Vault or a secret‑management system (e.g., HashiCorp Vault, AWS Secrets Manager).  Playbooks must reference vaulted variables via `{{ vault_redis_password }}` etc.
2. **SSH Hardening**
   - The `nginx-multisite::security` recipe contains conditional `sed` commands to disable root login and password authentication.  Replicate these steps in Ansible using the `lineinfile` module with `become: true`.
3. **Firewall & Fail2Ban**
   - UFW rules and Fail2Ban configuration are applied via Chef resources.  Ansible equivalents are the `ufw` module and the `ansible.builtin.template` for the `jail.local` file.
4. **Systemd Service Files**
   - The FastAPI service file is generated with Chef `file` resource.  In Ansible this is best managed with the `systemd` module and a template for the service unit.

### Technical Challenges

- **Ruby Block Hack**: The `cache` cookbook uses a `ruby_block` to edit the Redis config file directly.  In Ansible we’ll replace this with the `replace` or `lineinfile` module, ensuring idempotence.
- **Template Language Differences**: Chef uses ERB (`*.erb`) templates.  Ansible uses Jinja2 (`*.j2`).  All existing templates will need conversion, paying attention to variable naming conventions.
- **Attribute vs. Variable Mapping**: Chef node attributes (`node['nginx']['sites']`, `node['security']['ssh']`) will become Ansible variables in `group_vars`/`host_vars`.  A clear mapping document is required to avoid runtime mismatches.
- **External Community Cookbooks**: Some community cookbooks may have differing defaults compared to the current Chef recipes.  Testing is needed to verify feature parity (especially Redis authentication handling).

### Migration Order

1. **Infrastructure Bootstrap** – Migrate Vagrant provisioning to Ansible (install Ansible, set up `ansible.cfg`, configure `inventory`).  Validate that Ansible can connect to the VM.
2. **Cache Layer** – Convert `cache` cookbook first; it is relatively small, has clear external dependencies, and introduces the secret‑management workflow early.
3. **Nginx Multi‑Site** – Translate the Nginx role, including firewall and fail2ban.  This is moderate complexity due to multiple templates and conditional SSH hardening.
4. **FastAPI Tutorial** – Migrate the application stack last; it depends on the previous two layers (Redis, Nginx) and contains the most custom logic (Git clone, virtualenv, systemd service).

---

## Assumptions

- The target environment will be a Ubuntu 20.04 VM (or equivalent) with internet access to pull required packages and Git repos.
- No additional hidden cookbooks or resources exist outside the provided tree.
- Existing community Chef cookbooks (`nginx`, `memcached`, `redisio`) are functionally equivalent to the desired Ansible roles; any gaps will be filled with custom tasks.
- All hard‑coded credentials identified are the only secrets present; no other hidden passwords exist in templates or files not examined.
- The Vagrant workflow will remain the primary testing harness; production deployment may switch to a different CI/CD pipeline, but that is out of scope for this high‑level plan.

---

**Next Steps**
1. Create a Git branch for the Ansible migration.
2. Scaffold Ansible role directories (`roles/cache`, `roles/nginx_multisite`, `roles/fastapi_tutorial`).
3. Convert ERB templates to Jinja2, replacing Chef variables with Ansible vars.
4. Populate `group_vars/all.yml` with vaulted secrets.
5. Write integration tests (e.g., Molecule) for each role.
6. Iterate through the migration order, validating each role against the Vagrant VM.

This plan provides the high‑level roadmap required to transition the existing Chef codebase to a maintainable, Ansible‑driven automation stack.
