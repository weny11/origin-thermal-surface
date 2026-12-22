using System;

// BGRA buffers are flattened on white by PowerShell. No GUI or drawing library needed here.
public static class OriginProofMetrics
{
    public sealed class Difference
    {
        public long pixels, changed, absoluteError;
        public int[] tiles;
        public byte[] overlay;
    }

    public static Difference Compare(byte[] reference, byte[] trial, byte[] mask,
                                     int width, int height, int threshold, int tile)
    {
        int cols = (width + tile - 1) / tile;
        var d = new Difference {
            tiles = new int[cols * ((height + tile - 1) / tile)],
            overlay = new byte[reference.Length]
        };
        for (int i = 0; i < mask.Length; i++) {
            int j = 4 * i;
            int b = reference[j] - trial[j], g = reference[j+1] - trial[j+1], r = reference[j+2] - trial[j+2];
            bool visible = mask[i] == 0;
            int largest = Math.Max(Math.Abs(b), Math.Max(Math.Abs(g), Math.Abs(r)));
            if (visible) {
                d.pixels++;
                d.absoluteError += Math.Abs(b) + Math.Abs(g) + Math.Abs(r);
            }
            int color;
            if (visible && largest >= threshold) {
                d.changed++;
                d.tiles[(i / width / tile) * cols + (i % width / tile)]++;
                int light = (3 * r + 6 * g + b) / 10;
                color = light < -threshold / 2 ? 0xCB2665 : light > threshold / 2 ? 0x008984 : 0xEC9215;
            } else {
                int grey = (reference[j] + 6 * reference[j+1] + 3 * reference[j+2]) / 10;
                color = (visible ? 255 - (255 - grey) / 3 : 234) * 0x010101;
            }
            d.overlay[j] = (byte)(color & 255);
            d.overlay[j+1] = (byte)((color >> 8) & 255);
            d.overlay[j+2] = (byte)(color >> 16);
            d.overlay[j+3] = 255;
        }
        return d;
    }
}
