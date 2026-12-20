$ErrorActionPreference = "Continue"
$out = "C:\Users\alisson\OpenBot\Shared\ClashOfCars\relatorios\baterias\precisao"
$g = "C:\Users\alisson\AppData\Local\Programs\Godot\4.6.1\Godot_v4.6.1-stable_win64_console.exe"
$py = (Get-Command python).Source
$PID | Set-Content -Path "$out\precisao.pid" -Encoding ASCII
"RUNNING start=$(Get-Date -Format 'o') pid=$PID" | Set-Content -Path "$out\precisao_status.txt" -Encoding ASCII
$p = Start-Process -FilePath $py -ArgumentList @(
    "-u",
    "C:\Users\alisson\OpenBot\Shared\ClashOfCars\jogo\testes\precisao_armas.py",
    $g, $out, "10", "completa"
) -RedirectStandardOutput "$out\precisao.log" -RedirectStandardError "$out\precisao_err.log" -NoNewWindow -PassThru -Wait
"DONE exit=$($p.ExitCode) end=$(Get-Date -Format 'o') py_pid=$($p.Id)" | Set-Content -Path "$out\precisao_status.txt" -Encoding ASCII