# --- Validation function (0 RPD) ---

function Test-GeminiKeyValidity ($key) {
    if (Is-KeyExhaustedInCache $key) {
        return "Exhausted"
    }

    $url = "https://generativelanguage.googleapis.com/v1beta/models?key=$key"
    try {
        $response = Invoke-RestMethod -Uri $url -Method Get -TimeoutSec 5 -ErrorAction Stop
        ...
