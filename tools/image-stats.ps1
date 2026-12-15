# Frame statistics for visual acceptance criteria (CORE-07-AC2 and later look checks).
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools/image-stats.ps1 <image> [<image> ...]
# Prints per image: clipped highlight share (pixels with Rec. 709 luma >= 0.98), mean luma and the
# luma standard deviation (0..1, sRGB values). Uses only System.Drawing from .NET (no packages).
param([Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Paths)

Add-Type -AssemblyName System.Drawing

foreach ($path in $Paths) {
    $full = (Resolve-Path $path).Path
    $bmp = [System.Drawing.Bitmap]::FromFile($full)
    try {
        $rect = New-Object System.Drawing.Rectangle 0, 0, $bmp.Width, $bmp.Height
        $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
        $stride = $data.Stride
        $bytes = New-Object byte[] ($stride * $bmp.Height)
        [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
        $bmp.UnlockBits($data)
        $n = 0; $clipped = 0; $sum = 0.0; $sumSq = 0.0
        for ($y = 0; $y -lt $bmp.Height; $y += 2) {
            $row = $y * $stride
            for ($x = 0; $x -lt $bmp.Width; $x += 2) {
                $i = $row + $x * 3
                # Format24bppRgb is stored as B, G, R
                $l = (0.0722 * $bytes[$i] + 0.7152 * $bytes[$i + 1] + 0.2126 * $bytes[$i + 2]) / 255.0
                $n++; $sum += $l; $sumSq += $l * $l
                if ($l -ge 0.98) { $clipped++ }
            }
        }
        $mean = $sum / $n
        $std = [Math]::Sqrt([Math]::Max([double]0, $sumSq / $n - $mean * $mean))
        "{0}: clipped {1:P2}, mean {2:N3}, std {3:N3} ({4} px sampled)" -f (Split-Path $full -Leaf), ($clipped / $n), $mean, $std, $n
    } finally {
        $bmp.Dispose()
    }
}
