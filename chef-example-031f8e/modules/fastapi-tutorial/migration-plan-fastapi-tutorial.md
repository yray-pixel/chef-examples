---
source-path: cookbooks/fastapi-tutorial
---

# Migration Plan: fastapi-tutorial

**TLDR**: This cookbook provisions a FastAPI tutorial application written in Python. It installs required system packages, creates a Python virtual environment, clones the tutorial repository, sets up a PostgreSQL database and user, writes a `.env` file with database credentials, creates a systemd service unit for the FastAPI app (listening on port 8000), and ensures both PostgreSQL and the FastAPI service are enabled and started.

## Service Type and Instances

**Service Type**: Application Server (Python FastAPI) with a PostgreSQL database backend  

**Configured Instances**:
- **FastAPI application instance**: FastAPI tutorial service managed by systemd (`fastapi-tutorial.service`).
  - Location/Path: `/opt/fastapi-tutorial`
  - Port/Socket: TCP 8000 (`0.0.0.0:8000`)
  - Key Config: systemd unit file, virtual environment at `/opt/fastapi-tutorial/venv`, `.env` file with DB connection string.
- **PostgreSQL database instance**: System PostgreSQL service (`postgresql.service`).
  - Location/Path: default PostgreSQL data directory (managed by the OS package)
  - Port/Socket: TCP 5432 (default)
  - Key Config: database `fastapi_db`, owned by user `fastapi`, password defined in recipe (hard‑coded).

## File Structure

**MANDATORY: Preserve this section from the original plan.**

```
Recipes:
recipes/default.rb

Providers:
*(none used)*

Templates:
*(none – file resources use inline content)*

Attributes:
attributes/default.rb   # (may exist even if empty; listed for completeness)

Files:
*(none deployed via `cookbook_file` or `remote_file`)*
```

## Module Explanation

The cookbook performs operations in this exact order:

1. **Install required system packages** (`cookbooks/fastapi-tutorial/recipes/default.rb`):
   - `package[python3]`
   - `package[python3-pip]`
   - `package[python3-venv]`
   - `package[git]`
   - `package[postgresql]`
   - `package[postgresql-contrib]`
   - `package[libpq-dev]`

2. **Create application directory**:
   - `directory[/opt/fastapi-tutorial]` (owner: root, group: root, mode: 0755, recursive)

3. **Clone the FastAPI tutorial repository**:
   - `git[/opt/fastapi-tutorial]` (repo: `https://github.com/dibanez/fastapi_tutorial.git`, revision: `main`, action: `sync`)

4. **Create a Python virtual environment**:
   - `execute[create_venv]` – runs `python3 -m venv /opt/fastapi-tutorial/venv` (idempotent)

5. **Install Python dependencies**:
   - `execute[install_dependencies]` – runs `/opt/fastapi-tutorial/venv/bin/pip install -r /opt/fastapi-tutorial/requirements.txt` with working directory `/opt/fastapi-tutorial`

6. **Enable and start PostgreSQL service**:
   - `service[postgresql]` – actions `[:enable, :start]`

7. **Create PostgreSQL user and database**:
   - `execute[create_db_user]` – runs three `psql` commands to create user `fastapi` (password **<REDACTED>**), create database `fastapi_db`, and grant privileges. Commands are idempotent.

8. **Write application environment file**:
   - `file[/opt/fastapi-tutorial/.env]` – inline content:
     ```
     PROJECT_NAME="FastAPI Tutorial"
     API_VERSION=1.0.0
     DATABASE_URL=postgresql://fastapi:<REDACTED>@localhost/fastapi_db
     ```
     Mode `0644`, owned by root.

9. **Create systemd service unit for FastAPI**:
   - `file[/etc/systemd/system/fastapi-tutorial.service]` – inline content:
     ```
     [Unit]
     Description=FastAPI Tutorial Service
     After=network.target postgresql.service

     [Service]
     Type=simple
     User=root
     WorkingDirectory=/opt/fastapi-tutorial
     Environment="PATH=/opt/fastapi-tutorial/venv/bin"
     ExecStart=/opt/fastapi-tutorial/venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
     Restart=always

     [Install]
     WantedBy=multi-user.target
     ```
     Mode `0644`, owned by root, notifies `execute[systemd_reload]` immediately.

10. **Reload systemd daemon** (triggered by the file resource above):
    - `execute[systemd_reload]` – command `systemctl daemon-reload`, action `:nothing` (runs only when notified).

11. **Enable and start FastAPI service**:
    - `service[fastapi-tutorial]` – actions `[:enable, :start]`

**Resource Summary**
- Packages: 7
- Directory: 1
- Git: 1
- Execute: 4
- Service: 2
- File: 2

No custom resources, loops, or conditional branches are used.

## Dependencies

**External cookbook dependencies**: None (standard Chef resources only)

**System package dependencies**:
- python3
- python3-pip
- python3-venv
- git
- postgresql
- postgresql-contrib
- libpq-dev

**Service dependencies**:
- `postgresql.service` (must be running before FastAPI starts)
- `systemd` (for managing the FastAPI service)

## Credentials

**Detection Summary**: 1 credential detected across 2 files.

**Source**:
  - **Provider**: None detected
  - **URL**: N/A
  - **Path**: N/A

### PostgreSQL user password for `fastapi`
- **Variable(s)**: `fastapi_password` (hard‑coded string)
- **Inputs**: Used in `execute[create_db_user]` command line and in the `.env` file (`DATABASE_URL`)
- **Source file(s)**: `recipes/default.rb` (both the execute resource and the file resource)
- **Current storage**: Hardcoded in recipe (plain text) – **<REDACTED>**
- **Usage context**: Creates the PostgreSQL user `fastapi` and provides the connection string for the FastAPI application.

## Checks for the Migration

**Files to verify**:
- `/opt/fastapi-tutorial/.env`
- `/etc/systemd/system/fastapi-tutorial.service`
- `/opt/fastapi-tutorial` directory (cloned repository)
- Virtual environment at `/opt/fastapi-tutorial/venv`

**Service endpoints to check**:
- FastAPI HTTP endpoint – TCP **8000** (`0.0.0.0:8000`)
- PostgreSQL – TCP **5432** (default)

**Templates rendered**: None (file resources use inline content).

## Pre‑flight checks:
```bash
# 1. Verify systemd unit file exists and is correct
cat /etc/systemd/system/fastapi-tutorial.service

# 2. Reload systemd and check unit status
systemctl daemon-reload
systemctl status fastapi-tutorial.service

# 3. Verify FastAPI process is running
ps -ef | grep uvicorn | grep fastapi-tutorial

# 4. Health endpoint check (expects HTTP 200)
curl -I http://localhost:8000/health || echo "Health endpoint not responding"

# 5. Verify PostgreSQL service is active
systemctl status postgresql.service
ps -ef | grep postgres

# 6. Test database connectivity using the exact credentials (password redacted)
PGPASSWORD='<REDACTED>' psql -h localhost -U fastapi -d fastapi_db -c "SELECT version();"

# 7. Verify the .env configuration file contains the expected keys (password redacted)
grep -E 'PROJECT_NAME|API_VERSION|DATABASE_URL' /opt/fastapi-tutorial/.env

# 8. Ensure the virtual environment was created
[ -d /opt/fastapi-tutorial/venv ] && echo "Virtualenv exists" || echo "Missing venv"

# 9. Confirm required system packages are installed
dpkg -l python3 python3-pip python3-venv git postgresql libpq-dev | grep ^ii

# 10. Verify the application directory contains the cloned repo
ls -l /opt/fastapi-tutorial | head -n 10
```