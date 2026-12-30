package dev.shuttr.shuttr

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import androidx.annotation.OptIn
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import java.util.Calendar
import java.util.Locale

/// The camcorder's on-screen display burnt into the picture: date and time
/// ticking along with the recording, REC and a tape counter. Drawn dot by dot
/// like the character chips of the time, with a black edge round every dot, on
/// a full-frame transparent bitmap that is redrawn only when the text changes,
/// so it costs almost nothing per frame.
///
/// [onTape]: what the camera wrote into the picture before it reached the
/// tape (it goes through the look like everything else), or what the player
/// draws over the top of it afterwards, still crisp.
@OptIn(UnstableApi::class)
class OsdOverlay(
    private val osdStyle: String,
    private val startMillis: Long,
    private val yearOverride: Int?,
    private val onTape: Boolean,
) : BitmapOverlay() {
    private var frameSize = Size(640, 480)
    private var lastKey: Long? = null
    private var lastBitmap: Bitmap? = null

    override fun configure(videoSize: Size) {
        super.configure(videoSize)
        frameSize = videoSize
    }

    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        val elapsedMs = presentationTimeUs / 1000
        // MiniDV counts frames; the rest only seconds.
        val key = if (osdStyle == "minidv") elapsedMs / 33 else elapsedMs / 500
        val cached = lastBitmap
        if (key == lastKey && cached != null) return cached

        val bitmap = Bitmap.createBitmap(frameSize.width, frameSize.height, Bitmap.Config.ARGB_8888)
        draw(Canvas(bitmap), elapsedMs, blinkOn = elapsedMs / 500 % 2 == 0L)
        lastKey = key
        lastBitmap = bitmap
        return bitmap
    }

    private fun draw(canvas: Canvas, elapsedMs: Long, blinkOn: Boolean) {
        val w = frameSize.width
        val h = frameSize.height
        // Sized off the short side, so an upright clip gets the same OSD as
        // a landscape one rather than giant text. Whole pixels only: these
        // letters are made of dots.
        val dot = maxOf(1, Math.round(minOf(w, h) / 190f))
        val margin = Math.round(minOf(w, h) * 0.075f)
        val line = dot * 10
        val white = if (osdStyle == "nightVision") Color.rgb(200, 255, 200) else Color.rgb(244, 244, 240)
        val red = Color.rgb(235, 40, 40)

        val cal = Calendar.getInstance().apply {
            timeInMillis = startMillis + elapsedMs
            if (yearOverride != null) set(Calendar.YEAR, yearOverride)
        }
        val month = MONTHS[cal.get(Calendar.MONTH)]
        val day = cal.get(Calendar.DAY_OF_MONTH)
        val year = cal.get(Calendar.YEAR)
        val hour24 = cal.get(Calendar.HOUR_OF_DAY)
        val hour12 = if (hour24 % 12 == 0) 12 else hour24 % 12
        val ampm = if (hour24 < 12) "AM" else "PM"
        val min = cal.get(Calendar.MINUTE)
        val sec = cal.get(Calendar.SECOND)
        val totalSec = elapsedMs / 1000
        val counter = String.format(Locale.US, "%d:%02d:%02d", totalSec / 3600, (totalSec / 60) % 60, totalSec % 60)

        fun left(text: String, y: Int, color: Int = white) = write(canvas, text, margin, y, dot, color)
        fun right(text: String, y: Int, color: Int = white) =
            write(canvas, text, w - margin - (text.length * 6 - 1) * dot, y, dot, color)

        val top = margin
        val bottom = h - margin - 7 * dot
        when (osdStyle) {
            "vhs" ->
                if (onTape) {
                    left(String.format(Locale.US, "%s %2d:%02d", ampm, hour12, min), bottom - line)
                    left(String.format(Locale.US, "%s.%2d %d", month, day, year), bottom)
                } else if (elapsedMs < 4000) {
                    left("PLAY >", top)
                    right("SP", top)
                }
            "camcorder" -> if (!onTape) {
                if (blinkOn) left("*", top, red)
                left("  REC", top)
                right(counter, top)
                right(String.format(Locale.US, "%s %2d %d", month, day, year), bottom - line)
                right(String.format(Locale.US, "%2d:%02d:%02d %s", hour12, min, sec, ampm), bottom)
            }
            "minidv" -> if (!onTape) {
                left("REC", top, red)
                if (blinkOn) left("    *", top, red)
                val frames = (elapsedMs % 1000) * 30 / 1000
                right(String.format(Locale.US, "SP %s:%02d", counter, frames), top)
                right(String.format(Locale.US, "%2d:%02d:%02d", hour24, min, sec), bottom - line)
                right(String.format(Locale.US, "%d.%s.%d", day, month, year), bottom)
            }
            "nightVision" -> if (!onTape) {
                left("NIGHT", top)
                if (blinkOn) right("* REC", top, red)
                right(counter, bottom)
            }
        }
    }

    /// [text] with its top left corner at [x], [y], each letter 5 x 7 dots.
    private fun write(canvas: Canvas, text: String, x: Int, y: Int, dot: Int, color: Int) {
        val edge = maxOf(1, dot / 2)
        val paint = Paint()
        for (pass in 0..1) {
            paint.color = if (pass == 0) Color.argb(200, 0, 0, 0) else color
            val grow = if (pass == 0) edge else 0
            text.forEachIndexed { i, c ->
                val dots = FONT[c] ?: return@forEachIndexed
                for (n in 0 until 35) {
                    if (dots[n] != '1') continue
                    val left = x + (i * 6 + n % 5) * dot
                    val top = y + (n / 5) * dot
                    canvas.drawRect(
                        (left - grow).toFloat(),
                        (top - grow).toFloat(),
                        (left + dot + grow).toFloat(),
                        (top + dot + grow).toFloat(),
                        paint,
                    )
                }
            }
        }
    }

    companion object {
        private val MONTHS = arrayOf("JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC")

        /// Row by row from the top left. '>' is the play mark, '*' the REC dot.
        private val FONT = mapOf(
            '0' to "01110100011001110101110011000101110",
            '1' to "00100011000010000100001000010001110",
            '2' to "01110100010000100010001000100011111",
            '3' to "11111000100010000010000011000101110",
            '4' to "00010001100101010010111110001000010",
            '5' to "11111100001111000001000011000101110",
            '6' to "00110010001000011110100011000101110",
            '7' to "11111000010001000100010000100001000",
            '8' to "01110100011000101110100011000101110",
            '9' to "01110100011000101111000010001001100",
            'A' to "01110100011000111111100011000110001",
            'B' to "11110100011000111110100011000111110",
            'C' to "01110100011000010000100001000101110",
            'D' to "11100100101000110001100011001011100",
            'E' to "11111100001000011110100001000011111",
            'F' to "11111100001000011110100001000010000",
            'G' to "01110100011000010111100011000101111",
            'H' to "10001100011000111111100011000110001",
            'I' to "01110001000010000100001000010001110",
            'J' to "00111000100001000010000101001001100",
            'K' to "10001100101010011000101001001010001",
            'L' to "10000100001000010000100001000011111",
            'M' to "10001110111010110101100011000110001",
            'N' to "10001100011100110101100111000110001",
            'O' to "01110100011000110001100011000101110",
            'P' to "11110100011000111110100001000010000",
            'Q' to "01110100011000110001101011001001101",
            'R' to "11110100011000111110101001001010001",
            'S' to "01111100001000001110000010000111110",
            'T' to "11111001000010000100001000010000100",
            'U' to "10001100011000110001100011000101110",
            'V' to "10001100011000110001100010101000100",
            'W' to "10001100011000110101101011010101010",
            'X' to "10001100010101000100010101000110001",
            'Y' to "10001100011000101010001000010000100",
            'Z' to "11111000010001000100010001000011111",
            ':' to "00000011000110000000011000110000000",
            '.' to "00000000000000000000000000110001100",
            '\'' to "01100001000100000000000000000000000",
            '>' to "10000110001110011110111001100010000",
            '*' to "00000011101111111111111110111000000",
        )
    }
}
