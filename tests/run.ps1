# Lance toutes les suites en parallèle (Windows). Code de sortie 1 en cas d'échec.
#   powershell -File tests/run.ps1 -Godot chemin\vers\Godot_console.exe
#   -Only crash,catch   n'en lance que certaines
param([string]$Godot = "godot", [string]$Only = "", [int]$Seconds = 85)
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path ([IO.Path]::GetTempPath()) "hors-piste-tests"
New-Item -ItemType Directory -Force $out | Out-Null
$names = "maze", "puzzles", "story", "chalet", "descent", "prison", "cell", "glide", "swaps", "sleds", "touch", "pads", "escape", "crash", "aim", "catch", "screen", "controls", "doors", "view", "hotbar", "bags", "music", "steady", "loot", "fight", "life", "chat", "voice", "details", "menus", "look", "creative", "portals", "vehicles", "walls", "passers", "clouds", "hours", "lift", "map", "route", "strides", "seats", "halves", "volumes", "skis", "zoom", "gates", "slide", "shake", "vanish", "gravity", "survival", "sniper", "nature", "jar", "matter", "petals", "punch", "letters", "falls", "blood", "ranks", "hero", "planet", "screamer", "crowd", "hops", "peek", "back", "locker", "dark", "ball", "noel", "cars", "moves", "pod", "beams", "folk", "atelier", "wing", "villa", "den", "tour", "accounts", "host", "join", "online_host", "online_join", "wifi_1", "wifi_2", "wifi_3", "relais_1", "relais_2", "relais_3", "far_1", "far_2"
if ($Only) { $names = $Only -split "," }
# Relais local pour les deux processus « online ».
$relay = Start-Process $Godot -ArgumentList "--headless --path `"$root`" --script res://tests/relay.gd -- --port=8787" -PassThru -NoNewWindow -RedirectStandardOutput "$out\relay.log" -RedirectStandardError "$out\relay.err"
$null = $relay.Handle
$runs = foreach ($name in $names) {
    $arguments = "--headless --fixed-fps 60 --path `"$root`" res://tests/tests.tscn -- --suite=$name"
    if ($name -match "host|join|accounts|wifi_|relais_|^far_") { $arguments = "--headless --path `"$root`" res://tests/tests.tscn -- --net=$name --relay=ws://127.0.0.1:8787" }
    $process = Start-Process $Godot -ArgumentList $arguments -PassThru -NoNewWindow -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err"
    $null = $process.Handle
    @{ Name = $name; Process = $process }
}
$limit = (Get-Date).AddSeconds($Seconds)
$failed = $false
foreach ($run in $runs) {
    $left = [int][Math]::Max(1, ($limit - (Get-Date)).TotalMilliseconds)
    $late = -not $run.Process.WaitForExit($left)
    if ($late) { Stop-Process -Id $run.Process.Id -Force }
    $log = Get-Content "$out\$($run.Name).log" -Encoding utf8
    $errors = @(Get-Content "$out\$($run.Name).err" -Encoding utf8 | Where-Object { $_ -match "ERROR" })
    $bad = $late -or $run.Process.ExitCode -ne 0 -or $errors.Count -gt 0
    if ($bad) { $failed = $true }
    "{0,-12} {1}  ({2} ok)" -f $run.Name, $(if ($late) { "DELAI" } elseif ($bad) { "ECHEC" } else { "OK" }), @($log -match "^  ok").Count
    $log | Where-Object { $_ -match "^  ECHEC" }
    if ($bad) { Get-Content "$out\$($run.Name).err" -Encoding utf8 | Select-Object -First 12 }
}
Stop-Process -Id $relay.Id -Force
$errors = @(Get-Content "$out\relay.err" -Encoding utf8 | Where-Object { $_ -match "ERROR" })
if ($errors) { $failed = $true; "relais : $($errors[0..5])" }
exit [int]$failed
