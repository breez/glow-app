package technology.breez.glow;

import android.content.pm.ActivityInfo;
import android.content.res.Configuration;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.ViewParent;
import androidx.activity.EdgeToEdge;
import androidx.activity.SystemBarStyle;
import androidx.core.view.WindowCompat;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        lockPortraitOnPhones(getResources().getConfiguration());
        super.onCreate(savedInstanceState);
        // Edge-to-edge on every Android version, not only where Android 15
        // enforces it. This replaces the deprecated status/navigation bar
        // color calls the Play Console flagged; the patched SystemBars
        // plugin pads the WebView for the keyboard and hands the bar
        // insets to glow-web as CSS variables.
        //
        // Both bars transparent with light icons: Glow is dark-only, and
        // the default style would lay a white scrim behind three-button
        // navigation on a light-mode device.
        EdgeToEdge.enable(
            this,
            SystemBarStyle.dark(Color.TRANSPARENT),
            SystemBarStyle.dark(Color.TRANSPARENT)
        );
        stopNativeBarPadding();
    }

    // Before Android 11 the views between the decor and the WebView
    // (the window's content root, AppCompat's action bar root) fit
    // system windows whenever the edge-to-edge flags below are missing,
    // padding the page for the bars on top of the CSS insets glow-web
    // applies. EMUI drops those flags whenever another window takes
    // focus: a passkey prompt, the share sheet, the gallery picker, a
    // permission dialog, or the app going to the background. Turning
    // fitting off on those views keeps the layout the same whether the
    // flags are there or not. The decor view's own listener (the
    // patched SystemBars plugin) still handles the keyboard.
    private void stopNativeBarPadding() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R || getBridge() == null || getBridge().getWebView() == null) {
            return;
        }
        View decor = getWindow().getDecorView();
        ViewParent parent = getBridge().getWebView().getParent();
        while (parent instanceof View && parent != decor) {
            ((View) parent).setFitsSystemWindows(false);
            parent = parent.getParent();
        }
    }

    // Before Android 11, edge-to-edge is a set of system UI visibility
    // flags on the decor view, and some builds (EMUI on a Huawei P20)
    // drop them when the app loses focus. Set them again when it comes
    // back; this is a no-op when they survived. stopNativeBarPadding()
    // keeps the layout right while they are missing.
    @Override
    public void onResume() {
        super.onResume();
        keepEdgeToEdge();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            keepEdgeToEdge();
        }
    }

    private void keepEdgeToEdge() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        }
    }

    // configChanges keeps the activity alive across a fold or unfold, so
    // the screen can change size class without onCreate running again.
    @Override
    public void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        lockPortraitOnPhones(newConfig);
    }

    // Portrait on phones only. The lock lives here, not in the manifest:
    // Android 16 ignores an orientation lock on large screens for apps
    // targeting API 36, and Play flags a manifest lock for that reason.
    // 600dp is the platform's own large-screen line. Smallest width does
    // not change on rotation, so the result cannot flip back and forth.
    //
    // ponytail: reads the window, not the display. In split screen on
    // Android 15 and older, a tablet half narrower than 600dp stays
    // portrait, as the whole app did before. Switch to the display's
    // maximum window metrics if that matters.
    private void lockPortraitOnPhones(Configuration config) {
        int orientation = config.smallestScreenWidthDp < 600
            ? ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            : ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED;
        setRequestedOrientation(orientation);
    }
}
