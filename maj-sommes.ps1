# Régénère SHA256SUMS.txt après une modification volontaire du paquet.
$racine = $PSScriptRoot
$fichiers = @(Get-Item "$racine\detecter-capteurs.ps1") + @(Get-ChildItem "$racine\app", "$racine\config", "$racine\prerequis" -Recurse -File)
$lignes = $fichiers | ForEach-Object {
    "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)  $($_.FullName.Substring($racine.Length + 1))"
}
[IO.File]::WriteAllLines("$racine\SHA256SUMS.txt", [string[]]$lignes, (New-Object Text.UTF8Encoding $true))
Write-Host "$($lignes.Count) fichiers."