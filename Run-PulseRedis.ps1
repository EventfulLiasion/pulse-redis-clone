$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$runtimeRoot = Join-Path $env:LOCALAPPDATA 'PulseRedisClone\runtime\24.24.0'
$nodeExe = Join-Path $runtimeRoot 'node-v24.24.0-win-x64\node.exe'
$archive = Join-Path $runtimeRoot 'node-v24.24.0-win-x64.zip'
$archiveUrl = 'https://nodejs.org/dist/v24.24.0/node-v24.24.0-win-x64.zip'
$expectedSha256 = '97cde0e6f2bfc44422cdb37ea507ca06f257b8bd70852ee532d44684e46561fc'

function Find-UsableNode {
    $candidate = Get-Command node.exe -ErrorAction SilentlyContinue
    if (-not $candidate) { return $null }

    $versionText = (& $candidate.Source --version 2>$null | Select-Object -First 1)
    if ($versionText -match '^v(\d+)\.') {
        if ([int]$Matches[1] -ge 18) { return $candidate.Source }
    }
    return $null
}

$nodePath = Find-UsableNode
if (-not $nodePath) {
    if (-not (Test-Path -LiteralPath $nodeExe)) {
        Write-Host 'Node.js 18+ is not installed. Downloading the official portable Node.js runtime for this user...'
        New-Item -ItemType Directory -Force -Path $runtimeRoot | Out-Null
        if (-not (Test-Path -LiteralPath $archive)) {
            Invoke-WebRequest -Uri $archiveUrl -OutFile $archive
        }

        $actualSha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualSha256 -ne $expectedSha256) {
            Remove-Item -LiteralPath $archive -Force -ErrorAction SilentlyContinue
            throw "Node.js download checksum did not match. Expected $expectedSha256, got $actualSha256."
        }

        Expand-Archive -LiteralPath $archive -DestinationPath $runtimeRoot -Force
    }
    $nodePath = $nodeExe
}

if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'src\server.js'))) {
    throw 'Could not find src\server.js. Run this launcher from the extracted project folder.'
}

Set-Location -LiteralPath $projectRoot
$listener = $null
try {
    $listener = [System.Net.Sockets.TcpClient]::new()
    $listener.Connect('127.0.0.1', 6379)
    Write-Host 'A server is already listening on port 6379; connecting to it.'
}
catch {
    Write-Host 'Starting Pulse Redis server in a separate window...'
    Start-Process -FilePath $nodePath -ArgumentList @('src/server.js', '--port', '6379', '--dir', './data') -WorkingDirectory $projectRoot
    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Milliseconds 250
        $probe = [System.Net.Sockets.TcpClient]::new()
        try {
            $probe.Connect('127.0.0.1', 6379)
            $ready = $true
            break
        }
        catch { }
        finally { $probe.Dispose() }
    }
    if (-not $ready) { throw 'The server did not start on port 6379. Check the server window for details.' }
}
finally {
    if ($listener) { $listener.Dispose() }
}

Write-Host 'Connected. Type Redis commands below; use Ctrl+C to exit the client.'
& $nodePath 'src/cli.js' '--host' '127.0.0.1' '--port' '6379'
