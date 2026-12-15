#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated)
. "$PSScriptRoot\Lab.ps1"
Assert-LabServer -Isolated:$Isolated
Import-Module DnsServer
if ($Lab.reverse -notin @(Get-DnsServerZone | ForEach-Object ZoneName)) {
    Add-DnsServerPrimaryZone -NetworkId '192.168.56.0/24' -ReplicationScope Domain -DynamicUpdate Secure
}
$ptr = @(Get-DnsServerResourceRecord -ZoneName $Lab.reverse | Where-Object { $_.RecordType -eq 'PTR' -and $_.HostName -eq '10' })
if (-not $ptr.Count) {
    Add-DnsServerResourceRecordPtr -ZoneName $Lab.reverse -Name '10' -PtrDomainName "$Fqdn."
} else {
    Assert-Lab ($ptr.Count -eq 1 -and $ptr[0].RecordData.PtrDomainName.TrimEnd('.') -eq $Fqdn) 'PTR en conflicto.'
}
$resolved = @(Resolve-DnsName $Fqdn -Server $Lab.ip -Type A -DnsOnly | Where-Object Type -eq A | ForEach-Object IPAddress)
Assert-Lab ($resolved -contains $Lab.ip) 'Corrige primero el registro A del controlador.'
# No se activa ningun ambito hasta haber instalado las opciones DNS.
$dhcp = Install-WindowsFeature DHCP -IncludeManagementTools
Assert-Lab $dhcp.Success 'No se pudo instalar DHCP.'
if ($dhcp.RestartNeeded -eq 'Yes') { throw 'Reinicia y repite el paso 03.' }
Import-Module DhcpServer
Start-Service DHCPServer
Add-DhcpServerSecurityGroup
Restart-Service DHCPServer
$scopes = @(Get-DhcpServerv4Scope)
Assert-Lab ($scopes.Count -le 1) 'Hay otros ambitos en el servidor.'
if ($scopes.Count) {
    $current = $scopes[0]
    Assert-Lab ($current.ScopeId.ToString() -eq $Lab.scope -and $current.Name -eq 'OficinaLab' -and $current.StartRange.ToString() -eq $Lab.start -and $current.EndRange.ToString() -eq $Lab.end -and $current.SubnetMask.ToString() -eq '255.255.255.0') 'El ambito existente no es el previsto.'
} else {
    Add-DhcpServerv4Scope -Name 'OficinaLab' -StartRange $Lab.start -EndRange $Lab.end -SubnetMask '255.255.255.0' -State InActive -LeaseDuration (New-TimeSpan -Hours 8)
}
Set-DhcpServerv4OptionValue -ScopeId $Lab.scope -DnsServer $Lab.ip -DnsDomain $Lab.domain
$auth = @(Get-DhcpServerInDC)
Assert-Lab (@($auth | Where-Object { $_.DnsName -ne $Fqdn -or $_.IPAddress.ToString() -ne $Lab.ip }).Count -eq 0) 'Ya hay otro DHCP autorizado. Revisa el aislamiento.'
if (-not $auth.Count) { Add-DhcpServerInDC -DnsName $Fqdn -IPAddress $Lab.ip }
Set-DhcpServerv4Scope -ScopeId $Lab.scope -State Active
Get-DhcpServerv4Scope -ScopeId $Lab.scope
Get-DhcpServerv4OptionValue -ScopeId $Lab.scope
