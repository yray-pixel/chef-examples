# MIGRATION FROM CHEF TO ANSIBLE

## Executive Summary

This repository is a small Chef Solo/Vagrant infrastructure repository containing three independent cookbooks: Nginx multi-site/security/SSL configuration, Memcached and Redis caching services, and a FastAPI tutorial application backed by PostgreSQL. The migration is moderate in complexity despite the small module count: most tasks map directly to Ansible modules, but recipe ordering, secrets, firewall/SSH hardening, TLS lifecycle, and systemd/application deployment need careful validation. The Vagrant target is Fedora 42 while its provisioning script uses Debian/Ubuntu `apt-get`, and cookbook metadata claims Ubuntu/CentOS support; this platform mismatch must be resolved before porting or testing. A focused migration is estimated at approximately 1–2 weeks for implementation, validation, and coordination, assuming a single target OS and no production-specific requirements emerge.

## Module Migration Plan

This repository contains Chef cookbooks that need individual migration planning:

### MODULE INVENTORY

**CRITICAL PATH VERIFICATION:** Paths below are present in the supplied repository tree; each cookbook's primary default recipe and metadata were reviewed.

- **cache**:
    - Description: Installs and configures Memcached and Redis, including a Redis log directory, Redis server authentication, and a compatibility edit to generated Redis configuration.
    - Path: `cookbooks/cache`
    - Technology: Chef
    - Key Features: Includes external Memcached and RedisIO recipes; Redis listens on port 6379; post-generation Ruby block removes several replica-related directives; enables RedisIO.

- **fastapi-tutorial**:
    - Description: Deploys the FastAPI tutorial application from a GitHub repository, creates a Python virtual environment, installs Python requirements, provisions PostgreSQL and a database/user, and runs Uvicorn through systemd.
    - Path: `cookbooks/fastapi-tutorial`
    - Technology: Chef
    - Key Features: Git checkout of the `main` branch; Python 3/pip/venv dependencies; PostgreSQL database `fastapi_db`; root-run service bound to `0.0.0.0:8000`; writes a `.env` file.

- **nginx-multisite**:
    - Description: Configures Nginx virtual hosts for three sites, serves bundled static test pages, enables HTTPS with locally generated self-signed certificates, and applies host security controls.
    - Path: `cookbooks/nginx-multisite`
    - Technology: Chef
    - Key Features: `test.cluster.local`, `ci.cluster.local`, and `status.cluster.local` sites; Nginx templates and enabled-site links; Fail2ban, UFW, sysctl hardening, SSH root/password-login restrictions; per-site 2048-bit RSA self-signed certificates.

### Infrastructure Files

- `Berksfile`: Chef Supermarket source, local cookbook declarations, and external cookbook constraints (`nginx`, `memcached`, `redisio`). Convert required cookbook behavior into Ansible roles/collections; do not assume each Chef dependency has an Ansible equivalent.
- `Vagrantfile`: Defines a `generic/fedora42` guest, libvirt provider, 2 GiB/2 CPU VM, private network address `192.168.121.10`, and forwarded HTTP/HTTPS ports. Reuse or replace as a migration test harness after resolving OS mismatch.
- `solo.json`: Chef Solo run list and deployment data, including site names/document roots, SSL paths, and security toggles. Translate these to Ansible inventory/group vars or role defaults/vars, and separate secrets from ordinary configuration.
- `solo.rb`: Chef Solo cache and cookbook paths. No direct Ansible runtime equivalent; replace with project inventory, configuration, and role layout.
- `vagrant-provision.sh`: Installs Chef/Berkshelf, vendors cookbook dependencies, and runs `chef-solo`. Replace with Ansible provisioning/inventory invocation. It uses `apt-get` although the Vagrant box is Fedora, a current bootstrap blocker.
- `cookbooks/nginx-multisite/attributes/default.rb`: Cookbook defaults for sites, certificate locations, and security flags. Migrate as Ansible role defaults, with environment-specific values in inventory.
- `cookbooks/nginx-multisite/recipes/{nginx,security,ssl,sites}.rb`: Supporting recipes describing the main Nginx configuration and security/SSL/site behavior. Implement as cohesive tasks/handlers or split roles where ownership warrants.
- `cookbooks/nginx-multisite/templates/`: Nginx, virtual-host, security, Fail2ban, and sysctl templates. Port to Jinja2 only after verifying desired distro-specific configuration paths and directives.
- `cookbooks/nginx-multisite/files/default/`: Static index pages for the CI, status, and test sites; copy as static assets with explicit ownership and permissions.
- `cookbooks/nginx-multisite/resources/lineinfile.rb`: Custom Chef resource for line edits with optional backup. Prefer Ansible `lineinfile`/`blockinfile` or managed templates; review semantics before replacement.

