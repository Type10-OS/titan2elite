package org.t2e.keyboard;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.graphics.Point;
import android.os.RemoteException;
import android.os.SystemProperties;
import android.os.UserHandle;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;
import android.util.Log;
import android.view.Display;
import android.view.IWindowManager;
import android.view.WindowManagerGlobal;

/**
 * Quick settings tile "Tall screen": a 9:16 picture at full height in the middle of the display,
 * as {@code wm size} sets it. A key can switch it too, see {@link Toggle}. {@link Restore} ends it
 * after a restart.
 */
public class TallScreenTile extends TileService {
    private static final String TAG = "T2eTallScreen";

    /** Tells the daemon where the picture is, see docs/settings.md of OpenPhysicalKeyboard. */
    private static final String WIDTH = "persist.opk.display.width";

    /** Called whenever the tile comes into view. */
    @Override
    public void onStartListening() {
        showState();
    }

    @Override
    public void onClick() {
        set(!isOn());
        showState();
    }

    private void showState() {
        Tile tile = getQsTile();
        tile.setState(isOn() ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.setSubtitle(getString(R.string.tall_screen_summary));
        tile.updateTile();
    }

    private static int width(Point display) {
        return display.y * 9 / 16;
    }

    private static boolean isOn() {
        try {
            IWindowManager windowManager = WindowManagerGlobal.getWindowManagerService();
            Point display = new Point();
            Point picture = new Point();
            windowManager.getInitialDisplaySize(Display.DEFAULT_DISPLAY, display);
            windowManager.getBaseDisplaySize(Display.DEFAULT_DISPLAY, picture);
            return picture.equals(width(display), display.y);
        } catch (RemoteException e) {
            throw e.rethrowFromSystemServer();
        }
    }

    private static void set(boolean on) {
        try {
            IWindowManager windowManager = WindowManagerGlobal.getWindowManagerService();
            if (on) {
                Point display = new Point();
                windowManager.getInitialDisplaySize(Display.DEFAULT_DISPLAY, display);
                windowManager.setForcedDisplaySize(
                        Display.DEFAULT_DISPLAY, width(display), display.y);
                SystemProperties.set(WIDTH, Integer.toString(width(display)));
            } else {
                windowManager.clearForcedDisplaySize(Display.DEFAULT_DISPLAY);
                SystemProperties.set(WIDTH, "");
            }
        } catch (RemoteException e) {
            throw e.rethrowFromSystemServer();
        }
    }

    /** The function of a key, offered by OpenPhysicalKeyboard, see overlay/keyboard. */
    public static class Toggle extends BroadcastReceiver {
        @Override
        public void onReceive(Context context, Intent intent) {
            set(!isOn());
        }
    }

    /** Restores the full display when the phone starts, before it is unlocked. */
    public static class Restore extends BroadcastReceiver {
        @Override
        public void onReceive(Context context, Intent intent) {
            // Other users and profiles also get this, whenever they start.
            if (Intent.ACTION_LOCKED_BOOT_COMPLETED.equals(intent.getAction())
                    && UserHandle.myUserId() == UserHandle.USER_SYSTEM
                    // The width alone stays after "wm size reset" and would narrow the swipes.
                    && (isOn() || !SystemProperties.get(WIDTH).isEmpty())) {
                Log.i(TAG, "Restoring the full display after a restart");
                set(false);
            }
        }
    }
}
