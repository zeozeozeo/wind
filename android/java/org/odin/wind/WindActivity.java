// Java glue for the wind Android backend.
package org.odin.wind;

import android.app.ActivityManager;
import android.app.NativeActivity;
import android.graphics.Bitmap;
import android.content.ClipData;
import android.content.ClipDescription;
import android.content.Context;
import android.os.Build;
import android.os.Bundle;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.DragEvent;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.PointerIcon;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;

import java.util.concurrent.ConcurrentLinkedQueue;

public class WindActivity extends NativeActivity {
    private static final ConcurrentLinkedQueue<String> textQueue =
            new ConcurrentLinkedQueue<String>();
    private static final ConcurrentLinkedQueue<Long> keyQueue =
            new ConcurrentLinkedQueue<Long>();
    private static final ConcurrentLinkedQueue<Long> dragQueue =
            new ConcurrentLinkedQueue<Long>();
    private static final ConcurrentLinkedQueue<String> dropQueue =
            new ConcurrentLinkedQueue<String>();
    private static final ConcurrentLinkedQueue<String> pointerQueue =
            new ConcurrentLinkedQueue<String>();
    private static WindView inputView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().getDecorView().setOnDragListener(new View.OnDragListener() {
            public boolean onDrag(View view, DragEvent event) {
                int action = event.getAction();
                int x = (int) event.getX();
                int y = (int) event.getY();
                int type = dragType(event.getClipDescription());
                switch (action) {
                case DragEvent.ACTION_DRAG_STARTED:
                    return true;
                case DragEvent.ACTION_DRAG_ENTERED:
                    enqueueDrag(1, x, y, type);
                    return true;
                case DragEvent.ACTION_DRAG_LOCATION:
                    enqueueDrag(2, x, y, type);
                    return true;
                case DragEvent.ACTION_DRAG_EXITED:
                    enqueueDrag(3, x, y, type);
                    return true;
                case DragEvent.ACTION_DROP:
                    enqueueDrag(4, x, y, type);
                    ClipData clip = event.getClipData();
                    if (clip != null && clip.getItemCount() > 0) {
                        ClipData.Item item = clip.getItemAt(0);
                        CharSequence text = item.coerceToText(WindActivity.this);
                        if (text != null) {
                            dropQueue.add(text.toString());
                        } else if (item.getUri() != null) {
                            dropQueue.add(item.getUri().toString());
                        }
                    }
                    return true;
                case DragEvent.ACTION_DRAG_ENDED:
                    enqueueDrag(0, x, y, type);
                    return true;
                }
                return false;
            }
        });
    }

    private static int dragType(ClipDescription description) {
        if (description == null) {
            return 0;
        }
        for (int i = 0; i < description.getMimeTypeCount(); i++) {
            String mime = description.getMimeType(i);
            if (mime != null && mime.startsWith("text/")) {
                return 1; // Text
            }
        }
        return 5; // Unknown
    }

    static void enqueueDrag(int action, int x, int y, int type) {
        dragQueue.add(Long.valueOf(
                (((long) action) << 40)
                | (((long) (x & 0xffff)) << 24)
                | (((long) (y & 0xffff)) << 8)
                | (type & 0xff)));
    }

    // Called from the native app thread.
    public static long pollDrag() {
        Long value = dragQueue.poll();
        return value == null ? -1L : value.longValue();
    }

    public static String pollDrop() {
        return dropQueue.poll();
    }

    static void enqueueText(String text) {
        if (text != null && !text.isEmpty()) {
            textQueue.add(text);
        }
    }

    static void enqueueKey(int code, int action) {
        keyQueue.add(Long.valueOf((((long) code) << 32) | (action & 0xffffffffL)));
    }

    // Called from the native app thread.
    public static String pollText() {
        return textQueue.poll();
    }

    public static long pollKey() {
        Long key = keyQueue.poll();
        return key == null ? -1L : key.longValue();
    }

    // Layout-aware character for a hardware key.
    public static int unicodeChar(int keyCode, int metaState) {
        return new KeyEvent(KeyEvent.ACTION_DOWN, keyCode).getUnicodeChar(metaState);
    }

    private static WindView ensureInputView(NativeActivity activity) {
        if (inputView == null) {
            inputView = new WindView(activity);
            inputView.setAlpha(0.0f);
            inputView.setFocusableInTouchMode(true);
            ViewGroup.LayoutParams params = new ViewGroup.LayoutParams(1, 1);
            ((ViewGroup) activity.getWindow().getDecorView()).addView(inputView, params);
        }
        return inputView;
    }

    public static void showKeyboardUI(final NativeActivity activity, final boolean show) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                InputMethodManager imm = (InputMethodManager) activity.getSystemService(
                        Context.INPUT_METHOD_SERVICE);
                if (imm == null) {
                    return;
                }
                if (show) {
                    ensureInputView(activity).requestFocus();
                    imm.showSoftInput(inputView, 0);
                } else {
                    if (inputView != null) {
                        imm.hideSoftInputFromWindow(inputView.getWindowToken(), 0);
                        inputView.clearFocus();
                        activity.getWindow().getDecorView().requestFocus();
                    }
                }
            }
        });
    }

    public static void capturePointerUI(final NativeActivity activity, final boolean capture) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                try {
                    WindView view = ensureInputView(activity);
                    if (android.os.Build.VERSION.SDK_INT < 26) {
                        return;
                    }
                    if (capture) {
                        view.requestFocus();
                        view.requestPointerCapture();
                    } else {
                        view.releasePointerCapture();
                    }
                } catch (Throwable ignored) {
                    // No luck
                }
            }
        });
    }

    public static void enqueuePointer(float dx, float dy, int buttons) {
        pointerQueue.add(Float.toString(dx) + "," + Float.toString(dy) + "," + buttons);
    }

    // Called from the native app thread.
    public static String pollPointer() {
        return pointerQueue.poll();
    }

    // Called from native app thred.
    public static void setTitleUI(final NativeActivity activity, final String title) {
        activity.runOnUiThread(new Runnable() {
            public void run() { activity.setTitle(title); }
        });
    }

    public static void setOpacityUI(final NativeActivity activity, final float alpha) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                WindowManager.LayoutParams params = activity.getWindow().getAttributes();
                params.alpha = alpha;
                activity.getWindow().setAttributes(params);
            }
        });
    }

    public static void setVisibleUI(final NativeActivity activity, final boolean visible) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                activity.getWindow().getDecorView().setVisibility(
                        visible ? View.VISIBLE : View.INVISIBLE);
            }
        });
    }

    public static void minimizeUI(final NativeActivity activity) {
        activity.runOnUiThread(new Runnable() {
            public void run() { activity.moveTaskToBack(true); }
        });
    }

    public static void requestFocusUI(final NativeActivity activity) {
        activity.runOnUiThread(new Runnable() {
            public void run() { activity.getWindow().getDecorView().requestFocus(); }
        });
    }

    public static void setPointerIconUI(final NativeActivity activity, final int type) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                PointerIcon icon = PointerIcon.getSystemIcon(activity, type);
                activity.getWindow().getDecorView().setPointerIcon(icon);
            }
        });
    }

    public static void setIconUI(
            final NativeActivity activity,
            final int[] pixels,
            final int width,
            final int height) {
        final int[] copy = pixels.clone();
        activity.runOnUiThread(new Runnable() {
            public void run() {
                Bitmap bitmap = Bitmap.createBitmap(
                        copy, width, height, Bitmap.Config.ARGB_8888);
                CharSequence label = activity.getTitle();
                ActivityManager.TaskDescription description =
                        new ActivityManager.TaskDescription(
                                label == null ? null : label.toString(), bitmap);
                activity.setTaskDescription(description);
            }
        });
    }

    public static void setCustomPointerIconUI(
            final NativeActivity activity,
            final int[] pixels,
            final int width,
            final int height,
            final int hotX,
            final int hotY) {
        final int[] copy = pixels.clone();
        activity.runOnUiThread(new Runnable() {
            public void run() {
                Bitmap bitmap = Bitmap.createBitmap(
                        copy, width, height, Bitmap.Config.ARGB_8888);
                PointerIcon icon = PointerIcon.create(bitmap, hotX, hotY);
                activity.getWindow().getDecorView().setPointerIcon(icon);
            }
        });
    }

    private static int minWidth, minHeight, maxWidth, maxHeight;

    public static void setSizeLimitsUI(
            final NativeActivity activity,
            final int mnw,
            final int mnh,
            final int mxw,
            final int mxh) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                minWidth = mnw;
                minHeight = mnh;
                maxWidth = mxw;
                maxHeight = mxh;
                View decor = activity.getWindow().getDecorView();
                decor.setMinimumWidth(mnw);
                decor.setMinimumHeight(mnh);

                WindowManager.LayoutParams params = activity.getWindow().getAttributes();
                boolean changed = false;
                if (params.width > 0) {
                    int w = params.width;
                    if (minWidth > 0 && w < minWidth) w = minWidth;
                    if (maxWidth > 0 && w > maxWidth) w = maxWidth;
                    if (w != params.width) { params.width = w; changed = true; }
                }
                if (params.height > 0) {
                    int h = params.height;
                    if (minHeight > 0 && h < minHeight) h = minHeight;
                    if (maxHeight > 0 && h > maxHeight) h = maxHeight;
                    if (h != params.height) { params.height = h; changed = true; }
                }
                if (changed) {
                    activity.getWindow().setAttributes(params);
                }
            }
        });
    }

    public static void setAspectRatioUI(
            final NativeActivity activity,
            final int ratioWidth,
            final int ratioHeight) {
        if (ratioWidth <= 0 || ratioHeight <= 0) {
            return;
        }
        activity.runOnUiThread(new Runnable() {
            public void run() {
                WindowManager.LayoutParams params = activity.getWindow().getAttributes();
                if (params.width <= 0 || params.height <= 0) {
                    return;
                }
                if ((long) params.width * ratioHeight > (long) params.height * ratioWidth) {
                    params.width = (int) ((long) params.height * ratioWidth / ratioHeight);
                } else {
                    params.height = (int) ((long) params.width * ratioHeight / ratioWidth);
                }
                activity.getWindow().setAttributes(params);
            }
        });
    }

    public static void raiseUI(final NativeActivity activity) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                try {
                    ActivityManager manager = (ActivityManager) activity.getSystemService(
                            Context.ACTIVITY_SERVICE);
                    if (manager != null) {
                        manager.moveTaskToFront(activity.getTaskId(), 0);
                    }
                } catch (Throwable ignored) {
                    // Background-start restrictions may reject this.
                }
            }
        });
    }

    public static void flashUI(final NativeActivity activity, final boolean cancel) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                Vibrator vibrator = (Vibrator) activity.getSystemService(
                        Context.VIBRATOR_SERVICE);
                if (vibrator == null || !vibrator.hasVibrator()) {
                    return;
                }
                if (cancel) {
                    vibrator.cancel();
                } else if (Build.VERSION.SDK_INT >= 26) {
                    vibrator.vibrate(VibrationEffect.createOneShot(
                            120, VibrationEffect.DEFAULT_AMPLITUDE));
                } else {
                    vibrator.vibrate(120);
                }
            }
        });
    }

    public static void setImmersiveUI(final NativeActivity activity, final boolean enabled) {
        activity.runOnUiThread(new Runnable() {
            public void run() {
                int flags = enabled
                        ? (View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                            | View.SYSTEM_UI_FLAG_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_STABLE)
                        : 0;
                activity.getWindow().getDecorView().setSystemUiVisibility(flags);
            }
        });
    }
}

