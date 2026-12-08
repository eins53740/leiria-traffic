# Registers \BD\LeiriaTraffic\WebUI: runs the web UI on 127.0.0.1:8764 from logon on; Caddy publishes it on
# the LAN as https://vmhost1.secil.pt:8765 (wildcard.secil.pt certificate), so the firewall opens 8765.
# Stop it by hand with:  Stop-ScheduledTask -TaskPath '\BD\LeiriaTraffic\' -TaskName WebUI
# The task needs no elevation; the firewall rule does, so run it once elevated as well.
# Idempotent: re-running replaces both.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$port = 8765      # what the LAN sees: Caddy, HTTPS (C:\Users\bsdias\.openclaw\caddy\Caddyfile)
$appPort = 8764   # the app itself, bound to 127.0.0.1 behind Caddy

$action = New-ScheduledTaskAction -Execute "$repo\.venv\Scripts\pythonw.exe" `
    -Argument "-m leiria_traffic.cli serve --host 127.0.0.1 --port $appPort" -WorkingDirectory $repo
$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:COMPUTERNAME\bsdias"
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
$principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\bsdias" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskPath '\BD\LeiriaTraffic\' -TaskName WebUI -Action $action -Trigger $trigger `
    -Settings $settings -Principal $principal -Force `
    -Description "leiria-traffic web UI on https://vmhost1.secil.pt:$port via Caddy (LAN, access key in .env; app on 127.0.0.1:$appPort). Stop manually." | Out-Null

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { "registered task; firewall rule skipped (not elevated): re-run this script as administrator"; return }

# Private profile only: the plant (PLC/IND/ECS/DMZ) interfaces are Public and stay closed.
$rule = "leiria-traffic web UI (TCP-In $port)"
Get-NetFirewallRule -DisplayName $rule -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName $rule -Direction Inbound -Protocol TCP -LocalPort $port -Action Allow `
    -Profile Private | Out-Null
"registered task and firewall rule"
