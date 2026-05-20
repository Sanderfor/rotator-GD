$GEMINI_KEYS = @(
    "AIzaSyCO-w2XzYE5_tCyjOFp1vy-z2O_33bYElY",
    "AIzaSyD3bZoe19RahfmGiGmgrytrc2cYHvcFLIc",
    "AIzaSyBBfIRadlhUJv9RnzmzwZac4FCfs6zLTTo"
)

# --- ЛОГОТИП GINGERDEUS ---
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
    Write-Host "❌ Список ключей пуст." -ForegroundColor Red
    exit
}

# 1. Вывод списка ключей и запрос номера
Write-Host "Доступные ключи Gemini:" -ForegroundColor Cyan
for ($i = 0; $i -lt $GEMINI_KEYS.Count; $i++) {
    $maskedKey = $GEMINI_KEYS[$i].Substring(0, 10) + "..."
    Write-Host "  $($i + 1). Ключ #$($i + 1) ($maskedKey)"
}

$choice = Read-Host "`nКакой ключ использовать? Введите номер (1-$($GEMINI_KEYS.Count)) [по умолчанию 1]"

# Выбор модели
Write-Host "`nВыберите модель:" -ForegroundColor Cyan
Write-Host "  1. gemini-3.5-flash (по умолчанию)"
Write-Host "  2. gemini-3-flash-preview"
Write-Host "  3. gemini-2.5-flash-preview"
$modelChoice = Read-Host "Введите номер (1-3)"

$mainModel = "gemini/gemini-3.5-flash"
if ($modelChoice -eq "2") {
    $mainModel = "gemini/gemini-3-flash-preview"
} elseif ($modelChoice -eq "3") {
    $mainModel = "gemini/gemini-2.5-flash-preview"
}

# Запрос очистки контекста
$clearHistory = Read-Host "`nПереносить историю чата? (y/n) [по умолчанию y]"
if ($clearHistory -eq "n" -or $clearHistory -eq "т") {
    Write-Host "🧹 История будет очищена." -ForegroundColor Yellow
    $filesToRemove = @(".aider.chat.history.md", ".aider.input.history")
    foreach ($file in $filesToRemove) {
        if (Test-Path $file) { Remove-Item $file }
    }
} else {
    Write-Host "💾 История будет сохранена." -ForegroundColor Green
}

$index = 0
if (-not [string]::IsNullOrWhiteSpace($choice) -and $choice -match "^\d+$") {
    $index = [int]$choice - 1
    if ($index -lt 0 -or $index -ge $GEMINI_KEYS.Count) {
        Write-Host "⚠️ Неверный номер. Будет использован ключ #1." -ForegroundColor Yellow
        $index = 0
    }
}

# Базовые параметры (включая отключение ворнингов)
$aiderArgs = @("--no-show-model-warnings", "--yes-always", "--restore-chat-history")

# Добавляем модели
$aiderArgs += "--model"
$aiderArgs += $mainModel
$aiderArgs += "--weak-model"
$aiderArgs += "gemini/gemini-3.1-flash-lite-preview"

# Добавляем остальные переданные аргументы (минуя --clear, если он был, так как мы теперь обрабатываем очистку интерактивно)
foreach ($arg in $args) {
    if ($arg -ne "--clear") { $aiderArgs += $arg }
}

# Цикл запуска Aider
while ($index -lt $GEMINI_KEYS.Count) {
    $currentKey = $GEMINI_KEYS[$index]
    $env:GEMINI_API_KEY = $currentKey
    
    Write-Host "`n🚀 Запуск Aider с ключом #$($index + 1)..." -ForegroundColor Green
    
    try {
        & aider $aiderArgs
        $exitCode = $LASTEXITCODE
    } catch {
        Write-Host "`n❌ Ошибка запуска Aider. Убедитесь, что он установлен и добавлен в PATH." -ForegroundColor Red
        $exitCode = 1
    }
    
    if ($exitCode -eq 0) {
        break
    } else {
        Write-Host "`n⚠️ Ключ #$($index + 1) возможно исчерпал лимиты." -ForegroundColor Yellow
        $index++
        if ($index -lt $GEMINI_KEYS.Count) {
            $cont = Read-Host "Переключиться на ключ #$($index + 1)? (y/n)"
            if ($cont.ToLower() -ne 'y' -and $cont.ToLower() -ne 'н') { 
                break 
            }
        } else {
            Write-Host "🏁 Больше ключей нет." -ForegroundColor DarkGray
        }
    }
}