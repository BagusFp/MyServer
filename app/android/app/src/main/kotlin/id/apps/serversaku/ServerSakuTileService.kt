package id.apps.serversaku

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import androidx.annotation.RequiresApi

/**
 * Tile Quick Settings: menampilkan status server terakhir dan membuka
 * hub alat server sekali ketuk. Data dibaca dari SharedPreferences yang
 * sama dengan widget, jadi tidak butuh koneksi tambahan.
 */
@RequiresApi(Build.VERSION_CODES.N)
class ServerSakuTileService : TileService() {
    companion object {
        private const val PREFS = "serversaku_widget"
        private const val KEY_ADDED = "tile_added"

        fun component(context: Context) =
            ComponentName(context, ServerSakuTileService::class.java)

        /** Minta sistem memperbarui tile tanpa membuka panel. */
        fun refresh(context: Context) {
            try {
                requestListeningState(context, component(context))
            } catch (_: Exception) {
            }
        }

        fun isAdded(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getBoolean(KEY_ADDED, false)
    }

    private fun prefs() = getSharedPreferences(PREFS, MODE_PRIVATE)

    private fun render() {
        val tile = qsTile ?: return
        val p = prefs()
        val online = p.getBoolean("online", false)
        val cpu = p.getInt("cpu", 0)
        val mem = p.getInt("mem", 0)
        val disk = p.getInt("disk", 0)
        val host = p.getString("host", "—") ?: "—"
        val updatedEpoch = p.getLong("updatedEpoch", 0L)
        val stale = updatedEpoch > 0L &&
            System.currentTimeMillis() - updatedEpoch > 5 * 60 * 1000L

        tile.label = "MyServer"
        tile.state = when {
            stale -> Tile.STATE_INACTIVE
            online -> Tile.STATE_ACTIVE
            else -> Tile.STATE_INACTIVE
        }
        tile.subtitle = when {
            updatedEpoch == 0L -> host
            stale -> "$host • data lama"
            online -> "$host • CPU $cpu% • RAM $mem%"
            else -> "$host • offline"
        }
        tile.contentDescription = when {
            online -> "Server online. CPU $cpu persen, memori $mem persen, disk $disk persen."
            else -> "Server belum terhubung."
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.icon = Icon.createWithResource(this, R.mipmap.launcher_icon)
        }
        tile.updateTile()
    }

    override fun onTileAdded() {
        super.onTileAdded()
        prefs().edit().putBoolean(KEY_ADDED, true).apply()
        render()
    }

    override fun onTileRemoved() {
        super.onTileRemoved()
        prefs().edit().putBoolean(KEY_ADDED, false).apply()
    }

    override fun onStartListening() {
        super.onStartListening()
        render()
    }

    override fun onClick() {
        super.onClick()
        val action = Intent(this, MainActivity::class.java).apply {
            putExtra("widget_target", "ops")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        if (isLocked) {
            unlockAndRun { startActivityAndCollapseCompat(action) }
        } else {
            startActivityAndCollapseCompat(action)
        }
    }

    @Suppress("DEPRECATION")
    private fun startActivityAndCollapseCompat(intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(
                PendingIntent.getActivity(
                    this,
                    9002,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
        } else {
            startActivityAndCollapse(intent)
        }
    }
}
