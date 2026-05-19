$GEMINI_KEYS = @(
    "AIzaSyCO-w2XzYE5_tCyjOFp1vy-z2O_33bYElY",
    "AIzaSyD3bZoe19RahfmGiGmgrytrc2cYHvcFLIc",
    "AIzaSyBBfIRadlhUJv9RnzmzwZac4FCfs6zLTTo"
)

# Path to the local exhausted keys cache
$CacheFile = Join-Path $PSScriptRoot ".gemini_cache.json"

# --- Cache handling functions ---

function Get-ExhaustedCache {
    if (Test-Path $CacheFile) {
        try {
            $content = Get-Content $CacheFile -Raw -ErrorAction SilentlyContinue
            if ($content) {
                return ConvertFrom-Json $content
            }
        } catch {}
    }
    return [pscustomobject]@{}
}

function Save-ExhaustedCache ($cache) {
    try {
        $cache | ConvertTo-Json | Set-Content $CacheFile -Force
    } catch {}
}

function Add-KeyToExhaustedCache ($key) {
    $cache = Get-ExhaustedCache
    $masked = $key.Substring(0, 15)
    if ($cache.PSObject.Properties[$masked]) {
        $cache.$masked = (Get-Date).ToString("o")
    } else {
        $cache | Add-Member -MemberType NoteProperty -Name $masked -Value ((Get-Date).ToString("o"))
    }
    Save-ExhaustedCache $cache
}

function Is-KeyExhaustedInCache ($key) {
    $cache = Get-ExhaustedCache
    $masked = $key.Substring(0, 15)
    if ($cache.PSObject.Properties[$masked]) {
        $timestampStr = $cache.$masked
        if ($timestampStr -as [datetime]) {
            $timestamp = [datetime]$timestampStr
            if (((Get-Date) - $timestamp).TotalHours -lt 12) {
                return $true
            }
        }
    }
    return $false
}

# --- Validation function (using a minimal generateContent request) ---

function Test-GeminiKeyValidity ($key) {
    if (Is-KeyExhaustedInCache $key) {
        return "Exhausted"
    }

    # We perform a minimal generateContent request to check actual generation quota
    $url = "https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=$key"
    $body = @{
        contents = @(
            @{
                parts = @(
                    @{ text = "ping" }
                )
            }
        )
    } | ConvertTo-Json -Depth 5

    try {
        $response = Invoke-RestMethod -Uri $url -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5 -ErrorAction Stop
        return "Active"
    } catch {
        if ($_.Exception -and $_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
        } else {
            $status = 0
        }

        if ($status -eq 400 -or $status -eq 403) {
            return "Invalid"
        } elseif ($status -eq 429) {
            Add-KeyToExhaustedCache $key
            return "Exhausted"
        } else {
            return "Unknown"
        }
    }
}

# --- GINGERDEUS LOGO ---
$logo = @'
       _                          _                
      (_)                        | |               
  __ _ _ _ __   __ _  ___ _ __ __| | ___ _   _ ___ 
 / _` | | '_ \ / _` |/ _ \ '__/ _` |/ _ \ | | / __|
