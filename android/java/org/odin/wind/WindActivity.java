// NativeActivity backend
package org.odin.wind;

import android.app.NativeActivity;
import android.os.Bundle;

public class WindActivity extends NativeActivity {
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
    public static byte[] readImageClipboardUI(NativeActivity activity) {
        return WindCommon.readImageClipboardUI(activity);
    }
    public static int displayIdUI(NativeActivity activity) {
        return WindCommon.displayIdUI(activity);
    }

    public static void showKeyboardUI(final NativeActivity activity, final boolean show) {
        WindCommon.showKeyboardUI(activity, show);
    }

    public static void capturePointerUI(final NativeActivity activity, final boolean capture) {
        WindCommon.capturePointerUI(activity, capture);
    }

    public static void setTitleUI(final NativeActivity activity, final String title) {
        WindCommon.setTitleUI(activity, title);
    }

    public static void setOpacityUI(final NativeActivity activity, final float alpha) {
        WindCommon.setOpacityUI(activity, alpha);
    }

    public static void setVisibleUI(final NativeActivity activity, final boolean visible) {
        WindCommon.setVisibleUI(activity, visible);
    }

    public static void minimizeUI(final NativeActivity activity) {
        WindCommon.minimizeUI(activity);
    }

    public static void requestFocusUI(final NativeActivity activity) {
        WindCommon.requestFocusUI(activity);
    }

    public static void setPointerIconUI(final NativeActivity activity, final int type) {
        WindCommon.setPointerIconUI(activity, type);
    }

    public static void setIconUI(
            final NativeActivity activity,
            final int[] pixels,
            final int width,
            final int height) {
        WindCommon.setIconUI(activity, pixels, width, height);
    }

    public static void setCustomPointerIconUI(
            final NativeActivity activity,
            final int[] pixels,
            final int width,
            final int height,
            final int hotX,
            final int hotY) {
        WindCommon.setCustomPointerIconUI(activity, pixels, width, height, hotX, hotY);
    }

    public static void setSizeLimitsUI(
            final NativeActivity activity,
            final int mnw,
            final int mnh,
            final int mxw,
            final int mxh) {
        WindCommon.setSizeLimitsUI(activity, mnw, mnh, mxw, mxh);
    }

    public static void setAspectRatioUI(
            final NativeActivity activity,
            final int ratioWidth,
            final int ratioHeight) {
        WindCommon.setAspectRatioUI(activity, ratioWidth, ratioHeight);
    }

    public static void raiseUI(final NativeActivity activity) {
        WindCommon.raiseUI(activity);
    }

    public static void flashUI(final NativeActivity activity, final boolean cancel) {
        WindCommon.flashUI(activity, cancel);
    }

    public static void setImmersiveUI(final NativeActivity activity, final boolean enabled) {
        WindCommon.setImmersiveUI(activity, enabled);
    }
}
