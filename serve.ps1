# 아주 작은 로컬 웹 서버: 이 폴더의 파일을 http://localhost:<Port> 으로 보여줍니다.
param([int]$Port = 8000)
$root = $PSScriptRoot
$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Serving $root at http://localhost:$Port/"

$types = @{
  '.html' = 'text/html; charset=utf-8'; '.css' = 'text/css'; '.js' = 'text/javascript'
  '.png' = 'image/png'; '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'
  '.gif' = 'image/gif'; '.webp' = 'image/webp'; '.svg' = 'image/svg+xml'
  '.mp4' = 'video/mp4'
}

while ($listener.IsListening) {
  $ctx = $listener.GetContext()
  $path = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath.TrimStart('/'))
  if ($path -eq '') { $path = 'index.html' }
  $file = [System.IO.Path]::GetFullPath((Join-Path $root $path))
  if ($file.StartsWith($root) -and (Test-Path $file -PathType Leaf)) {
    $ext = [System.IO.Path]::GetExtension($file).ToLower()
    $ctx.Response.ContentType = if ($types[$ext]) { $types[$ext] } else { 'application/octet-stream' }
    $ctx.Response.Headers['Accept-Ranges'] = 'bytes'
    $stream = [System.IO.File]::OpenRead($file)
    try {
      $total = $stream.Length
      $start = 0; $end = $total - 1
      # 영상은 브라우저가 "몇 번째 바이트부터 보내 줘"(Range)라고 요청해요
      $range = $ctx.Request.Headers['Range']
      if ($range -match '^bytes=(\d*)-(\d*)$') {
        if ($Matches[1] -ne '') { $start = [long]$Matches[1] }
        if ($Matches[2] -ne '') { $end = [Math]::Min([long]$Matches[2], $total - 1) }
        elseif ($Matches[1] -eq '') { $start = [Math]::Max(0, $total - [long]$Matches[2]) }
        $ctx.Response.StatusCode = 206
        $ctx.Response.Headers['Content-Range'] = "bytes $start-$end/$total"
      }
      $length = $end - $start + 1
      $ctx.Response.ContentLength64 = $length
      $stream.Position = $start
      $buffer = New-Object byte[] 65536
      $left = $length
      while ($left -gt 0) {
        $read = $stream.Read($buffer, 0, [Math]::Min($buffer.Length, $left))
        if ($read -le 0) { break }
        try { $ctx.Response.OutputStream.Write($buffer, 0, $read) } catch { break }
        $left -= $read
      }
    } finally { $stream.Close() }
  } else {
    $ctx.Response.StatusCode = 404
  }
  try { $ctx.Response.Close() } catch {}
}
