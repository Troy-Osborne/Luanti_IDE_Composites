param(
    [Parameter(Mandatory=$true)][string]$VpsHost,
    [string]$SshUser = 'root',
    [ValidateRange(1024,65535)][int]$LocalPort = 8765
)
$ErrorActionPreference = 'Stop'
if ($VpsHost -notmatch '^[A-Za-z0-9][A-Za-z0-9.-]*$' -or $SshUser -notmatch '^[A-Za-z0-9_][A-Za-z0-9_-]*$') {
    throw 'Use a DNS name or IPv4 address and a normal SSH username.'
}
Get-Command ssh -ErrorAction Stop | Out-Null
$forward = '127.0.0.1:{0}:127.0.0.1:18765' -f $LocalPort
Write-Host "Forwarding Windows port $LocalPort to VPS loopback 18765."
Write-Host 'Leave this window open. Ctrl+C disconnects without deleting received reports.'
& ssh -N -T -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -L $forward "$SshUser@$VpsHost"
if ($LASTEXITCODE -ne 0) { throw "SSH exited with code $LASTEXITCODE." }
