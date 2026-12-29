# MIGRATION FROM CHEF TO ANSIBLE

This repository contains three local Chef cookbooks and supporting Chef Solo/Vagrant configuration. The migration is moderate in scope: the web/security cookbook, cache services, and FastAPI/PostgreSQL application cookbook can become distinct Ansible roles, but the current configuration mixes development and target-platform assumptions and includes credentials directly in recipes. A reasonable initial estimate is **2–4 weeks** for discovery, role implementation, secure variable design, validation, and team review, assuming the intended production OS and application requirements can be confirmed promptly. This estimate excludes production rollout and remediation of issues uncovered during testing.

## Module Migration Plan

This repository contains Chef cookbooks that need individual migration planning:

### MODULE INVENTORY

- **nginx-multisite**:
    - Description: Installs and configures Nginx for three named virtual hosts, with site content, HTTPS configuration, self-signed certificate generation, and host security hardening.
    - Path: `cookbooks/nginx-multisite`
    - Technology: Chef
    - Key Features: Nginx configuration and vhost templates; HTTP-to-HTTPS redirection; TLS settings and security headers; fail2ban and UFW setup; SSH hardening; sysctl configuration; per-site document roots and logs.
- **cache**:
    - Description: Configures Memcached and Redis services, including a Redis server with authentication and a post-configuration workaround for generated Redis settings.
    - Path: `cookbooks/cache`
    - Technology: Chef
    - Key Features: Includes Memcached and Redis cookbooks; creates the Redis log directory; sets a Redis password; edits generated Redis configuration to remove selected directives; enables Redis.
- **fastapi-tutorial**:
    - Description: Deploys the FastAPI tutorial application from a public Git repository, installs Python dependencies into a virtual environment, configures PostgreSQL, and creates a systemd service.
    - Path: `cookbooks/fastapi-tutorial`
    - Technology: Chef
    - Key Features: Git-based source deployment; Python virtual environment and requirements installation; PostgreSQL package/service and database setup; generated `.env`; systemd-managed Uvicorn process.

**CRITICAL PATH VERIFICATION:** The three cookbook paths above are present in the supplied repository tree. Each cookbook's `recipes/default.rb` and `metadata.rb` were reviewed. The Nginx cookbook's included recipes and its attributes/resource/templates were also reviewed to characterize its primary behaviors.

### Infrastructure Files

- `Berksfile`: Defines three local cookbooks and external Supermarket dependencies (`nginx`, `memcached`, `redisio`). In Ansible, replace cookbook resolution with a pinned `requirements.yml` for required collections/roles and manage project roles in source control.
- `Vagrantfile`: Defines a `generic/fedora42` VM, hostname, private and forwarded ports, libvirt provider resources, synchronized repository, and shell provisioning. Rework as an Ansible Vagrant provisioner or retain Vagrant as a test harness; preserve port mappings and validate the Ansible control/guest connection approach.
- `solo.json`: Chef Solo run list and node attributes. Translate run-list composition into playbooks/role dependencies and move site/security configuration into inventory/group/host variables. Its `/var/www` document roots differ from the cookbook defaults in `cookbooks/nginx-multisite/attributes/default.rb` (`/opt/server`); reconcile precedence and intended paths before migration.
- `solo.rb`: Chef Solo cache and cookbook search paths. No direct Ansible equivalent is needed; establish repository layout, inventory, and role/collection paths.
- `vagrant-provision.sh`: Installs Chef and Berkshelf, vendors cookbook dependencies, and runs Chef Solo. Replace with Ansible installation/connection setup and a playbook run, or remove once Vagrant provisions Ansible directly. It uses `apt-get`, despite the Vagrant box being Fedora 42, which is an immediate platform inconsistency to resolve.
- Cookbook templates and static content under `cookbooks/nginx-multisite/templates/` and `files/`: Migrate Nginx, fail2ban, and sysctl templates to Ansible templates and site assets to managed files or a separate content deployment. Preserve tested behavior rather than translating Chef templates mechanically.
- `cookbooks/nginx-multisite/resources/lineinfile.rb`: Custom Chef resource for updating a matching line with optional backups. Replace with Ansible `lineinfile` only where appropriate; use a managed template for configuration files where full-file ownership is safer.

### Target Details