### Target Details

- **Operating System**: The explicit Vagrant image is Fedora 42, but the provisioning script uses `apt-get`; cookbooks advertise Ubuntu 18.04+ and CentOS 7+. Other implementation details (such as `www-data`, UFW, and `ssh` service names) appear Debian-oriented. The target is therefore ambiguous and must be standardized. Do not assume RHEL 9 as a deployment target until platform owners decide; if unresolved, use RHEL 9 as the planning baseline and validate all packages, paths, and service names.
- **Virtual Machine Technology**: Vagrant with the libvirt provider, 2 CPUs and 2 GiB memory.
- **Cloud Platform**: Not specified. No cloud-provider configuration is evident in the reviewed infrastructure files.

## Migration Approach

### Key Dependencies to Address

- **nginx cookbook (`~> 12.0`)**: Declared in Berksfile but the reviewed local recipe installs the OS Nginx package directly and does not include the external cookbook. Determine whether it is actually required; use an Ansible-managed package plus templates/handlers or a vetted Nginx role.
- **memcached (`~> 6.0`)**: Included by `cache`; replace with Ansible package/service tasks or a maintained collection role, pinning versions compatible with the chosen OS.
- **redisio (`~> 7.2.4`)**: Included by `cache` and handles Redis server setup. Replace with a maintained Redis role or explicit package/config/service tasks. The Ruby post-edit workaround indicates generated configuration compatibility concerns; verify the intended Redis version and directives rather than mechanically porting the edit.
- **FastAPI source and Python dependencies**: The cookbook clones `https://github.com/dibanez/fastapi_tutorial.git` at mutable `main`, then installs `requirements.txt`. Pin a reviewed commit/release and use a controlled Python dependency process/lock file before production use.
- **PostgreSQL**: Installed from the OS packages; migrate database/user operations to idempotent Ansible PostgreSQL modules (and required Python driver), avoiding shell SQL with `|| true`.
- **Ansible runtime and collections**: Establish supported `ansible-core` and collection versions, execution environment, linting, and dependency lock strategy; none is currently defined in the source repository.

### Security Considerations

- **Hardcoded credentials**: `cookbooks/cache/recipes/default.rb` embeds Redis password `redis_secure_password_123`. `cookbooks/fastapi-tutorial/recipes/default.rb` embeds the PostgreSQL password `fastapi_password` in SQL commands and its `.env`/database URL. Rotate these values and store replacements in Ansible Vault or an approved secret manager; avoid committing decrypted values or logging them.
- **Credential file protections**: The FastAPI `.env` file is created mode `0644` and the application runs as root. Restrict the file to the service account, run the service as a dedicated unprivileged user, and review filesystem ownership and access.
- **TLS certificates**: The Nginx cookbook generates self-signed per-host 2048-bit RSA certificates valid for 365 days and stores keys under `/etc/ssl/private` with root/`ssl-cert` ownership and mode `0640`. This is appropriate only for development; production needs an explicit trusted certificate issuance/renewal and private-key distribution process. Avoid silently regenerating or replacing existing keys during configuration runs.
- **Network exposure**: FastAPI listens on all interfaces at port 8000. The UFW rules allow SSH/HTTP/HTTPS but do not explicitly restrict application access. Decide whether the app should be private behind Nginx and apply firewall rules accordingly.
- **Host hardening**: Preserve and validate Fail2ban, default-deny firewall policy, SSH root-login/password-auth restrictions, and sysctl settings. Ensure access recovery before disabling SSH authentication methods, particularly when applying remotely. Check whether UFW is appropriate on Fedora/RHEL (firewalld is more typical).
- **Service privilege and idempotency**: Root-run FastAPI, shell-based `sed` edits, and SQL statements guarded by `|| true` obscure failures and may not be idempotent. Replace with dedicated users and purpose-built Ansible modules.
- **Secret patterns found**: Redis authentication secret and PostgreSQL application database credentials are visible in reviewed recipe content. No Chef Vault or encrypted data bag references were found. Certificate private-key paths are configured, and certificates are generated rather than imported.

