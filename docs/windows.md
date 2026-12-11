# Running on Windows

The stack runs on Windows 10/11 through Docker Desktop with the WSL 2 backend. The containers are the same Linux images, so only the setup scripts differ: use the PowerShell versions in `scripts\`.

| Linux / macOS | Windows (PowerShell) |
| --- | --- |
| `./scripts/pre-setup.sh` | `powershell -ExecutionPolicy Bypass -File .\scripts\pre-setup.ps1` |
| `./scripts/post-setup.sh` | `powershell -ExecutionPolicy Bypass -File .\scripts\post-setup.ps1` |
| `./scripts/healthcheck.sh` | `powershell -ExecutionPolicy Bypass -File .\scripts\healthcheck.ps1` |

`-ExecutionPolicy Bypass` applies to that one command only; it does not change your system policy. The scripts work in Windows PowerShell 5.1 and PowerShell 7.

## 1. Before you start

1. Install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/) and choose the **WSL 2** backend.
2. Start Docker Desktop and wait for "Engine running". It must be in **Linux containers** mode (the default).
3. Give Docker enough memory. With WSL 2, Docker can use at most what WSL is allowed. Create or edit `%UserProfile%\.wslconfig`:

    ```ini
    [wsl2]
    memory=16GB
    ```

    Then run `wsl --shutdown` and restart Docker Desktop. `pre-setup.ps1` shows how much memory Docker sees.
4. Install Git for Windows. Clone the repo to a short path on a local drive, for example `C:\n8n-linkedin`. Avoid OneDrive-synced folders: syncing the model files is slow and can lock them.

## 2. Install

```powershell
git clone https://github.com/samirdash4u/n8n-linkedin-automated-post.git C:\n8n-linkedin
cd C:\n8n-linkedin

powershell -ExecutionPolicy Bypass -File .\scripts\pre-setup.ps1   # creates folders and .env
notepad .env                                                        # review; defaults to http://localhost:5678
powershell -ExecutionPolicy Bypass -File .\scripts\pre-setup.ps1   # validates

docker compose up -d
powershell -ExecutionPolicy Bypass -File .\scripts\post-setup.ps1  # models, checkpoint, health check
```

On Windows, `pre-setup.ps1` sets `N8N_HOST=localhost` and `N8N_PUBLIC_URL=http://localhost:5678`, because Docker Desktop publishes ports on your PC. That is also the easiest redirect URL for the LinkedIn app, since LinkedIn accepts `http://localhost`. Change both only if you will open n8n from another computer.

Then continue with [linkedin-app-setup.md](linkedin-app-setup.md) and [post-install.md](post-install.md). Everything in n8n is the same as on Linux.

## 3. Windows-specific notes

- **Line endings.** `comfy/supervisor-comfyui.sh` is mounted into the ComfyUI container and must have LF line endings. The repo's `.gitattributes` keeps it that way, and `pre-setup.ps1` converts it if a Git setting changed it to CRLF. If ComfyUI logs `/bin/bash^M: bad interpreter`, run `pre-setup.ps1` again and `docker compose restart comfyui`.
- **Editing `.env`.** Notepad on Windows 10 may save with a BOM, which makes Compose misread the first line (`TZ`). Save as "UTF-8" (not "UTF-8 with BOM"), or use VS Code.
- **Folder ownership.** Linux needs `chown 1000:1000 n8n`; Docker Desktop handles permissions on Windows folders, so the script skips that step.
- **Performance.** Bind-mounted Windows folders are slower than Linux ones, and image generation runs on the CPU. Expect a few minutes per image. For better speed, clone the repo inside WSL (`\\wsl$\Ubuntu\home\<you>\...`) and use the Linux `.sh` scripts from a WSL terminal instead.
- **Keep it running.** The schedule only fires while the PC is on and Docker Desktop is running. Turn on Docker Desktop's "Start when you sign in" and stop Windows from sleeping if you rely on the schedule.
- **Firewall.** Nothing needs opening while you use `localhost`. If you open n8n from another computer, allow inbound TCP 5678 in Windows Defender Firewall for your private network only.

## 4. Troubleshooting on Windows

| Symptom | Fix |
| --- | --- |
| `running scripts is disabled on this system` | Use the `powershell -ExecutionPolicy Bypass -File ...` form shown above |
| `Docker is not running` | Start Docker Desktop and wait for "Engine running" |
| `Docker is in Windows containers mode` | Docker tray icon -> Switch to Linux containers |
| Containers stop with `OOMKilled` | Raise `memory=` in `.wslconfig`, then `wsl --shutdown` |
| `/bin/bash^M: bad interpreter` in ComfyUI logs | See "Line endings" above |
| `curl.exe` not found during checkpoint download | Windows older than 10 (1803); download the file from the URL in `post-setup.ps1` into `comfy\models\checkpoints\` by hand |
| Checkpoint download stopped part-way | Run `post-setup.ps1` again; it resumes the `.part` file |

For everything else, use [troubleshooting.md](troubleshooting.md). Its `docker compose` commands work unchanged in PowerShell; for the `probe` helper, run `.\scripts\healthcheck.ps1` instead.
