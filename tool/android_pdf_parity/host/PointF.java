package android.graphics;

/** Coordinates for PDFBox matrix calculations in the host-only test. */
public final class PointF {
    public float x, y;
    public PointF(float x, float y) { set(x, y); }
    public void set(float x, float y) { this.x = x; this.y = y; }
}
