#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated)
. "$PSScriptRoot\Lab.ps1"
Assert-Lab $Isolated.IsPresent 'Confirma la red privada con -Isolated.'
$nic = Get-LabAdapter $Lab.client
$pc = Get-CimInstance Win32_ComputerSystem
Assert-Lab ($pc.DomainRole -in @(0,1)) 'Se requiere una estacion de trabajo.'
if ($pc.PartOfDomain) {
    Assert-Lab ($pc.Domain -eq $Lab.domain) 'El cliente pertenece a otro dominio.'
    Write-Host 'PC01 ya pertenece al dominio. Ejecuta Test-Client.ps1 con una cuenta del laboratorio.'
    return
}
$ip = @(Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 | Where-Object PrefixOrigin -eq Dhcp)
Assert-Lab ($ip.Count -eq 1 -and (Test-LabAddress $ip[0].IPAddress)) 'Revisa la concesion DHCP en PC01.'
$dns = @((Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses)
Assert-Lab ($dns.Count -eq 1 -and $dns[0] -eq $Lab.ip) 'El DNS del cliente debe ser DC01.'
$dc = @(Resolve-DnsName -Type SRV -Name "_ldap._tcp.dc._msdcs.$($Lab.domain)" -DnsOnly | Where-Object Type -eq SRV | ForEach-Object { $_.NameTarget.TrimEnd('.') })
Assert-Lab ($Fqdn -in $dc) 'Falta el SRV del dominio.'
$cred = Get-Credential -Message 'Cuenta del laboratorio con permiso para unir PC01 a OFICINA (OFICINA\usuario)'
Assert-Lab ($cred.UserName -match '^(OFICINA\\[^\\]+|[^@]+@oficina\.test)$') 'Usa una cuenta de OFICINA.'
Add-Computer -DomainName $Lab.domain -OUPath $ComputerDN -Credential $cred -Restart -Confirm
