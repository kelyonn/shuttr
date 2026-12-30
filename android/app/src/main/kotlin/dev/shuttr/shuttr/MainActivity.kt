package dev.shuttr.shuttr

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(CodecPlugin())
        flutterEngine.plugins.add(VideoPlugin())
        flutterEngine.plugins.add(TurnPlugin())
    }
}
