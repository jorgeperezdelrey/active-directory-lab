# Sin RSAT, sin privilegios y sin modificar la red.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$files = @(Get-ChildItem -LiteralPath $root -Filter '*.ps1' -File -Recurse)
foreach ($file in $files) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    if ($errors) { throw "$($file.Name) - $($errors | Out-String)" }
}
Write-Host "Sintaxis: $($files.Count) scripts"
. (Join-Path $root 'scripts/Lab.ps1')
Assert-LabConfig
Assert-Lab ($UserDN -eq 'OU=Usuarios,OU=Laboratorio,DC=oficina,DC=test') 'DN inesperado.'
Assert-Lab ($Fqdn -eq 'DC01.oficina.test') 'FQDN incorrecto.'
function Expect-Failure {
    param([scriptblock]$Action)
    $caught = $false
    try { $null = & $Action } catch { $caught = $true }
    Assert-Lab $caught 'Se acepto una entrada que debia fallar.'
}
foreach ($hostId in 0..255) {
    $ok = Test-LabAddress "192.168.56.$hostId"
    Assert-Lab ($ok -eq ($hostId -ge 100 -and $hostId -le 149)) "Error en direccion $hostId"
}
foreach ($ip in '192.168.57.120','192.168.56.1000','0.0.0.0','192.168.56.x','') {
    Assert-Lab (-not (Test-LabAddress $ip)) 'Se acepto una direccion ajena al ambito.'
}
$matrix = @{
    'ana.rios' = @{ Pedidos = 'Modify'; Manuales = 'Read' }
    'leo.mora' = @{ Pedidos = 'None'; Manuales = 'Modify' }
    'ines.vera' = @{ Pedidos = 'Read'; Manuales = 'Read' }
}
Assert-Lab ($Lab.people.Count -eq 3 -and $Lab.shares.Count -eq 2) 'Faltan perfiles o recursos.'
foreach ($p in $Lab.people) {
    foreach ($s in $Lab.shares) {
        $mode = Get-LabAccess $s $p.team
        Assert-Lab ($mode -eq $matrix[$p.login][$s.name]) "Perfil incorrecto: $($p.login) / $($s.name)"
    }
}
Test-LabOperation $true { 'ok' }
Test-LabOperation $false { throw [UnauthorizedAccessException]::new('denegado') }
Expect-Failure { Test-LabOperation $false { 'ok' } }
Expect-Failure { Test-LabOperation $true { throw [UnauthorizedAccessException]::new('denegado') } }
Expect-Failure { Test-LabOperation $false { throw [IO.IOException]::new('recurso no disponible') } }
Expect-Failure { Assert-LabServer }
$Lab.shares[0].read += 'Ventas'
Expect-Failure { Assert-LabConfig }
$Lab.shares[0].read = @('Direccion')
$Lab.domain = 'otra.test'
Expect-Failure { Assert-LabConfig }
$Lab.domain = 'oficina.test'
Assert-LabConfig
$pass = Invoke-LabCheck 'prueba positiva' { Assert-Lab $true 'ok' }
$fail = Invoke-LabCheck 'prueba negativa' { Assert-Lab $false 'detectado' }
Assert-Lab ($pass.Passed -and -not $fail.Passed -and $fail.Detail -eq 'detectado') 'Clasificacion incorrecta de resultados.'
Write-Host 'Correcto: configuracion, 256 direcciones del segmento, 5 entradas invalidas, 6 permisos, errores de E/S y guardas.'
