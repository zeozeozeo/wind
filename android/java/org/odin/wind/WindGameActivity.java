// GameActivity backend. Implementation in WindCommon.
package org.odin.wind;

import android.os.Bundle;
import com.google.androidgamesdk.GameActivity;

public class WindGameActivity extends GameActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        WindCommon.setup(this);
    }

    // Called from the native app thread.
    public static String pollText() { return WindCommon.pollText(); }
    public static long pollKey() { return WindCommon.pollKey(); }
    public static long pollDrag() { return WindCommon.pollDrag(); }
    public static String pollDrop() { return WindCommon.pollDrop(); }
    public static String pollPointer() { return WindCommon.pollPointer(); }
    public static int pollImeVisible() { return WindCommon.pollImeVisible(); }
    public static int pollDisplayChanged() { return WindCommon.pollDisplayChanged(); }
    public static long pollInsets() { return WindCommon.pollInsets(); }
    public static int unicodeChar(int keyCode, int metaState) {
        return WindCommon.unicodeChar(keyCode, metaState);
    }
    public static byte[] readImageClipboardUI(GameActivity activity) {
        return WindCommon.readImageClipboardUI(activity);
    }
    public static int displayIdUI(GameActivity activity) {
        return WindCommon.displayIdUI(activity);
    }

    public static void showKeyboardUI(final GameActivity activity, final boolean show) {
        WindCommon.showKeyboardUI(activity, show);
    }

    public static void capturePointerUI(final GameActivity activity, final boolean capture) {
        WindCommon.capturePointerUI(activity, capture);
    }

    public static void setTitleUI(final GameActivity activity, final String title) {
        WindCommon.setTitleUI(activity, title);
    }

    public static void setOpacityUI(final GameActivity activity, final float alpha) {
        WindCommon.setOpacityUI(activity, alpha);
    }

    public static void setVisibleUI(final GameActivity activity, final boolean visible) {
        WindCommon.setVisibleUI(activity, visible);
    }

    public static void minimizeUI(final GameActivity activity) {
        WindCommon.minimizeUI(activity);
    }

    public static void requestFocusUI(final GameActivity activity) {
        WindCommon.requestFocusUI(activity);
    }

    public static void setPointerIconUI(final GameActivity activity, final int type) {
        WindCommon.setPointerIconUI(activity, type);
    }

    public static void setIconUI(
            final GameActivity activity,
            final int[] pixels,
            final int width,
            final int height) {
        WindCommon.setIconUI(activity, pixels, width, height);
    }

    public static void setCustomPointerIconUI(
            final GameActivity activity,
            final int[] pixels,
            final int width,
            final int height,
            final int hotX,
            final int hotY) {
        WindCommon.setCustomPointerIconUI(activity, pixels, width, height, hotX, hotY);
    }

    public static void setSizeLimitsUI(
            final GameActivity activity,
            final int mnw,
            final int mnh,
            final int mxw,
            final int mxh) {
        WindCommon.setSizeLimitsUI(activity, mnw, mnh, mxw, mxh);
    }

    public static void setAspectRatioUI(
            final GameActivity activity,
            final int ratioWidth,
            final int ratioHeight) {
        WindCommon.setAspectRatioUI(activity, ratioWidth, ratioHeight);
    }

    public static void raiseUI(final GameActivity activity) {
        WindCommon.raiseUI(activity);
    }

    public static void flashUI(final GameActivity activity, final boolean cancel) {
        WindCommon.flashUI(activity, cancel);
    }

    public static void setImmersiveUI(final GameActivity activity, final boolean enabled) {
        WindCommon.setImmersiveUI(activity, enabled);
    }
}
