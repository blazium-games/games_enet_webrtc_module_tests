$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Resolve-Path (Join-Path $here "..")
$bin = $env:BLAZIUM_BIN
if (-not $bin) {
  $bin = "blazium"
}
$env:SIGNAL_LIVE = "1"
& $bin --headless --path $root -s run_tests.gd
exit $LASTEXITCODE
