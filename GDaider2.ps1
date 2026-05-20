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

# Путь к файлу конфигурации
$configPath = Join-Path $PSScriptRoot "config.json"

if (-not (Test-Path $configPath)) {
    Write-Host "[ERROR] Config file 'config.json' not found!" -ForegroundColor Red
    Write-Host "Please create config.json with your API keys and settings." -ForegroundColor Yellow
    exit
}

# Читаем конфигурацию
try {
    $config = Get-Content $configPath -Raw | ConvertFrom-Json
} catch {
    Write-Host "[ERROR] Failed to parse config.json. Make sure it is valid JSON." -ForegroundColor Red
    exit
}

$GEMINI_KEYS = $config.api_keys

if ($null -eq $GEMINI_KEYS -or $GEMINI_KEYS.Count -eq 0) {
    Write-Host "[ERROR] Key list in config.json is empty." -ForegroundColor Red
    exit
}

# Вывод списка ключей
Write-Host "Available Gemini keys:" -ForegroundColor Cyan
for ($i = 0; $i -lt $GEMINI_KEYS.Count; $i++) {
    $key = $GEMINI_KEYS[$i]
    if ($key.Length -gt 10) {
        $maskedKey = $key.Substring(0, 10) + "..."
    } else {
        $maskedKey = "***"
    }
    Write-Host "  $($i + 1). Key #$($i + 1) ($maskedKey)"
}

$defaultKeyIndex = 0
$choice = Read-Host "`nWhich key to use? Enter number (1-$($GEMINI_KEYS.Count)) [default $($defaultKeyIndex + 1)]"

$index = $defaultKeyIndex
if (-not [string]::IsNullOrWhiteSpace($choice) -and $choice -match "^\d+$") {
    $index = [int]$choice - 1
    if ($index -lt 0 -or $index -ge $GEMINI_KEYS.Count) {
        Write-Host "[WARNING] Invalid number. Using key #$($defaultKeyIndex + 1)." -ForegroundColor Yellow
        $index = $defaultKeyIndex
    }
}

# Динамическое меню выбора модели
Write-Host "`nSelect model:" -ForegroundColor Cyan
$models = $config.models
$defaultModelId = ""
$defaultModelIndex = 0

for ($i = 0; $i -lt $models.Count; $i++) {
    $model = $models[$i]
    $defText = ""
    if ($model.is_default) {
        $defText = " (default)"
        $defaultModelId = $model.model_id
        $defaultModelIndex = $i
    }
    Write-Host "  $($i + 1). $($model.display_name)$defText"
}

$modelChoice = Read-Host "Enter number (1-$($models.Count)) [default $($defaultModelIndex + 1)]"

$mainModel = $defaultModelId
if (-not [string]::IsNullOrWhiteSpace($modelChoice) -and $modelChoice -match "^\d+$") {
    $mIndex = [int]$modelChoice - 1
    if ($mIndex -ge 0 -and $mIndex -lt $models.Count) {
        $mainModel = $models[$mIndex].model_id
    } else {
        Write-Host "[WARNING] Invalid number. Using default model." -ForegroundColor Yellow
    }
}

# Вопрос про историю чата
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

# Формирование аргументов для Aider
$aiderArgs = @()
if ($null -ne $config.base_aider_args) {
    $aiderArgs += $config.base_aider_args
}

# Добавление моделей
$aiderArgs += "--model", $mainModel

if ($null -ne $config.weak_model -and $config.weak_model -ne "") {
    $aiderArgs += "--weak-model", $config.weak_model
}

# Добавление переданных в скрипт аргументов (кроме --clear)
foreach ($arg in $args) {
    if ($arg -ne "--clear") { $aiderArgs += $arg }
}

# Цикл выполнения и ротации ключей
while ($index -lt $GEMINI_KEYS.Count) {
    $currentKey = $GEMINI_KEYS[$index]
    $env:GEMINI_API_KEY = $currentKey
    
    Write-Host "`n[START] Starting Aider with key #$($index + 1) on model $mainModel..." -ForegroundColor Green
    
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
        Write-Host "`n[WARNING] Aider exited with an error or key #$($index + 1) failed." -ForegroundColor Yellow
        
        $index++
        if ($index -lt $GEMINI_KEYS.Count) {
            $cont = Read-Host "Switch to next key #$($index + 1)? (y/n)"
            if ($cont.ToLower() -ne 'y') { 
                break 
            }
        } else {
            Write-Host "[END] No more keys available." -ForegroundColor DarkGray
        }
    }
}