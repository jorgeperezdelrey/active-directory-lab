#requires -RunAsAdministrator
[CmdletBinding()]
param([switch]$Isolated)
. "$PSScriptRoot\Lab.ps1"
Assert-LabServer -Isolated:$Isolated

function Add-LabOU {
    param([string]$Name, [string]$Parent)
    if (-not (Get-ADOrganizationalUnit -Server $Fqdn -SearchBase $Parent -SearchScope OneLevel -Filter "Name -eq '$Name'")) {
        New-ADOrganizationalUnit -Server $Fqdn -Name $Name -Path $Parent -ProtectedFromAccidentalDeletion $true
    }
}
function Add-LabGroup {
    param([string]$Sam, [string]$Scope)
    if (-not (Get-ADGroup -Server $Fqdn -Filter "SamAccountName -eq '$Sam'")) {
        New-ADGroup -Server $Fqdn -Name $Sam -SamAccountName $Sam -Path $GroupDN -GroupScope $Scope -GroupCategory Security
    }
    $g = Get-LabGroup $Sam
    Assert-Lab ($g.GroupScope -eq $Scope) "Ambito inesperado: $Sam"
}
function Join-LabGroup {
    param([string]$Group, $Member)
    $g = Get-LabGroup $Group
    $members = @(Get-ADGroupMember -Server $Fqdn -Identity $g | ForEach-Object { $_.DistinguishedName })
    if ($Member.DistinguishedName -notin $members) {
        Add-ADGroupMember -Server $Fqdn -Identity $g -Members $Member
    }
}

Add-LabOU $Lab.rootOU $BaseDN
foreach ($ou in 'Usuarios','Equipos','Grupos') { Add-LabOU $ou $RootDN }
foreach ($team in $Lab.people.team | Sort-Object -Unique) { Add-LabGroup "GG_$team" Global }
foreach ($share in $Lab.shares) {
    foreach ($role in 'Modify','Read') {
        $resource = "DL_$($share.name)_$role"
        Add-LabGroup $resource DomainLocal
        foreach ($team in $share.$role) {
            Join-LabGroup $resource (Get-LabGroup "GG_$team")
        }
    }
}
foreach ($person in $Lab.people) {
    $id = $person.login
    $u = Get-ADUser -Filter "SamAccountName -eq '$id'" -Server $Fqdn
    if (-not $u) {
        $u = New-ADUser -Server $Fqdn -Name $id -DisplayName "$($person.first) $($person.last)" -GivenName $person.first -Surname $person.last -SamAccountName $id -UserPrincipalName "$id@$($Lab.domain)" -Department $person.team -Path $UserDN -Enabled $false -PassThru
    }
    Assert-Lab ($u.DistinguishedName -eq "CN=$id,$UserDN") "La cuenta $id ya existe fuera del laboratorio."
    if (-not $u.Enabled) {
        $password = Read-Host "Clave unica de laboratorio para $id (minimo 14 caracteres, compleja)" -AsSecureString
        try {
            Assert-Lab ($password.Length -ge 14) 'Elige una clave mas larga. Puedes repetir el paso 02.'
            Set-ADAccountPassword -Server $Fqdn -Identity $u -Reset -NewPassword $password
            Enable-ADAccount -Server $Fqdn -Identity $u
        } finally { $password.Dispose() }
    }
    Join-LabGroup "GG_$($person.team)" $u
}
Get-ADUser -Server $Fqdn -SearchBase $UserDN -Filter * -Properties Department | Select-Object SamAccountName,Department,Enabled