class WindView extends View {
    WindView(Context context) {
        super(context);
    }

    @Override
    public boolean onCheckIsTextEditor() {
        return true;
    }

    private static boolean isTextKey(int keyCode) {
        switch (keyCode) {
        case KeyEvent.KEYCODE_BACK:
        case KeyEvent.KEYCODE_HOME:
        case KeyEvent.KEYCODE_MENU:
        case KeyEvent.KEYCODE_POWER:
        case KeyEvent.KEYCODE_VOLUME_UP:
        case KeyEvent.KEYCODE_VOLUME_DOWN:
            return false;
        }
        return true;
    }

    @Override
    public boolean onKeyDown(int keyCode, KeyEvent event) {
        if (!isTextKey(keyCode)) {
            return false;
        }
        WindActivity.enqueueKey(keyCode, event.getAction());
        return true;
    }

    @Override
    public boolean onKeyUp(int keyCode, KeyEvent event) {
        if (!isTextKey(keyCode)) {
            return false;
        }
        WindActivity.enqueueKey(keyCode, event.getAction());
        return true;
    }

    @Override
    public boolean onCapturedPointerEvent(MotionEvent event) {
        float dx = event.getAxisValue(MotionEvent.AXIS_RELATIVE_X);
        float dy = event.getAxisValue(MotionEvent.AXIS_RELATIVE_Y);
        WindActivity.enqueuePointer(dx, dy, event.getButtonState());
        return true;
    }

