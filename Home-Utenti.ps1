# Home-Utenti.ps1 - crea la cartella personale di ogni utente e la collega come Z:
# Eseguire come Domain Admin sul DC (DC-SERVER-Gruppo3), DOPO Home.ps1 sul file server.
# Alternativa senza script: Utenti e computer di AD > Proprieta' > Profilo > Connetti Z:
# Utenti interessati: i membri dei gruppi di reparto elencati in $gruppi.

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$server = 'FILE-SERVER-GRUPPO3'
$root   = "\\$server\Home"
$dom    = 'LABGRUPPO3'
$drive  = 'Z:'
$gruppi = 'Amministrazione','Magazzino','Produzione','Spedizione'

# Utenti = membri dei gruppi di reparto, senza doppioni
$utenti = $gruppi |
    ForEach-Object { Get-ADGroupMember -Identity $_ -Recursive } |
    Where-Object { $_.objectClass -eq 'user' } |
    Sort-Object SamAccountName -Unique

foreach ($u in $utenti) {
    $sam = $u.SamAccountName
    $p   = Join-Path $root $sam
    New-Item -ItemType Directory -Path $p -Force | Out-Null

    $a  = Get-Acl $p
    # cartelle: Modifica su "la cartella selezionata e le sottocartelle"
    $r1 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$sam", 'Modify', 'ContainerInherit', 'None', 'Allow')
    # solo file: Modifica senza Esecuzione file
    $r2 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$sam", 'Read, Write, Delete', 'ObjectInherit', 'InheritOnly', 'Allow')
    $a.AddAccessRule($r1)
    $a.AddAccessRule($r2)
    Set-Acl $p $a

    # Attributi AD: la cartella viene montata come Z: al logon
    Set-ADUser -Identity $sam -HomeDrive $drive -HomeDirectory $p

    "OK  $sam -> $p"
}

# Verifica
"--- Utenti configurati"
$utenti | ForEach-Object { Get-ADUser -Identity $_.SamAccountName -Properties HomeDrive, HomeDirectory } |
    Format-Table SamAccountName, HomeDrive, HomeDirectory -AutoSize | Out-Host
