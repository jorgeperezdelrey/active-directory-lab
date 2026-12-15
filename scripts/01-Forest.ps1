#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated)
. "$PSScriptRoot\Lab.ps1"
Assert-LabServer -BeforePromotion -Isolated:$Isolated
$features = Install-WindowsFeature AD-Domain-Services,DNS,GPMC,FS-FileServer -IncludeManagementTools
Assert-Lab $features.Success 'Error al instalar las caracteristicas.'
if ($features.RestartNeeded -eq 'Yes') { throw 'Reinicia y repite el paso 01.' }
Import-Module ADDSDeployment
Write-Host 'Se va a crear oficina.test. Guarda la clave de restauracion fuera del repositorio.'
# El asistente pide y confirma la clave DSRM de forma interactiva y avisa del reinicio.
Install-ADDSForest -DomainName $Lab.domain -DomainNetbiosName $Lab.netbios -InstallDns -CreateDnsDelegation:$false
