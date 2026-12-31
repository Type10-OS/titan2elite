package org.t2e.keyboard;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Never called; Android reads the layouts from this receiver's meta-data. */
public class KeyboardLayouts extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {}
}
