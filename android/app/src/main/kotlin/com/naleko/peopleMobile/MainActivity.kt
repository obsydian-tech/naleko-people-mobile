package com.naleko.peopleMobile

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

// A fragment activity is what the face or fingerprint prompt needs (NH-523).
class MainActivity : FlutterFragmentActivity() {
    // The recent apps list keeps no picture of the app, which may be showing a
    // document (NH-524). Before Android 13 the only way also stops screenshots.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        } else {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
