# Home.ps1 - permessi NTFS e di condivisione per la share Home (solo la radice)
# Eseguire come amministratore su FILE-SERVER-GRUPPO3
# Le cartelle dei singoli utenti si creano dopo: da Utenti e computer di AD
# (scheda Profilo) oppure con Home-Utenti.ps1 lanciato sul DC.

$ErrorActionPreference = 'Stop'

$path  = 'C:\Shares\Home'
$share = 'Home'
$dom   = 'LABGRUPPO3'

# 1. Disabilita ereditarieta' convertendo le voci in esplicite
$acl = Get-Acl $path
$acl.SetAccessRuleProtection($true, $true)
Set-Acl $path $acl

# 2. Rimuovi CREATOR OWNER (S-1-3-0) e BUILTIN\Users (S-1-5-32-545)
$acl = Get-Acl $path
'S-1-3-0','S-1-5-32-545' | ForEach-Object {
    $acl.PurgeAccessRules([System.Security.Principal.SecurityIdentifier]$_)
}

# 3. Domain Users: Lettura ed esecuzione, "solo la cartella selezionata"
#    (entrano nella radice, ma la voce non scende nelle cartelle personali)
$r = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\Domain Users", 'ReadAndExecute', 'None', 'None', 'Allow')
$acl.AddAccessRule($r)
Set-Acl $path $acl

# 4. Permessi di condivisione: Domain Users = Modifica, Domain Admins = Controllo completo, via Everyone
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Users"  -AccessRight Change -Force | Out-Null
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Admins" -AccessRight Full   -Force | Out-Null
Revoke-SmbShareAccess -Name $share -AccountName 'Everyone' -Force -ErrorAction SilentlyContinue | Out-Null

# 5. Enumerazione basata sull'accesso: ognuno vede solo la propria cartella
Set-SmbShare -Name $share -FolderEnumerationMode AccessBased -Force

# Verifica
"--- NTFS $path"
(Get-Acl $path).Access | Format-Table IdentityReference, FileSystemRights, InheritanceFlags, PropagationFlags -AutoSize | Out-Host
"--- Condivisione $share"
Get-SmbShareAccess -Name $share | Format-Table AccountName, AccessControlType, AccessRight -AutoSize | Out-Host
Get-SmbShare -Name $share | Format-Table Name, Path, FolderEnumerationMode, EncryptData -AutoSize | Out-Host