- **Operating System**: Development VM is configured as Fedora 42 (`generic/fedora42`). Cookbook metadata claims Ubuntu >=18.04 and CentOS >=7 support, while recipes include Ubuntu/Debian-specific conventions such as `www-data`, `ufw`, `sites-available`, and `sites-enabled`; the provisioner uses `apt-get`. The actual intended deployment OS is therefore ambiguous. Confirm the production target before implementation; do not assume that all recipes currently work on Fedora or current RHEL-family systems. If the target remains unclear, use RHEL 9 as the planning baseline only, and explicitly validate package names, firewall, user/group, SSH service, and Nginx layout.
- **Virtual Machine Technology**: Vagrant with the `libvirt` provider; VM resources are configured as 2 GiB memory and 2 CPUs.
- **Cloud Platform**: Not specified. The repository describes a local Vagrant/libvirt environment and has no reviewed cloud-specific configuration.

## Migration Approach

Create one Ansible role per cookbook (`nginx_multisite`, `cache`, and `fastapi_tutorial`), with shared inventory variables and explicit playbooks describing their ordering. Use handlers for service restarts/reloads, Ansible modules for packages, users, files, services, Git, PostgreSQL, and firewall rules, and templates for Nginx/systemd configuration. Keep environment-specific values out of role defaults where operators must override them. Establish a test matrix for the chosen OS and run idempotence and service-level checks before rollout.

### Key Dependencies to Address

- **Chef Solo / Chef >= 16**: Replace the execution model with Ansible playbooks and roles. Define supported Ansible Core and Python versions and the controller-to-managed-node connection model.
- **Berkshelf**: Replace cookbook dependency resolution and vendoring with a version-controlled Ansible `requirements.yml`; pin collection and role versions and document reproducible installation.
- **`nginx` cookbook `~> 12.0`**: Replace its behavior with an explicit Nginx role/configuration. The local cookbook also manages its own Nginx package/configuration, so confirm whether the external cookbook is actually used by any current run list before retaining equivalent behavior.
- **`memcached` cookbook `~> 6.0`**: Use distribution packages and service/configuration tasks or a vetted, pinned Ansible role/collection. Confirm desired listen address, memory, and access policy; the reviewed recipe only includes the cookbook.
- **`redisio` cookbook `~> 7.2.4`**: Replace with a supported Redis package/service role and explicit configuration. Avoid reproducing the post-install text-edit workaround without understanding why those directives are emitted and testing the desired Redis version.
- **FastAPI Python packages**: Current install is driven by the upstream repository's `requirements.txt` using pip. Pin the application revision and package dependencies; use a virtual environment and controlled deployment process rather than installing unconstrained dependencies during every configuration run.
- **PostgreSQL**: Replace raw SQL shell commands with idempotent PostgreSQL modules (for example, `community.postgresql`) and explicit database/user state. Confirm supported PostgreSQL version and authentication/local access requirements.
- **Linux services and firewall**: Map UFW/fail2ban/SSH/sysctl behavior to modules/collections compatible with the target OS (for example, `ansible.posix` and a maintained fail2ban approach). Fedora/RHEL typically requires firewalld and different package/service conventions; select one platform strategy rather than assuming UFW.

### Security Considerations

- **Embedded credentials**: `cookbooks/cache/recipes/default.rb` contains a literal Redis `requirepass` value. `cookbooks/fastapi-tutorial/recipes/default.rb` embeds a PostgreSQL password in SQL and in the generated database URL. Treat these values as exposed: rotate them, remove them from source/history as appropriate, and provide new secrets through Ansible Vault or an approved external secret manager. Do not put secrets in inventory committed in clear text or task command lines that may be logged.
- **Application service privilege and exposure**: The FastAPI systemd unit runs as `root` and binds Uvicorn to `0.0.0.0:8000`; no firewall opening for 8000 is shown. Decide whether the service should run under a dedicated unprivileged account and whether it should be reachable only through a reverse proxy. Protect `.env` with restrictive ownership/mode and avoid rendering secret values into world-readable files.
- **TLS certificates**: The Nginx cookbook generates self-signed 2048-bit RSA certificates valid for 365 days, with private keys under `/etc/ssl/private`. They are described as development certificates and will trigger client warnings. Production migration should use an approved certificate lifecycle/secret process, enforce private-key ownership/mode, and avoid exposing keys in logs or artifacts.
- **Nginx security**: Preserve and test TLS protocol/cipher settings, HSTS, security headers, rate limiting, request-size/time limits, and hidden-file protections. Review the permissive `'unsafe-inline'` CSP and legacy `X-XSS-Protection` header before treating the existing settings as a security baseline. Ensure redirect and TLS configuration are syntactically valid and behave as intended.
- **Host hardening and firewall**: Current configuration enables fail2ban and UFW, denies incoming traffic by default, permits SSH/HTTP/HTTPS, disables root SSH login and password authentication, and applies sysctl settings. Validate that the Ansible implementation cannot lock out operators, that the correct firewall is used for the target OS, and that only necessary ports are allowed.
- **Secret inventory per module**: `cache` has a hardcoded Redis password; `fastapi-tutorial` has a hardcoded database password and corresponding `.env` connection URL. `nginx-multisite` references private-key paths but generates development keys rather than loading an external secret. No Chef Vault or encrypted data bag mechanism was found in the reviewed files.
- **Supply-chain and repeatability**: The app clones the `main` branch and runs pip against the repository requirements file; Chef dependencies are version constrained but no lockfile was identified. Pin source revisions and dependencies, verify artifacts, and define update/patch ownership.

