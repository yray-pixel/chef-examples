

## Adversarial Review Findings

**Agent:** Analysis gap hunter

**Summary:** The migration plan contains critical security issues (service running as root, hard‑coded credentials) and lacks rollback, retry, idempotency, firewall, logging, and health‑check failure handling, making it brittle for production use.

### [CRITICAL] `migration‑plan‑fastapi‑tutorial.md` – Systemd unit definition (lines 104‑108)

FastAPI service runs as `root` (`User=root`).

**Evidence:**
```
`User=root` is explicitly set in the systemd unit.
```

### [CRITICAL] Entire plan – Credential handling (lines 131‑144)

Hard‑coded database password stored in plain text in the recipe and `.env` file.

**Evidence:**
```
**Detection Summary**: 1 credential detected across 2 files (hard‑coded).
```

### [CRITICAL] `migration‑plan‑fastapi‑tutorial.md` – Service start order (lines 115‑121)

No rollback / cleanup strategy if the FastAPI service fails to start after installation.

**Evidence:**
```
The plan simply “Enables and starts the FastAPI application service” with no mention of undoing partially‑created resources.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Git clone (line 62‑63)

No retry or error handling for the `git` resource.

**Evidence:**
```
The plan lists the `git` action but does not mention any `retries`, `retry_delay`, or verification that the repository was cloned successfully.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Package installation (line 54‑55)

No verification that required OS packages installed correctly; missing retry/ignore‑failure handling.

**Evidence:**
```
The plan only lists the packages; there is no mention of handling failed `apt`/`yum` installs.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Database creation (lines 76‑84)

Idempotency is only hinted (`|| true` logic) but the plan does not explain how duplicate runs are safe.

**Evidence:**
```
“Idempotent (uses `|| true` logic).”
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Network exposure (lines 156‑157)

No firewall / SELinux configuration to allow traffic on ports 5432 / 8000.

**Evidence:**
```
The “Service endpoints to check” section lists ports but there is no step to open them.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Systemd reload notification (line 114)

Ambiguous notification ordering – the plan notes “Notifies `execute[systemd_reload]` immediately after write” but does not show the `subscribes`/`notifies` semantics.

**Evidence:**
```
No explicit `notifies` line in the markdown; only a description.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Log handling (no section)

Missing log rotation / centralised logging configuration for the FastAPI process.

**Evidence:**
```
No mention of `/etc/logrotate.d/` or syslog forwarding.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Health‑check handling (lines 193‑195)

Health‑check is only a manual `curl` command; no automated failure response.

**Evidence:**
```
“Perform an HTTP health check” – but nothing about what to do if it fails.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Python version specificity (line 55)

No explicit Python version pinning – only `python3` package is installed.

**Evidence:**
```
“Installs required system packages: `python3` …”.
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Directory ownership (lines 58‑60)

Application directory owned by `root` while the service runs (currently) as `root`. If we change the service user (as recommended), the directory ownership will be incorrect.

**Evidence:**
```
“Owner/Group: `root` / `root`.”
```

### [WARNING] `migration‑plan‑fastapi‑tutorial.md` – Dependency on external Git repository (line 63)

No fallback or pinning to a specific commit/tag; a future change in the upstream repo could break the install.

**Evidence:**
```
“Clones repository `https://github.com/dibanez/fastapi_tutorial.git` (branch `main`).”
```

---