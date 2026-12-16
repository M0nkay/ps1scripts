# Etichette-Reparto.ps1 - nella GPO delle unita' mappate sostituisce la voce N: unica
# con quattro voci N:, una per reparto. Stessa share (\\...\Reparto), ma:
#   - l'etichetta dell'unita' e' il nome del reparto (es. "Amministrazione (N:)")
#   - ogni voce vale solo per i membri del gruppo con quel nome
# Eseguire come Domain Admin sul DC. Si puo' rilanciare senza danni.
# Prima di modificare salva una copia: Drives.xml.bak (solo la prima volta).

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module GroupPolicy

$gpoName = 'Mappatura unita'
$lettera = 'N'
$gruppi  = 'Amministrazione','Magazzino','Produzione','Spedizione'

$ad   = Get-ADDomain
$dns  = $ad.DNSRoot
$nb   = $ad.NetBIOSName
$gpo  = Get-GPO -Name $gpoName
$dir  = "\\$dns\SYSVOL\$dns\Policies\{$($gpo.Id)}"
$file = "$dir\User\Preferences\Drives\Drives.xml"
$ini  = "$dir\GPT.INI"

# 0. Copia di sicurezza (non sovrascrive una copia gia' esistente)
if (-not (Test-Path "$file.bak")) { Copy-Item $file "$file.bak" }

# 1. Carica le unita' mappate della GPO
$xml = New-Object System.Xml.XmlDocument
$xml.Load($file)
$radice = $xml.DocumentElement

$vecchi = @($radice.SelectNodes('Drive') | Where-Object { $_.SelectSingleNode('Properties').GetAttribute('letter') -eq $lettera })
if ($vecchi.Count -eq 0) { throw "Nella GPO '$gpoName' non c'e' nessuna unita' ${lettera}:" }
$base = $vecchi[0]

# 2. Una copia della voce per ogni reparto: etichetta = reparto, filtro = gruppo
foreach ($g in $gruppi) {
    $sid = (Get-ADGroup -Identity $g).SID.Value

    $n = $base.CloneNode($true)
    $n.SetAttribute('uid', '{' + [guid]::NewGuid().ToString().ToUpper() + '}')
    $n.SetAttribute('changed', (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))
    $n.SelectSingleNode('Properties').SetAttribute('label', $g)

    foreach ($f in @($n.SelectNodes('Filters'))) { [void]$n.RemoveChild($f) }

    $fg = $xml.CreateElement('FilterGroup')
    $fg.SetAttribute('bool', 'AND')
    $fg.SetAttribute('not', '0')
    $fg.SetAttribute('name', "$nb\$g")
    $fg.SetAttribute('sid', $sid)
    $fg.SetAttribute('userContext', '1')
    $fg.SetAttribute('primaryGroup', '0')
    $fg.SetAttribute('localGroup', '0')

    $filtri = $xml.CreateElement('Filters')
    [void]$filtri.AppendChild($fg)
    [void]$n.AppendChild($filtri)
    [void]$radice.AppendChild($n)
}

# 3. Togli le voci N: di prima e salva
foreach ($v in $vecchi) { [void]$radice.RemoveChild($v) }
$xml.Save($file)

# 4. Aumenta la versione della GPO (parte utente), cosi' i client rileggono le unita' al logon
$dn  = "CN={$($gpo.Id)},CN=Policies,CN=System,$($ad.DistinguishedName)"
$obj = Get-ADObject -Identity $dn -Properties versionNumber
$new = [int]$obj.versionNumber + 65536
Set-ADObject -Identity $dn -Replace @{ versionNumber = $new }
(Get-Content $ini) -replace '^Version=\d+', "Version=$new" | Set-Content $ini -Encoding ASCII

# Verifica
''
"--- Unita' mappate nella GPO '$gpoName' (versione $new)"
$chk = New-Object System.Xml.XmlDocument
$chk.Load($file)
$righe = foreach ($d in $chk.DocumentElement.SelectNodes('Drive')) {
    $p  = $d.SelectSingleNode('Properties')
    $fn = $d.SelectSingleNode('Filters/FilterGroup')
    if ($fn) { $solo = $fn.GetAttribute('name') } else { $solo = '(tutti)' }
    [pscustomobject]@{
        Lettera   = $p.GetAttribute('letter')
        Percorso  = $p.GetAttribute('path')
        Etichetta = $p.GetAttribute('label')
        SoloPer   = $solo
    }
}
$righe | Format-Table -AutoSize | Out-Host
"Copia di sicurezza: $file.bak"
