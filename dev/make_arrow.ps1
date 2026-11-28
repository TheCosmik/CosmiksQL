param([string]$OutTga, [string]$OutPng)
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.IO;
using System.Drawing;
public static class ArrowGen {
    // Arrow pointing up, inside a radius of 0.45 so rotation never clips the corners.
    static double[] PX = { 0.50, 0.80, 0.50, 0.20 };
    static double[] PY = { 0.08, 0.82, 0.63, 0.82 };
    static bool Inside(double x, double y) {
        bool c = false;
        for (int i = 0, j = 3; i < 4; j = i++) {
            if (((PY[i] > y) != (PY[j] > y)) && (x < (PX[j] - PX[i]) * (y - PY[i]) / (PY[j] - PY[i]) + PX[i])) c = !c;
        }
        return c;
    }
    static double EdgeDist(double x, double y) {
        double best = 9;
        for (int i = 0, j = 3; i < 4; j = i++) {
            double ax = PX[j], ay = PY[j], bx = PX[i], by = PY[i];
            double dx = bx - ax, dy = by - ay;
            double t = ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy);
            t = Math.Max(0, Math.Min(1, t));
            double qx = ax + t * dx - x, qy = ay + t * dy - y;
            best = Math.Min(best, Math.Sqrt(qx * qx + qy * qy));
        }
        return best;
    }
    public static void Make(int n, string tga, string png) {
        int ss = 4;
        byte[] rgba = new byte[n * n * 4];
        for (int py = 0; py < n; py++) for (int px = 0; px < n; px++) {
            double r = 0, g = 0, b = 0, a = 0;
            for (int sy = 0; sy < ss; sy++) for (int sx = 0; sx < ss; sx++) {
                double x = (px + (sx + 0.5) / ss) / n, y = (py + (sy + 0.5) / ss) / n;
                if (!Inside(x, y)) continue;
                double v;
                if (EdgeDist(x, y) < 0.035) v = 0.08;            // dark outline
                else {
                    v = 1.0 - 0.22 * y;                          // lighter toward the tip
                    if (x > 0.5) v *= 0.78;                      // shaded right half for depth
                }
                r += v; g += v; b += v; a += 1;
            }
            int k = (py * n + px) * 4;
            if (a > 0) { r /= a; g /= a; b /= a; }
            rgba[k] = (byte)(r * 255); rgba[k + 1] = (byte)(g * 255); rgba[k + 2] = (byte)(b * 255);
            rgba[k + 3] = (byte)(a / (ss * ss) * 255);
        }
        using (var fs = new FileStream(tga, FileMode.Create)) {
            byte[] h = new byte[18];
            h[2] = 2; h[12] = (byte)(n & 255); h[13] = (byte)(n >> 8); h[14] = (byte)(n & 255); h[15] = (byte)(n >> 8);
            h[16] = 32; h[17] = 8; // 8 alpha bits, bottom-left origin
            fs.Write(h, 0, 18);
            for (int py = n - 1; py >= 0; py--) for (int px = 0; px < n; px++) {
                int k = (py * n + px) * 4;
                fs.WriteByte(rgba[k + 2]); fs.WriteByte(rgba[k + 1]); fs.WriteByte(rgba[k]); fs.WriteByte(rgba[k + 3]);
            }
        }
        using (var bmp = new Bitmap(n, n)) {
            for (int py = 0; py < n; py++) for (int px = 0; px < n; px++) {
                int k = (py * n + px) * 4;
                bmp.SetPixel(px, py, Color.FromArgb(rgba[k + 3], rgba[k], rgba[k + 1], rgba[k + 2]));
            }
            bmp.Save(png);
        }
    }
}
"@
New-Item -ItemType Directory -Force (Split-Path $OutTga) | Out-Null
[ArrowGen]::Make(128, $OutTga, $OutPng)
"ok"
