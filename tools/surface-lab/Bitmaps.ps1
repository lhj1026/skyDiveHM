param([Parameter(Mandatory)][string]$Destination)
Add-Type -AssemblyName System.Drawing
function New-CardImage([string]$Code) {
  $bitmap=[Drawing.Bitmap]::new(540,216)
  $canvas=[Drawing.Graphics]::FromImage($bitmap)
  $font=[Drawing.Font]::new('Arial',156,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
  $stream=[IO.MemoryStream]::new()
  try {
    $canvas.Clear([Drawing.Color]::FromArgb(20,62,53))
    $canvas.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $size=$canvas.MeasureString($Code,$font)
    $canvas.DrawString($Code,$font,[Drawing.Brushes]::White,((540-$size.Width)/2),((216-$size.Height)/2))
    $bitmap.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
    'data:image/png;base64,'+[Convert]::ToBase64String($stream.ToArray())
  } finally {
    $stream.Dispose()
    $font.Dispose()
    $canvas.Dispose()
    $bitmap.Dispose()
  }
}
$cards=@(New-CardImage '7514';New-CardImage '2638')
"export default $(ConvertTo-Json -InputObject $cards -Compress)" | Set-Content $Destination -Encoding utf8NoBOM
