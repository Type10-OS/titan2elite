package org.t2e.keyboard;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;

/** Opens the settings page of the keyboard after a long press on the tile. */
public class TilePreferences extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        startActivity(new Intent("org.lineageos.settings.device.ADVANCED_KEYBOARD_SETTINGS"));
        finish();
    }
}
