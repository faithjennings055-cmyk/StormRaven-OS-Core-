# StormRaven desktop launcher — GitHub-hosted UI + local gateway.
param([string]$Action = "open")
$PagesUrl = "https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/"
$GatewayUrl = "http://127.0.0.1:8787"
switch ($Action) {
  "status" { Write-Output "pages=$PagesUrl gateway=$GatewayUrl" }
  "open"   { Start-Process $PagesUrl }
  default  { Write-Error "usage: stormraven-desktop.ps1 [open|status]"; exit 2 }
}
