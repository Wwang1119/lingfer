package android.graphics;

import java.awt.geom.Area;
import java.awt.geom.Path2D;

/** PDFBox makes a clipping path before processing any text operators. */
public final class Path {
    public enum Op { INTERSECT }
    private final Path2D.Float data;
    public Path() { data = new Path2D.Float(); }
    public Path(Path other) { data = new Path2D.Float(other.data); }
    public void moveTo(float x, float y) { data.moveTo(x, y); }
    public void lineTo(float x, float y) { data.lineTo(x, y); }
    public void close() { data.closePath(); }
    public boolean op(Path other, Op action) {
        if (action != Op.INTERSECT) throw new UnsupportedOperationException();
        Area result = new Area(data);
        result.intersect(new Area(other.data));
        data.reset();
        data.append(result, false);
        return true;
    }
}
