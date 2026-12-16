# Dati.ps1 - permessi NTFS e di condivisione per la share Dati
# Eseguire come amministratore su FILE-SERVER-GRUPPO3

$ErrorActionPreference = 'Stop'

$path  = 'C:\Shares\Dati'
$share = 'Dati'
$dom   = 'LABGRUPPO3'
$grp   = "$dom\Domain Users"

# 1. Disabilita ereditarieta' convertendo le voci in esplicite
$acl = Get-Acl $path
$acl.SetAccessRuleProtection($true, $true)
Set-Acl $path $acl

# 2. Rimuovi CREATOR OWNER (S-1-3-0) e BUILTIN\Users (S-1-5-32-545)
$acl = Get-Acl $path
'S-1-3-0','S-1-5-32-545' | ForEach-Object {
    $acl.PurgeAccessRules([System.Security.Principal.SecurityIdentifier]$_)
}

# 3. Cartelle: Modifica su "la cartella selezionata e le sottocartelle"
$r1 = New-Object System.Security.AccessControl.FileSystemAccessRule($grp, 'Modify', 'ContainerInherit', 'None', 'Allow')

# 4. Solo file: Modifica senza Esecuzione file
$r2 = New-Object System.Security.AccessControl.FileSystemAccessRule($grp, 'Read, Write, Delete', 'ObjectInherit', 'InheritOnly', 'Allow')

$acl.AddAccessRule($r1)
$acl.AddAccessRule($r2)
Set-Acl $path $acl

# 5. Permessi di condivisione: Domain Users = Modifica, Domain Admins = Controllo completo, via Everyone
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Users"  -AccessRight Change -Force | Out-Null
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Admins" -AccessRight Full   -Force | Out-Null
Revoke-SmbShareAccess -Name $share -AccountName 'Everyone' -Force -ErrorAction SilentlyContinue | Out-Null

# Verifica
"--- NTFS $path"
(Get-Acl $path).Access | Format-Table IdentityReference, FileSystemRights, InheritanceFlags, PropagationFlags -AutoSize | Out-Host
"--- Condivisione $share"
Get-SmbShareAccess -Name $share | Format-Table AccountName, AccessControlType, AccessRight -AutoSize | Out-Host