### Technical Challenges

- **Operating-system inconsistency**: Fedora 42 Vagrant image conflicts with `apt-get` bootstrap and Debian-specific ownership/service assumptions; cookbook metadata spans Ubuntu and CentOS as well. Select and test a supported OS before implementation, then adapt package names, firewall, SSH service, paths, and web user.
- **Chef convergence to Ansible idempotency**: The custom Redis config mutation, arbitrary `execute` resources, `|| true` SQL, and direct SSH config edits need redesign around declarative modules and controlled handlers. Validate repeat-run behavior and failure reporting.
- **Cross-role ordering and service readiness**: Nginx TLS/site setup, cache service availability, and PostgreSQL/application startup have ordering requirements. Express these explicitly with role dependencies, handlers, and readiness checks; avoid relying on Chef run-list side effects.
- **Nginx configuration compatibility**: Existing templates, static content paths, and site data must be checked together. The Nginx recipe's document roots may be overridden by `solo.json`; preserve the intended environment values and verify SSL-enabled virtual host behavior before cutover.
- **Application deployment reproducibility**: A moving Git branch and unpinned `pip install -r` can change deployed software without infrastructure changes. Pin application revisions and dependencies, and define upgrade/rollback policy.
- **Validation and access risk**: Firewall/SSH hardening can interrupt remote access. Test first in the Vagrant lab with console recovery and assert expected ports, site responses, certificates, service state, and repeat-run idempotence.

### Migration Order

1. **Foundation and platform decision**: Resolve Fedora-versus-Ubuntu/RHEL targeting, establish Ansible inventories, supported versions, secrets policy, and a reproducible test environment.
2. **`nginx-multisite`**: Port static content, Nginx templates/sites, and handlers first; validate plain HTTP and development TLS. Migrate security controls as a separately tested phase after access safeguards are in place.
3. **`cache`**: Migrate Memcached and Redis installation/configuration, inject Redis authentication through Vault, and test behavior/version compatibility independently.
4. **`fastapi-tutorial`**: Deploy PostgreSQL and the application with pinned source/dependencies, an unprivileged service account, protected environment configuration, and explicit database readiness. Validate the app both directly and, if intended, behind Nginx.
5. **Integrated verification and cutover**: Run all roles together, test clean provisioning and repeated convergence, document operations/rollback, then retire Chef provisioning only after stakeholder acceptance.

### Assumptions

- The three directories under `cookbooks/` are the complete local Chef cookbook inventory; no truncated tree or additional cookbooks were indicated.
- Chef Solo and Berkshelf are the source deployment mechanisms based on `solo.rb`, `solo.json`, and `vagrant-provision.sh`.
- `solo.json` is intended to provide environment configuration, but its site document roots (`/var/www/...`) differ from cookbook defaults (`/opt/server/...`); confirm which values are authoritative.
- `solo.json` declares UFW enabled, but the security recipe installs/enables it without visibly consulting that flag. Confirm desired conditional behavior.
- The Nginx cookbook dependency in Berksfile may be unused by the reviewed recipes; determine whether it supplies any required behavior elsewhere before removing it.
- Self-signed certificates are presented as development certificates; production certificate requirements, domain ownership, and renewal responsibilities are unspecified.
- The supplied Vagrant networking comments and provisioning completion output use different IP examples; verify actual test access and DNS/hosts setup.
- No production inventory, deployment environments, business availability targets, rollback plan, Ansible conventions, or external secret manager are specified. These must be agreed before production cutover.
- The timeline estimate assumes a small team and one validated target platform; supporting multiple Linux families or production-grade certificate/application delivery will increase scope.

**Coordination guidance:** Assign an infrastructure owner to decide the target OS and Ansible standards; have application/database owners confirm FastAPI revision, database behavior, credentials, and service account; and have security/network owners approve firewall, SSH, Redis exposure, and certificate policy. Keep the existing Chef and new Ansible paths available in parallel during testing, track configuration parity and exceptions, and document the final operational and rollback procedures before cutover.
