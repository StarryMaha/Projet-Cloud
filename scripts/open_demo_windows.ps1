# Run this in PowerShell ON WINDOWS after the VM script prints READY.
# It opens the phpLDAPadmin tunnel and all demo pages for you.
$key = 'C:\Users\admin\.ssh\opencode_vm_ed25519'

$listener = Get-NetTCPConnection -LocalPort 8443 -State Listen -ErrorAction SilentlyContinue
if (-not $listener) {
    Start-Process ssh -ArgumentList @('-i', $key, '-p', '2222', '-L', '8443:127.0.0.1:443', '-N', 'ubuntucloud@127.0.0.1') -WindowStyle Hidden
    Start-Sleep -Seconds 3
}

Start-Process 'http://127.0.0.1:30080/login'
Start-Process 'http://127.0.0.1:30080/health'
Start-Process 'http://127.0.0.1:8080'
Start-Process 'https://127.0.0.1:8443/'

Write-Output 'All demo pages opened. The phpLDAPadmin tunnel is running in the background.'
