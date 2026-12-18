# Run from Windows PowerShell with -STA after a Flutter Windows build.
# Isolated WebView2 smoke test. No credentials, user library or playback.
$ErrorActionPreference = 'Stop'
$build = Join-Path (Split-Path $PSScriptRoot) 'build'
$pkg = Join-Path $build 'windows\x64\packages\Microsoft.Web.WebView2'
$env:Path = (Join-Path $pkg 'runtimes\win-x64\native') + ';' + $env:Path
Add-Type -AssemblyName System.Windows.Forms
Add-Type -Path (Join-Path $pkg 'lib\net462\Microsoft.Web.WebView2.Core.dll')
Add-Type -Path (Join-Path $pkg 'lib\net462\Microsoft.Web.WebView2.WinForms.dll')
function Wait-WebViewTask($task) {
  $end = [DateTime]::UtcNow.AddSeconds(30)
  while (!$task.IsCompleted) {
    if ([DateTime]::UtcNow -gt $end) {throw 'WebView2 timeout'}
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 20
  }
  $task.GetAwaiter().GetResult()
}
$window = New-Object System.Windows.Forms.Form
$view = New-Object Microsoft.Web.WebView2.WinForms.WebView2
try {
  $window.Controls.Add($view)
  $null = $window.Handle
  $null = $view.Handle
  $envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null,(Join-Path $build 'musicKitProfile'),$null)
  $environment = Wait-WebViewTask $envTask
  $null = Wait-WebViewTask ($view.EnsureCoreWebView2Async($environment))
  $view.NavigateToString('<html><script src="https://js-cdn.music.apple.com/musickit/v3/musickit.js"></script></html>')
  for ($i=0; $i -lt 80; $i++) {
    $ready = Wait-WebViewTask ($view.ExecuteScriptAsync("typeof window.MusicKit?.configure === 'function'"))
    if ($ready -eq 'true') { Write-Output 'MusicKit JS v3 available in WebView2'; return }
    Start-Sleep -Milliseconds 200
  }
  throw 'MusicKit did not initialise'
} finally {
  $view.Dispose()
  $window.Dispose()
}
