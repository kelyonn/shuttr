package dev.shuttr.shuttr

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.OrientationEventListener
import android.view.WindowManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs

/// How the phone is held, in quarter turns counter-clockwise from upright,
/// sent the moment it changes, with which way up the app itself is drawn and
/// whether the phone's auto-rotate is on. The camera screen never turns; it
/// uses this to turn what is on it, and to save photos the right way up.
class TurnPlugin :
    FlutterPlugin,
    ActivityAware,
    EventChannel.StreamHandler,
    DisplayManager.DisplayListener {
    private lateinit var channel: EventChannel
    private lateinit var context: Context
    private lateinit var displays: DisplayManager
    private var activity: Activity? = null
    private val main = Handler(Looper.getMainLooper())
    private var listener: OrientationEventListener? = null
    private var sink: EventChannel.EventSink? = null

    /// The phone's own nearest quarter turn, counter-clockwise from upright.
    private var held = 0
    private var sent: List<Any>? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        displays = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        channel = EventChannel(binding.binaryMessenger, "shuttr/turn")
        channel.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stop()
        channel.setStreamHandler(null)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        listener = object : OrientationEventListener(context) {
            override fun onOrientationChanged(degrees: Int) {
                if (degrees == ORIENTATION_UNKNOWN) return // Lying flat.
                // `degrees` runs clockwise. Only move once well past the
                // diagonal, so it doesn't flicker when held at an angle.
                val current = (360 - held * 90) % 360
                val away = abs((degrees - current + 540) % 360 - 180)
                if (away > 55) {
                    held = (4 - ((degrees + 45) / 90) % 4) % 4
                    settle()
                }
            }
        }.also { if (it.canDetectOrientation()) it.enable() }
        displays.registerDisplayListener(this, main)
        settle()
    }

    override fun onCancel(arguments: Any?) = stop()

    override fun onDisplayChanged(displayId: Int) = settle()

    override fun onDisplayAdded(displayId: Int) = Unit

    override fun onDisplayRemoved(displayId: Int) = Unit

    /// Reports now, and a few times more: a slow phone can turn its screen
    /// long after the sensor says so, and not every phone says when it has.
    private fun settle() {
        main.removeCallbacks(report)
        looks = 5
        main.post(report)
    }

    /// How many more times to look after the last sign of a turn.
    private var looks = 0

    private val report = object : Runnable {
        override fun run() {
            val now = listOf(held, screen(), autoRotate())
            if (now != sent) {
                sent = now
                sink?.success(now)
            }
            if (--looks > 0) main.postDelayed(this, 400)
        }
    }

    private fun autoRotate(): Boolean =
        Settings.System.getInt(context.contentResolver, Settings.System.ACCELEROMETER_ROTATION, 0) == 1

    /// How the app's own window is turned. The application's idea of the
    /// display can stay one turn behind; the activity's does not.
    @Suppress("DEPRECATION")
    private fun shown(): Int = activity?.windowManager?.defaultDisplay?.rotation ?: held

    /// Which way up the app is drawn, as the index of Flutter's
    /// DeviceOrientation: portrait up, landscape left, portrait down,
    /// landscape right.
    private fun screen(): Int {
        val sideways = activity?.resources?.configuration?.orientation ==
            Configuration.ORIENTATION_LANDSCAPE
        val far = shown() >= 2
        return if (sideways) (if (far) 3 else 1) else (if (far) 2 else 0)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        softTurn(binding.activity)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    /// When the screen does turn (every page but the camera), one layout fades
    /// into the other instead of a frozen picture of the old one swinging
    /// round.
    private fun softTurn(activity: Activity) {
        activity.window.attributes = activity.window.attributes.apply {
            rotationAnimation = WindowManager.LayoutParams.ROTATION_ANIMATION_CROSSFADE
        }
    }

    private fun stop() {
        main.removeCallbacks(report)
        displays.unregisterDisplayListener(this)
        listener?.disable()
        listener = null
        sink = null
        sent = null
    }
}