| (_| | | | | | (_| |  __/ | | (_| |  __/ |_| \__ \
 \__, |_|_| |_|\__, |\___|_|  \__,_|\___|\__,_|___/
  __/ |         __/ |                              
 |___/         |___/                               
'@

Clear-Host
Write-Host $logo -ForegroundColor Magenta
Write-Host "`n--- Aider Gemini Manager ---`n" -ForegroundColor DarkGray

if ($GEMINI_KEYS.Count -eq 0) {
    Write-Host "[ERROR] Key list is empty." -ForegroundColor Red
    exit
}

# 1. Background validation of all keys
Write-Host "[INFO] Checking key status..." -ForegroundColor DarkGray
$keyStatuses = @()
$defaultIndex = 0
$foundDefault = $false

for ($i = 0; $i -lt $GEMINI_KEYS.Count; $i++) {
    $key = $GEMINI_KEYS[$i]
    $maskedKey = $key.Substring(0, 10) + "..."
    $status = Test-GeminiKeyValidity $key

    $statusText = ""
    $color = "Gray"

    if ($status -eq "Active") {
        $statusText = "[+] Active"
        $color = "Green"
        if (-not $foundDefault) {
            $defaultIndex = $i
            $foundDefault = $true
        }
    } elseif ($status -eq "Exhausted") {
        $statusText = "[-] Exhausted (Local Cache)"
        $color = "Yellow"
    } elseif ($status -eq "Invalid") {
        $statusText = "[x] Invalid Key"
        $color = "Red"
    } else {
        $statusText = "[?] Unknown (Network Error)"
        $color = "DarkGray"
        if (-not $foundDefault) {
            $defaultIndex = $i
            $foundDefault = $true
        }
    }

    $keyStatuses += [pscustomobject]@{
        Index = $i
        Masked = $maskedKey
        StatusText = $statusText
        Color = $color
        Status = $status
    }
}

Write-Host ""

# Print keys list and prompt for index
Write-Host "Available Gemini keys:" -ForegroundColor Cyan
foreach ($k in $keyStatuses) {
    Write-Host -NoNewline "  $($k.Index + 1). Key #$($k.Index + 1) ($($k.Masked)) - "
    Write-Host $k.StatusText -ForegroundColor $k.Color
}

$defaultDisplay = $defaultIndex + 1
$choice = Read-Host "`nWhich key to use? Enter number (1-$($GEMINI_KEYS.Count)) [default $defaultDisplay]"

# Resolve selected index
$index = $defaultIndex
if (-not [string]::IsNullOrWhiteSpace($choice) -and $choice -match "^\d+$") {
    $index = [int]$choice - 1
    if ($index -lt 0 -or $index -ge $GEMINI_KEYS.Count) {
        Write-Host "[WARNING] Invalid number. Using key #$defaultDisplay." -ForegroundColor Yellow
        $index = $defaultIndex
    }
}

# Model selection
Write-Host "`nSelect model:" -ForegroundColor Cyan
Write-Host "  1. gemini-3.5-flash (default)"
Write-Host "  2. gemini-3-flash-preview"
Write-Host "  3. gemini-2.5-flash-preview"
$modelChoice = Read-Host "Enter number (1-3)"

$mainModel = "gemini/gemini-3.5-flash"
if ($modelChoice -eq "2") {
    $mainModel = "gemini/gemini-3-flash-preview"
} elseif ($modelChoice -eq "3") {
    $mainModel = "gemini/gemini-2.5-flash-preview"
}

# Chat history transfer prompt
$clearHistory = Read-Host "`nTransfer chat history? (y/n) [default y]"
if ($clearHistory -eq "n") {
    Write-Host "[CLEAN] History will be cleared." -ForegroundColor Yellow
    $filesToRemove = @(".aider.chat.history.md", ".aider.input.history")
    foreach ($file in $filesToRemove) {
        if (Test-Path $file) { Remove-Item $file }
    }
} else {
    Write-Host "[SAVE] History will be preserved." -ForegroundColor Green
}

# Base Aider parameters
$aiderArgs = @("--no-show-model-warnings", "--yes-always", "--restore-chat-history")

# Add models
$aiderArgs += "--model"
$aiderArgs += $mainModel
$aiderArgs += "--weak-model"
$aiderArgs += "gemini/gemini-3.1-flash-lite-preview"

# Add passed arguments (excluding --clear)
foreach ($arg in $args) {
    if ($arg -ne "--clear") { $aiderArgs += $arg }
}

# Execution loop
while ($index -lt $GEMINI_KEYS.Count) {
    $currentKey = $GEMINI_KEYS[$index]
    $env:GEMINI_API_KEY = $currentKey
    
    Write-Host "`n[START] Starting Aider with key #$($index + 1)..." -ForegroundColor Green
    
    try {
        & aider $aiderArgs
        $exitCode = $LASTEXITCODE
    } catch {
        Write-Host "`n[ERROR] Failed to start Aider. Make sure it is installed and added to PATH." -ForegroundColor Red
        $exitCode = 1
    }
    
    if ($exitCode -eq 0) {
        break
    } else {
        Write-Host "`n[WARNING] Key #$($index + 1) failed. Quota might be exhausted." -ForegroundColor Yellow
        
        # Save failed key to local cache
        Add-KeyToExhaustedCache $currentKey
        
        $index++
        if ($index -lt $GEMINI_KEYS.Count) {
            $cont = Read-Host "Switch to key #$($index + 1)? (y/n)"
            if ($cont.ToLower() -ne 'y') { 
                break 
            }
        } else {
            Write-Host "[END] No more keys available." -ForegroundColor DarkGray
        }
    }
}
