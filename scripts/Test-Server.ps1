#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated, [switch]$WithClient, [string]$Report)
. "$PSScriptRoot\Lab.ps1"
Assert-LabServer -Isolated:$Isolated

function Compare-LabSet {
    param([string[]]$Actual, [string[]]$Expected)
    $delta = @(Compare-Object -ReferenceObject @($Expected | Sort-Object) -DifferenceObject @($Actual | Sort-Object))
    Assert-Lab (-not $delta.Count) "Esperado: $($Expected -join ', '). Obtenido: $($Actual -join ', ')."
}

$results = @(
    Invoke-LabCheck 'Servicios del servidor' {
        foreach ($svc in 'NTDS','DNS','DHCPServer','LanmanServer','Netlogon') {
            Assert-Lab ((Get-Service $svc).Status -eq 'Running') "Servicio detenido: $svc"
        }
    }
    Invoke-LabCheck 'Zonas DNS, A, PTR y SRV' {
        foreach ($zone in $Lab.domain,$Lab.reverse) {
            $z = Get-DnsServerZone -Name $zone
            Assert-Lab ($z.IsDsIntegrated -and $z.DynamicUpdate -eq 'Secure') "Zona inesperada: $zone"
        }
        $a = @(Resolve-DnsName $Fqdn -Type A -Server $Lab.ip -DnsOnly | Where-Object Type -eq A | ForEach-Object IPAddress)
        Assert-Lab ($Lab.ip -in $a) 'Falta la direccion del DC.'
        $ptr = Resolve-DnsName "10.$($Lab.reverse)" -Type PTR -Server $Lab.ip -DnsOnly | Where-Object Type -eq PTR
        Assert-Lab ($ptr.NameHost.TrimEnd('.') -eq $Fqdn) 'Falla la resolucion inversa.'
        $srv = @(Resolve-DnsName "_ldap._tcp.dc._msdcs.$($Lab.domain)" -Type SRV -Server $Lab.ip -DnsOnly | Where-Object Type -eq SRV | ForEach-Object { $_.NameTarget.TrimEnd('.') })
        Assert-Lab ($Fqdn -in $srv) 'Falta el SRV LDAP del dominio.'
    }
    Invoke-LabCheck 'DHCP autorizado, rango y opciones 006/015' {
        $auth = @(Get-DhcpServerInDC | Where-Object { $_.DnsName -eq $Fqdn -and $_.IPAddress.ToString() -eq $Lab.ip })
        Assert-Lab ($auth.Count -eq 1) 'La autorizacion DHCP no coincide.'
        $s = Get-DhcpServerv4Scope -ScopeId $Lab.scope
        Assert-Lab ($s.State -eq 'Active' -and $s.StartRange.ToString() -eq $Lab.start -and $s.EndRange.ToString() -eq $Lab.end -and $s.SubnetMask.ToString() -eq '255.255.255.0') 'Revisa el ambito.'
        Compare-LabSet (Get-DhcpServerv4OptionValue -ScopeId $Lab.scope -OptionId 6).Value @($Lab.ip)
        Compare-LabSet (Get-DhcpServerv4OptionValue -ScopeId $Lab.scope -OptionId 15).Value @($Lab.domain)
    }
    Invoke-LabCheck 'GPO y vinculo en OU Usuarios' {
        $gpo = Get-GPO -Name $Lab.gpo
        $links = @((Get-GPInheritance -Target $UserDN).GpoLinks | Where-Object { $_.GpoId -eq $gpo.Id -and $_.Enabled })
        Assert-Lab ($links.Count -eq 1 -and $gpo.GpoStatus -eq 'AllSettingsEnabled') 'Revisar el vinculo y el estado de la GPO.'
        foreach ($setting in @{ScreenSaveActive='1'; ScreenSaveTimeOut=[string]$Lab.seconds; 'SCRNSAVE.EXE'='scrnsave.scr'}.GetEnumerator()) {
            $entry = Get-GPRegistryValue -Guid $gpo.Id -Key $PolicyKey -ValueName $setting.Key
            Assert-Lab ($entry.Value -eq $setting.Value) "Valor de GPO incorrecto: $($setting.Key)"
        }
    }
    foreach ($p in $Lab.people) {
        Invoke-LabCheck "Usuario $($p.login)" {
            $u = Get-ADUser -Identity $p.login -Server $Fqdn
            Assert-Lab ($u.Enabled -and $u.DistinguishedName -eq "CN=$($p.login),$UserDN") 'Cuenta deshabilitada o fuera de su OU.'
        }
    }
    foreach ($team in $Lab.people.team | Sort-Object -Unique) {
        Invoke-LabCheck "Grupo global $team" {
            $g = Get-LabGroup "GG_$team"
            Assert-Lab ($g.GroupScope -eq 'Global') 'Ambito de grupo incorrecto.'
            $expected = @($Lab.people | Where-Object team -eq $team | ForEach-Object login)
            $actual = @(Get-ADGroupMember $g | ForEach-Object SamAccountName)
            Compare-LabSet $actual $expected
        }
    }
    foreach ($share in $Lab.shares) {
        $name = $share.name
        Invoke-LabCheck "$name / grupos y permisos SMB y NTFS" {
            $resource = Get-SmbShare -Name $name
            Assert-Lab ($resource.Path -eq (Join-Path $ShareRoot $name)) 'Ruta incorrecta.'
            $expectedSmb = @('S-1-5-32-544=Full')
            $expectedNtfs = @('S-1-5-32-544=FullControl','S-1-5-18=FullControl')
            foreach ($role in 'Read','Modify') {
                $g = Get-LabGroup "DL_$($name)_$role"
                Assert-Lab ($g.GroupScope -eq 'DomainLocal') 'Ambito de grupo incorrecto.'
                $members = @(Get-ADGroupMember $g | ForEach-Object SamAccountName)
                Compare-LabSet $members @($share.$role | ForEach-Object { "GG_$_" })
                $expectedSmb += $g.SID.Value + $(if ($role -eq 'Read') {'=Read'} else {'=Change'})
                $expectedNtfs += $g.SID.Value + $(if ($role -eq 'Read') {'=ReadAndExecute'} else {'=Modify'})
            }
            $smb = @(foreach ($entry in Get-SmbShareAccess -Name $name) {
                Assert-Lab ($entry.AccessControlType -eq 'Allow') 'Se encontro una denegacion SMB.'
                "$(Get-LabSid $entry.AccountName)=$($entry.AccessRight)"
            })
            Compare-LabSet $smb $expectedSmb
            $acl = Get-Acl -LiteralPath $resource.Path
            Assert-Lab $acl.AreAccessRulesProtected 'Herencia NTFS inesperada.'
            $ntfs = @(foreach ($ace in $acl.Access) {
                Assert-Lab ($ace.AccessControlType -eq 'Allow' -and [int]$ace.InheritanceFlags -eq 3 -and [int]$ace.PropagationFlags -eq 0) 'Herencia o tipo de regla inesperados.'
                $sid = $ace.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
                $rights = $ace.FileSystemRights
                if ($rights -ne [System.Security.AccessControl.FileSystemRights]::FullControl) {
                    $rights = [System.Security.AccessControl.FileSystemRights]([int]$rights -band (-bnot [int][System.Security.AccessControl.FileSystemRights]::Synchronize))
                }
                "$sid=$rights"
            })
            Compare-LabSet $ntfs $expectedNtfs
        }
    }
    if ($WithClient) {
        Invoke-LabCheck 'PC01 en la OU y concesion activa' {
            $pc = Get-ADComputer -Identity $Lab.client -Server $Fqdn
            Assert-Lab ($pc.DistinguishedName -eq "CN=$($Lab.client),$ComputerDN" -and $pc.Enabled) 'Revisa la cuenta de equipo.'
            $leases = @(Get-DhcpServerv4Lease -ScopeId $Lab.scope | Where-Object { $_.HostName -in @($Lab.client,"$($Lab.client).$($Lab.domain)") -and $_.AddressState -eq 'Active' })
            Assert-Lab ($leases.Count -ge 1) 'Falta una concesion activa de PC01.'
        }
    }
)
Write-LabResults $results $Report
