# Stato.ps1 - controllo in SOLA LETTURA: non modifica nulla
# Eseguire come Domain Admin sul DC (DC-SERVER-Gruppo3)
# Mostra: membri dei gruppi di reparto, stato di ogni utente, share, GPO e unita' mappate.

$ErrorActionPreference = 'Continue'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$fs     = 'FILE-SERVER-GRUPPO3'
$gruppi = 'Amministrazione','Magazzino','Produzione','Spedizione'
$share  = 'Dati','Reparto','Home'
$dns    = (Get-ADDomain).DNSRoot

''
'=== 1. Gruppi di reparto e loro membri'
foreach ($g in $gruppi) {
    try {
        $m = @(Get-ADGroupMember -Identity $g -ErrorAction Stop | ForEach-Object { $_.SamAccountName })
        if ($m.Count -eq 0) { $txt = '(VUOTO)' } else { $txt = $m -join ', ' }
    } catch {
        $txt = '(GRUPPO NON TROVATO)'
    }
    '{0,-16} {1}' -f $g, $txt
}

''
'=== 2. Utenti: reparto, cartella Home, lettera nel profilo AD, posizione'
Get-ADUser -Filter 'Enabled -eq $true' -Properties MemberOf, HomeDrive, HomeDirectory |
    Where-Object { $_.SamAccountName -ne 'Administrator' } |
    ForEach-Object {
        $u   = $_
        $sam = $u.SamAccountName
        $rep = @($u.MemberOf |
                 ForEach-Object { ($_ -split ',')[0] -replace '^CN=', '' } |
                 Where-Object { $gruppi -contains $_ })
        if ($rep.Count -eq 0) { $repTxt = '(NESSUNO)' } else { $repTxt = $rep -join ', ' }
        if (Test-Path "\\$fs\Home\$sam") { $homeTxt = 'ok' } else { $homeTxt = 'MANCA' }
        [pscustomobject]@{
            Utente       = $sam
            Reparto      = $repTxt
            CartellaHome = $homeTxt
            HomeDrive    = $u.HomeDrive
            Posizione    = ($u.DistinguishedName -split ',', 2)[1]
        }
    } | Format-Table -AutoSize | Out-Host

''
"=== 3. Share su $fs"
try {
    Get-SmbShare -CimSession $fs -Name $share -ErrorAction Stop |
        Format-Table Name, Path, FolderEnumerationMode, EncryptData -AutoSize | Out-Host
    Get-SmbShareAccess -CimSession $fs -Name $share -ErrorAction Stop |
        Format-Table Name, AccountName, AccessRight -AutoSize | Out-Host
} catch {
    "Non riesco a interrogare ${fs}: $($_.Exception.Message)"
}

''
'=== 4. GPO collegate al dominio'
(Get-GPInheritance -Target (Get-ADDomain).DistinguishedName).GpoLinks |
    Format-Table DisplayName, Enabled, Order -AutoSize | Out-Host

'=== 5. Unita'' mappate definite nelle GPO (controlla lettera e percorso di O:)'
foreach ($gpo in (Get-GPO -All)) {
    $xml = "\\$dns\SYSVOL\$dns\Policies\{$($gpo.Id)}\User\Preferences\Drives\Drives.xml"
    if (Test-Path $xml) {
        "GPO: $($gpo.DisplayName)"
        ([xml](Get-Content $xml)).Drives.Drive |
            ForEach-Object { $_.Properties } |
            Format-Table letter, path, label, action -AutoSize | Out-Host
    }
}
