# Reparto.ps1 - permessi NTFS e di condivisione per la share Reparto
# Eseguire come amministratore su FILE-SERVER-GRUPPO3
# Crea una cartella per reparto; il gruppo con lo stesso nome e' l'unico a entrarci.

$ErrorActionPreference = 'Stop'

$path    = 'C:\Shares\Reparto'
$share   = 'Reparto'
$dom     = 'LABGRUPPO3'
$reparti = 'Amministrazione','Magazzino','Produzione','Spedizione'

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
#    (entrano nella radice e vedono l'elenco, ma la voce non scende nelle sottocartelle)
$r = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\Domain Users", 'ReadAndExecute', 'None', 'None', 'Allow')
$acl.AddAccessRule($r)
Set-Acl $path $acl

# 4. Una cartella per reparto: il gruppo omonimo ha Modifica senza Esecuzione file
foreach ($rep in $reparti) {
    $p = Join-Path $path $rep
    New-Item -ItemType Directory -Path $p -Force | Out-Null

    $a  = Get-Acl $p
    # cartelle: Modifica su "la cartella selezionata e le sottocartelle"
    $r1 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$rep", 'Modify', 'ContainerInherit', 'None', 'Allow')
    # solo file: Modifica senza Esecuzione file
    $r2 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$rep", 'Read, Write, Delete', 'ObjectInherit', 'InheritOnly', 'Allow')
    $a.AddAccessRule($r1)
    $a.AddAccessRule($r2)
    Set-Acl $p $a
}

# 5. Permessi di condivisione: Domain Users = Modifica, Domain Admins = Controllo completo, via Everyone
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Users"  -AccessRight Change -Force | Out-Null
Grant-SmbShareAccess -Name $share -AccountName "$dom\Domain Admins" -AccessRight Full   -Force | Out-Null
Revoke-SmbShareAccess -Name $share -AccountName 'Everyone' -Force -ErrorAction SilentlyContinue | Out-Null

# 6. Enumerazione basata sull'accesso: ognuno vede solo la cartella del suo reparto
Set-SmbShare -Name $share -FolderEnumerationMode AccessBased -Force

# Verifica
"--- NTFS $path"
(Get-Acl $path).Access | Format-Table IdentityReference, FileSystemRights, InheritanceFlags, PropagationFlags -AutoSize | Out-Host
foreach ($rep in $reparti) {
    $p = Join-Path $path $rep
    "--- NTFS $p"
    (Get-Acl $p).Access | Format-Table IdentityReference, FileSystemRights, InheritanceFlags, PropagationFlags -AutoSize | Out-Host
}
"--- Condivisione $share"
Get-SmbShareAccess -Name $share | Format-Table AccountName, AccessControlType, AccessRight -AutoSize | Out-Host
Get-SmbShare -Name $share | Format-Table Name, Path, FolderEnumerationMode, EncryptData -AutoSize | Out-Host
