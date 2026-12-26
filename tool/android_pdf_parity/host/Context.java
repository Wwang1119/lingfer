package android.content;

import android.content.res.AssetManager;

/** Only the two resource calls used by the PDFBox loader are provided on the JVM. */
public final class Context {
    public Context getApplicationContext() { return this; }
    public AssetManager getAssets() { return new AssetManager(); }
}
