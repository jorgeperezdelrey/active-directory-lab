#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated)
. "$PSScriptRoot\Lab.ps1"
Assert-LabServer -Isolated:$Isolated
Import-Module GroupPolicy
$gpo = Get-GPO -All | Where-Object DisplayName -eq $Lab.gpo
if (-not $gpo) { $gpo = New-GPO -Name $Lab.gpo -Comment 'OficinaLab - solo usuarios de laboratorio' }
foreach ($setting in @{ScreenSaveActive='1'; ScreenSaveTimeOut=[string]$Lab.seconds; 'SCRNSAVE.EXE'='scrnsave.scr'}.GetEnumerator()) {
    Set-GPRegistryValue -Guid $gpo.Id -Key $PolicyKey -ValueName $setting.Key -Type String -Value $setting.Value | Out-Null
}
$link = (Get-GPInheritance -Target $UserDN).GpoLinks | Where-Object GpoId -eq $gpo.Id
if (-not $link) {
    New-GPLink -Guid $gpo.Id -Target $UserDN -LinkEnabled Yes | Out-Null
} else {
    Set-GPLink -Guid $gpo.Id -Target $UserDN -LinkEnabled Yes | Out-Null
}

# Nunca sustituir ACL de un directorio ya existente. Los nombres se resuelven por SID.
$adminSid = [System.Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
$systemSid = [System.Security.Principal.SecurityIdentifier]::new('S-1-5-18')
$admin = $adminSid.Translate([System.Security.Principal.NTAccount]).Value
function Add-LabRule {
    param($Acl, $Sid, [string]$Rights)
    $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($Sid, $Rights, 'ContainerInherit, ObjectInherit', 'None', 'Allow')
    $Acl.AddAccessRule($rule)
}
function Assert-LabFolder {
    param([string]$Path)
    $item = Get-Item -LiteralPath $Path -Force
    Assert-Lab ($item.PSIsContainer -and -not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) "Directorio no permitido: $Path"
}
if (-not (Test-Path -LiteralPath $ShareRoot)) { New-Item -Path $ShareRoot -ItemType Directory | Out-Null }
Assert-LabFolder $ShareRoot
foreach ($share in $Lab.shares) {
    $name = $share.name
    $path = Join-Path $ShareRoot $name
    $existing = Get-SmbShare | Where-Object Name -eq $name
    if ($existing) {
        Assert-Lab ($existing.Path -eq $path -and $existing.Description -eq 'OficinaLab') "Ya existe otro recurso $name."
        Assert-LabFolder $path
        Write-Host "$name ya existe. Se conservaran sus ACL. Ejecuta Test-Server.ps1."
        continue
    }
    Assert-Lab (-not (Test-Path -LiteralPath $path)) "Ya existe $path sin recurso SMB. Revisa el contenido o restaura el punto de control."
    $modify = Get-LabGroup "DL_$($name)_Modify"
    $read = Get-LabGroup "DL_$($name)_Read"
    $acl = [System.Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    Add-LabRule $acl $adminSid FullControl
    Add-LabRule $acl $systemSid FullControl
    Add-LabRule $acl $modify.SID Modify
    Add-LabRule $acl $read.SID ReadAndExecute
    New-Item -Path $path -ItemType Directory | Out-Null
    Set-Acl -LiteralPath $path -AclObject $acl
    Set-Content -LiteralPath (Join-Path $path 'LEEME.txt') -Value "OficinaLab / $name" -Encoding UTF8
    New-SmbShare -Name $name -Path $path -Description 'OficinaLab' -FullAccess $admin -ChangeAccess "$($Lab.netbios)\$($modify.SamAccountName)" -ReadAccess "$($Lab.netbios)\$($read.SamAccountName)" -FolderEnumerationMode AccessBased -CachingMode None | Out-Null
    Get-SmbShareAccess -Name $name
}
