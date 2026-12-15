[CmdletBinding()]
param([string]$Report)
. "$PSScriptRoot\Lab.ps1"
$nic = Get-LabAdapter $Lab.client
$person = $Lab.people | Where-Object login -eq $env:USERNAME
Assert-Lab ($null -ne $person -and $env:USERDOMAIN -eq $Lab.netbios) 'Inicia sesion en PC01 con uno de los usuarios ficticios de OFICINA.'
$results = @(
    Invoke-LabCheck 'DHCP y servidor DNS' {
        $ip = @(Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 | Where-Object PrefixOrigin -eq Dhcp)
        Assert-Lab ($ip.Count -eq 1 -and (Test-LabAddress $ip[0].IPAddress)) 'Falta una concesion del ambito.'
        $servers = @((Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses)
        Assert-Lab ($servers.Count -eq 1 -and $servers[0] -eq $Lab.ip) 'DNS incorrecto.'
    }
    Invoke-LabCheck 'Localizacion de DC01 por DNS' {
        $srv = @(Resolve-DnsName "_ldap._tcp.dc._msdcs.$($Lab.domain)" -Type SRV -DnsOnly | Where-Object Type -eq SRV | ForEach-Object { $_.NameTarget.TrimEnd('.') })
        Assert-Lab ($Fqdn -in $srv) 'No se localizo DC01.'
        $ips = @(Resolve-DnsName $Fqdn -Type A -DnsOnly | Where-Object Type -eq A | ForEach-Object IPAddress)
        Assert-Lab ($Lab.ip -in $ips) 'Falla el registro A.'
    }
    Invoke-LabCheck 'Directiva de usuario' {
        $settings = Get-ItemProperty -LiteralPath ($PolicyKey.Replace('HKCU\', 'HKCU:\'))
        Assert-Lab ($settings.'SCRNSAVE.EXE' -eq 'scrnsave.scr' -and $settings.ScreenSaveActive -eq '1' -and $settings.ScreenSaveTimeOut -eq [string]$Lab.seconds) 'Ejecuta gpupdate /target:user /force y revisa gpresult /r.'
    }
    Invoke-LabCheck 'SMB de dominio disponible' {
        Assert-Lab ([IO.Directory]::Exists("\\$Fqdn\SYSVOL\$($Lab.domain)\Policies")) 'No se puede leer SYSVOL.'
    }
    foreach ($share in $Lab.shares) {
        $access = Get-LabAccess $share $person.team
        $unc = "\\$Fqdn\$($share.name)"
        Invoke-LabCheck "$($share.name) / lectura ($access)" {
            Test-LabOperation ($access -ne 'None') {
                $text = [IO.File]::ReadAllText("$unc\LEEME.txt").Trim()
                Assert-Lab ($text -eq "OficinaLab / $($share.name)") 'Contenido inesperado.'
            }
        }
        Invoke-LabCheck "$($share.name) / escritura ($access)" {
            $probe = "$unc\prueba-$([guid]::NewGuid().ToString('N')).tmp"
            # La limpieza queda fuera de la comprobacion de denegacion.
            $created = @{ value = $false }
            try {
                Test-LabOperation ($access -eq 'Modify') {
                    $stream = [IO.File]::Open($probe, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
                    $created.value = $true
                    try { $stream.WriteByte(42) } finally { $stream.Dispose() }
                }
            } finally {
                if ($created.value) { [IO.File]::Delete($probe) }
            }
        }
    }
)
Write-LabResults $results $Report
