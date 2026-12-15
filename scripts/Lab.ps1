# Funciones compartidas. Cargar este archivo no cambia el equipo.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Lab = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../config/lab.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$BaseDN = 'DC=' + ($Lab.domain -replace '\.', ',DC=')
$RootDN = "OU=$($Lab.rootOU),$BaseDN"
$UserDN = "OU=Usuarios,$RootDN"
$GroupDN = "OU=Grupos,$RootDN"
$ComputerDN = "OU=Equipos,$RootDN"
$Fqdn = "$($Lab.server).$($Lab.domain)"
$PolicyKey = 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop'
$ShareRoot = 'C:\OficinaLab'

function Assert-Lab {
    param([bool]$Condition, [string]$Message)
    if (-not $Condition) { throw $Message }
}

function Get-LabAccess {
    param($Share, [string]$Team)
    if ($Share.modify -contains $Team) { return 'Modify' }
    if ($Share.read -contains $Team) { return 'Read' }
    return 'None'
}

function Test-LabAddress {
    param([string]$Address)
    if ($Address -notmatch '^192\.168\.56\.(\d{1,3})$') { return $false }
    $last = [int]$Matches[1]
    return ($last -ge [int]$Lab.start.Split('.')[3] -and $last -le [int]$Lab.end.Split('.')[3])
}

function Assert-LabConfig {
    # Laboratorio deliberadamente fijo. No aceptar un dominio o rango externo por error.
    Assert-Lab ($Lab.domain -eq 'oficina.test' -and $Lab.netbios -eq 'OFICINA' -and $Lab.server -eq 'DC01' -and $Lab.client -eq 'PC01') 'Identidad de laboratorio inesperada.'
    Assert-Lab ($Lab.ip -eq '192.168.56.10' -and $Lab.scope -eq '192.168.56.0' -and $Lab.start -eq '192.168.56.100' -and $Lab.end -eq '192.168.56.149' -and $Lab.reverse -eq '56.168.192.in-addr.arpa') 'Red ajena al laboratorio.'
    Assert-Lab ($Lab.rootOU -eq 'Laboratorio' -and $Lab.gpo -like 'LAB - *' -and $Lab.seconds -eq 600) 'Revisar OU o GPO.'
    $ids = @($Lab.people.login)
    Assert-Lab ($ids.Count -gt 0 -and @($ids | Sort-Object -Unique).Count -eq $ids.Count) 'Usuarios duplicados o ausentes.'
    foreach ($person in $Lab.people) {
        Assert-Lab ($person.login -cmatch '^[a-z]{2,9}\.[a-z]{2,9}$' -and $person.team -match '^[A-Za-z]{2,12}$') 'Usuario o equipo no valido.'
    }
    Assert-Lab (@($Lab.shares.name | Sort-Object -Unique).Count -eq $Lab.shares.Count) 'Recursos duplicados.'
    foreach ($share in $Lab.shares) {
        Assert-Lab ($share.name -in @('Pedidos','Manuales')) 'Recurso fuera del laboratorio.'
        $teams = @($share.modify) + @($share.read)
        Assert-Lab ($share.modify.Count -ge 1 -and $share.read.Count -ge 1 -and @($teams | Sort-Object -Unique).Count -eq $teams.Count) 'Roles vacios o solapados.'
        foreach ($team in $teams) {
            Assert-Lab ($team -in $Lab.people.team) 'Equipo desconocido.'
        }
    }
}

function Get-LabAdapter {
    param([string]$ExpectedName)
    Assert-LabConfig
    Assert-Lab ($env:COMPUTERNAME -eq $ExpectedName) "Se esperaba $ExpectedName. No se modificara este equipo."
    $vm = Get-CimInstance Win32_ComputerSystem
    Assert-Lab ($vm.Model -match 'Virtual Machine|VirtualBox|VMware|KVM|QEMU|Virtual Platform|Standard PC|Parallels') 'Solo se admiten maquinas virtuales de laboratorio.'
    $nic = @(Get-NetAdapter | Where-Object Status -eq 'Up')
    Assert-Lab ($nic.Count -eq 1) 'Conecta solo una tarjeta virtual a la red privada.'
    $routes = @(Get-NetRoute | Where-Object { $_.DestinationPrefix -in @('0.0.0.0/0','::/0') })
    Assert-Lab ($routes.Count -eq 0) 'Se detecto una ruta por defecto. Desconecta NAT, red externa o puente.'
    return $nic[0]
}

function Assert-LabServer {
    param([switch]$BeforePromotion, [switch]$Isolated)
    Assert-Lab $Isolated.IsPresent 'Confirma que el conmutador es privado y sin otro DHCP mediante -Isolated.'
    $nic = Get-LabAdapter $Lab.server
    $addr = @(Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4)
    Assert-Lab ($addr.Count -eq 1 -and $addr[0].IPAddress -eq $Lab.ip -and $addr[0].PrefixLength -eq 24 -and $addr[0].PrefixOrigin -eq 'Manual') 'Configura 192.168.56.10/24 estatica en DC01.'
    $machine = Get-CimInstance Win32_ComputerSystem
    if ($BeforePromotion) {
        Assert-Lab ($machine.DomainRole -eq 2 -and -not $machine.PartOfDomain) 'Hace falta un servidor independiente sin dominio.'
    } else {
        Assert-Lab ($machine.DomainRole -in @(4,5) -and $machine.Domain -eq $Lab.domain) 'El equipo no es el DC del laboratorio.'
        Import-Module ActiveDirectory
        $d = Get-ADDomain -Server $Fqdn
        Assert-Lab ($d.DistinguishedName -eq $BaseDN -and $d.NetBIOSName -eq $Lab.netbios) 'El dominio no coincide.'
    }
}

function Get-LabSid {
    param([string]$Name)
    return ([System.Security.Principal.NTAccount]::new($Name)).Translate([System.Security.Principal.SecurityIdentifier]).Value
}

function Get-LabGroup {
    param([string]$Sam)
    $group = Get-ADGroup -Identity $Sam -Server $Fqdn
    Assert-Lab ($group.DistinguishedName -eq "CN=$Sam,$GroupDN" -and $group.GroupCategory -eq 'Security') "Grupo ajeno al laboratorio: $Sam"
    return $group
}

function Invoke-LabCheck {
    param([string]$Label, [scriptblock]$Test)
    try {
        $null = & $Test
        [pscustomobject]@{ Check = $Label; Passed = $true; Detail = 'OK' }
    } catch {
        [pscustomobject]@{ Check = $Label; Passed = $false; Detail = $_.Exception.Message }
    }
}

function Write-LabResults {
    param([object[]]$Results, [string]$Report)
    $Results | Format-Table -Wrap -AutoSize | Out-Host
    if ($Report) {
        $data = [ordered]@{ utc = [DateTime]::UtcNow.ToString('o'); checks = $Results }
        $data | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $Report -Encoding utf8 -NoClobber
    }
    $failed = @($Results | Where-Object { -not $_.Passed }).Count
    Write-Host "$($Results.Count) comprobaciones. Fallos: $failed"
    if (-not $Results.Count -or $failed) { throw 'Validacion incompleta. Revisa las filas con error.' }
}

function Test-LabOperation {
    param([bool]$Allowed, [scriptblock]$Action)
    try {
        $null = & $Action
    } catch [System.UnauthorizedAccessException] {
        if ($Allowed) { throw }
        return
    }
    # Un error de red, de ruta o de E/S tampoco satisface una denegacion prevista.
    if (-not $Allowed) { throw 'La operacion tuvo exito sin permiso previsto.' }
}