    @Override
    public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
        outAttrs.inputType = android.text.InputType.TYPE_CLASS_TEXT
                | android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE
                | android.text.InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS;
        outAttrs.imeOptions = EditorInfo.IME_FLAG_NO_EXTRACT_UI
                | EditorInfo.IME_FLAG_NO_FULLSCREEN;
        return new WindInputConnection(this);
    }
}

class WindInputConnection extends BaseInputConnection {
    private String composing = "";

    WindInputConnection(View target) {
        super(target, true);
    }

    private static void emitDiff(String oldText, String newText) {
        int prefix = 0;
        while (prefix < oldText.length() && prefix < newText.length()
                && oldText.charAt(prefix) == newText.charAt(prefix)) {
            prefix++;
        }
        int suffix = 0;
        while (suffix < oldText.length() - prefix && suffix < newText.length() - prefix
                && oldText.charAt(oldText.length() - 1 - suffix)
                    == newText.charAt(newText.length() - 1 - suffix)) {
            suffix++;
        }
        String deleted = oldText.substring(prefix, oldText.length() - suffix);
        String inserted = newText.substring(prefix, newText.length() - suffix);

        int backspaces = deleted.codePointCount(0, deleted.length());
        for (int i = 0; i < backspaces; i++) {
            WindActivity.enqueueText("\b");
        }
        WindActivity.enqueueText(inserted);
    }

    @Override
    public boolean setComposingText(CharSequence text, int newCursorPosition) {
        String value = text == null ? "" : text.toString();
        emitDiff(composing, value);
        composing = value;
        return true;
    }

    @Override
    public boolean finishComposingText() {
        composing = "";
        return true;
    }

    @Override
    public boolean commitText(CharSequence text, int newCursorPosition) {
        String value = text == null ? "" : text.toString();
        emitDiff(composing, value);
        composing = "";
        return true;
    }

    @Override
    public boolean deleteSurroundingText(int beforeLength, int afterLength) {
        for (int i = 0; i < beforeLength; i++) {
            WindActivity.enqueueText("\b");
        }
        for (int i = 0; i < afterLength; i++) {
            WindActivity.enqueueKey(KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.ACTION_DOWN);
            WindActivity.enqueueKey(KeyEvent.KEYCODE_FORWARD_DEL, KeyEvent.ACTION_UP);
        }
        return true;
    }

    @Override
    public boolean sendKeyEvent(KeyEvent event) {
        WindActivity.enqueueKey(event.getKeyCode(), event.getAction());
        return true;
    }
}