### Technical Challenges

- **OS/platform mismatch**: Fedora 42 in Vagrant conflicts with `apt-get` in the bootstrap script and Debian-style Nginx paths, `www-data`, and UFW in cookbook recipes. The metadata also advertises old Ubuntu/CentOS ranges, not a verified current target. Resolve the supported OS matrix first, then build and test one consistent platform implementation.
- **Idempotence and imperative workarounds**: Redis configuration edits, SSH `sed` commands, firewall shell checks, and PostgreSQL SQL commands may not be safely repeatable or portable. Replace them with state-oriented Ansible modules/configuration and tests; account for existing managed hosts and migration from prior Chef state.
- **Application deployment completeness**: The cookbook clones source and creates a service, but does not establish a dedicated runtime user or show explicit application upgrade/rollback behavior, deployment versioning, or health checks. Confirm expected application lifecycle and database initialization before translating it.
- **Nginx configuration details**: Site definitions and roots have conflicting defaults between `solo.json` and cookbook attributes. Templates use Debian-specific enabled/available directories, while the main recipe also installs content using `node['nginx']['sites']`. Normalize inputs, validate paths, and test rendered configuration with `nginx -t` before reload.
- **Configuration drift and unclear dependencies**: `nginx` is declared in Berksfile but the top-level run list invokes the local `nginx-multisite` cookbook; determine whether transitive use or the unused dependency is intentional. Similarly confirm the external cache cookbooks' configuration expectations.
- **Coordination and operational cutover**: Agree on OS, application ownership, secret storage, certificate issuance, and maintenance windows with platform, application, and security owners. Keep Chef and Ansible from concurrently managing the same files/services during transition; use staged hosts, backups, rollback playbooks, and a defined source-of-truth handoff.

### Migration Order

1. **Foundation and decisions**: Confirm target OS/version, Ansible execution model, inventory/environment boundaries, secret backend, and intended Nginx roots. Establish role conventions, linting, integration tests, and CI before changing host state.
2. **nginx-multisite**: Migrate the central web and host-hardening behavior, resolving OS-specific paths and firewall semantics first. Validate HTTP/HTTPS, certificate handling, headers, and SSH recovery on disposable VMs.
3. **cache**: Migrate Memcached and Redis after selecting supported packages and a secure credentials source. Replace the Redis configuration hack, rotate the existing password, and validate service persistence/authentication.
4. **fastapi-tutorial**: Migrate application, PostgreSQL, and systemd configuration once secret handling and the OS baseline are established. Pin the source revision; test database provisioning, service health, restart, and rollback.
5. **Cutover and decommissioning**: Run Ansible in check/staging mode, compare effective configuration, perform a canary rollout, then transfer ownership and retire Chef provisioning/dependency artifacts only after acceptance.

### Assumptions

- The three directories under `cookbooks/` are the complete local Chef cookbook inventory; the repository tree contains no Puppet, Salt, PowerShell, or BladeLogic modules.
- The Vagrant Fedora 42/libvirt setup is a development/test environment, not definitive evidence of the production target OS.
- The metadata's Ubuntu/CentOS support declarations are claims, not evidence of successful testing on those versions; the existing implementation may depend on Debian-style paths and packages.
- The placeholder-looking passwords are nevertheless treated as compromised credentials because they are literal values in source; rotation is required before production use.
- Self-signed TLS certificates are intended for development because the recipe explicitly generates them and the provisioning script warns of browser SSL warnings. Production certificate authority and renewal requirements remain unknown.
- The FastAPI app's required production deployment model, database version, source revision, and public exposure requirements are not specified in the reviewed files.
- Nginx site root values conflict: solo attributes specify `/var/www/...`, while cookbook defaults specify `/opt/server/...`; neither is assumed to be authoritative.
- No cloud platform, production inventory, CI pipeline, Ansible baseline, formal service SLO, or change-management procedure was identified in the reviewed files; these must be supplied by stakeholders.
- Estimate assumes the migration preserves intended behavior rather than redesigning application architecture. Production hardening, certificate procurement, data migration, and major application changes may extend the timeline.
