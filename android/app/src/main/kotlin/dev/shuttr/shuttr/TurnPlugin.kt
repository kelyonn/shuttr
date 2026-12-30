package dev.shuttr.shuttr

import android.app.Activity
import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.view.OrientationEventListener
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs

/// How far the phone is turned that the screen has not followed, in quarter
/// turns counter-clockwise. 0 almost always; 1 or -1 when auto-rotate is off
/// (or the screen is locked upright) and the phone is held sideways. The
/// camera uses it to save that photo the right way up and to turn the labels.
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
    private var sent: Int? = null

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

    /// Reports after a beat: with auto-rotate on, the screen follows the phone
    /// a moment later, and until it has there is nothing to report.
    private fun settle() {
        main.removeCallbacks(report)
        main.postDelayed(report, 450)
    }

    private val report = object : Runnable {
        override fun run() {
            val left = (held - shown() + 4) % 4
            val turn = if (left == 3) -1 else left
            if (turn != sent) {
                sent = turn
                sink?.success(turn)
            }
            // A slow phone can turn its screen long after the sensor says so,
            // and not every phone says when it has. Look again until they agree.
            if (turn != 0) main.postDelayed(this, 600)
        }
    }

    /// How the app's own window is turned. The application's idea of the
    /// display can stay one turn behind; the activity's does not.
    @Suppress("DEPRECATION")
    private fun shown(): Int = activity?.windowManager?.defaultDisplay?.rotation ?: held

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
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

    private fun stop() {
        main.removeCallbacks(report)
        displays.unregisterDisplayListener(this)
        listener?.disable()
        listener = null
        sink = null
        sent = null
    }
}
