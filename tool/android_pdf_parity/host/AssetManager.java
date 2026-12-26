package android.content.res;

import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;

/** Use the same bundled PDFBox fonts and encoding tables as the application. */
public final class AssetManager {
    public InputStream open(String name) throws IOException {
        InputStream input = getClass().getClassLoader().getResourceAsStream("assets/" + name);
        if (input == null) throw new FileNotFoundException(name);
        return input;
    }
}
