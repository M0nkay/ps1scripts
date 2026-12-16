# Utenti.ps1 - mette ogni utente nel suo reparto e crea la sua cartella Home
# Eseguire come Domain Admin sul DC (DC-SERVER-Gruppo3). Si puo' rilanciare senza danni.
# Sostituisce Home-Utenti.ps1.
# La lettera O: la assegna la GPO delle unita' mappate: qui si creano solo cartelle e permessi.

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$fs     = 'FILE-SERVER-GRUPPO3'
$dom    = 'LABGRUPPO3'
$root   = "\\$fs\Home"
$gruppi = 'Amministrazione','Magazzino','Produzione','Spedizione'

# >>> DA MODIFICARE: utente (SamAccountName, vedi Stato.ps1) = reparto <<<
$mappa = [ordered]@{
    'Utente1' = 'Amministrazione'
    'Utente2' = 'Magazzino'
    'Utente3' = 'Produzione'
    'Utente4' = 'Spedizione'
    'Utente5' = 'Amministrazione'
}

''
'Assegnazione che sto per applicare (ogni utente finisce SOLO nel reparto indicato):'
$mappa.GetEnumerator() |
    Format-Table @{ n = 'Utente'; e = { $_.Key } }, @{ n = 'Reparto'; e = { $_.Value } } -AutoSize | Out-Host
if ((Read-Host 'Confermi? (s/n)') -ne 's') {
    'Annullato, nessuna modifica.'
    exit
}

foreach ($nome in @($mappa.Keys)) {
    $rep = $mappa[$nome]
    if ($gruppi -notcontains $rep) { throw "Reparto sconosciuto per ${nome}: $rep" }

    $u   = Get-ADUser -Identity $nome -Properties MemberOf
    $sam = $u.SamAccountName

    # 1. Gruppi: dentro il suo reparto, fuori dagli altri tre
    foreach ($g in $gruppi) {
        $dn     = (Get-ADGroup -Identity $g).DistinguishedName
        $dentro = $u.MemberOf -contains $dn
        if (($g -eq $rep) -and (-not $dentro)) {
            Add-ADGroupMember -Identity $g -Members $sam
        }
        if (($g -ne $rep) -and $dentro) {
            Remove-ADGroupMember -Identity $g -Members $sam -Confirm:$false
        }
    }

    # 2. Cartella personale: ci entra solo l'utente (piu' SYSTEM e Administrators ereditati)
    $p = Join-Path $root $sam
    New-Item -ItemType Directory -Path $p -Force | Out-Null

    $a  = Get-Acl $p
    # cartelle: Modifica su "la cartella selezionata e le sottocartelle"
    $r1 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$sam", 'Modify', 'ContainerInherit', 'None', 'Allow')
    # solo file: Modifica senza Esecuzione file
    $r2 = New-Object System.Security.AccessControl.FileSystemAccessRule("$dom\$sam", 'Read, Write, Delete', 'ObjectInherit', 'InheritOnly', 'Allow')
    $a.AddAccessRule($r1)
    $a.AddAccessRule($r2)
    Set-Acl $p $a

    # 3. Nessuna lettera nel profilo AD: la Home la mappa solo la GPO (O:), cosi' non resta una Z:
    Set-ADUser -Identity $sam -Clear HomeDrive, HomeDirectory

    "OK  $sam -> $rep, $p"
}

# Verifica
''
'--- Risultato'
$righe = foreach ($nome in @($mappa.Keys)) {
    $u   = Get-ADUser -Identity $nome -Properties MemberOf
    $rep = @($u.MemberOf |
             ForEach-Object { ($_ -split ',')[0] -replace '^CN=', '' } |
             Where-Object { $gruppi -contains $_ })
    if (Test-Path (Join-Path $root $u.SamAccountName)) { $homeTxt = 'ok' } else { $homeTxt = 'MANCA' }
    [pscustomobject]@{
        Utente       = $u.SamAccountName
        Reparto      = $rep -join ', '
        CartellaHome = $homeTxt
    }
}
$righe | Format-Table -AutoSize | Out-Host
