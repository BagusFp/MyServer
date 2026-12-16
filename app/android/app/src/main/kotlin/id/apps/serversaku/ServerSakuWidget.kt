package id.apps.serversaku

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

private const val PREFS = "serversaku_widget"

private data class WidgetData(
    val name: String,
    val host: String,
    val online: Boolean,
    val cpu: Int,
    val mem: Int,
    val disk: Int,
    val uptime: String,
    val updated: String,
    val updatedEpoch: Long,
    val nextBackup: Long,
) {
    val stale: Boolean
        get() = updatedEpoch > 0L &&
            System.currentTimeMillis() - updatedEpoch > 5 * 60 * 1000L

    val onlineText: String
        get() = when {
            stale -> "● Data lama"
            online -> "● Online"
            else -> "● Offline"
        }

    val onlineColor: Int
        get() = when {
            stale -> 0xFF8A6100.toInt()
            online -> 0xFF1E7A36.toInt()
            else -> 0xFFA32C2C.toInt()
        }

    fun statusBackground(): Int = when {
        stale -> R.drawable.widget_card_yellow
        online -> R.drawable.widget_card_green
        else -> R.drawable.widget_card_red
    }

    companion object {
        fun load(context: Context): WidgetData {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            return WidgetData(
                name = p.getString("name", "MyServer") ?: "MyServer",
                host = p.getString("host", "—") ?: "—",
                online = p.getBoolean("online", false),
                cpu = p.getInt("cpu", 0),
                mem = p.getInt("mem", 0),
                disk = p.getInt("disk", 0),
                uptime = p.getString("uptime", "—") ?: "—",
                updated = p.getString("updatedAt", "") ?: "",
                updatedEpoch = p.getLong("updatedEpoch", 0L),
                nextBackup = p.getLong("nextBackup", 0L),
            )
        }
    }
}

private fun navigate(context: Context, requestCode: Int, target: String): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        putExtra("widget_target", target)
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
    }
    return PendingIntent.getActivity(
        context,
        requestCode,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

private fun refreshAll(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    for (provider in arrayOf(
        ServerSakuWidget::class.java,
        ServerSakuQuickWidget::class.java,
        ServerSakuMoodWidget::class.java,
    )) {
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        for (id in ids) {
            when (provider) {
                ServerSakuWidget::class.java -> ServerSakuWidget.render(context, manager, id)
                ServerSakuQuickWidget::class.java -> ServerSakuQuickWidget.render(context, manager, id)
                ServerSakuMoodWidget::class.java -> ServerSakuMoodWidget.render(context, manager, id)
            }
        }
    }
}

/** Widget status utama: kucing + kartu CPU/RAM/disk berwarna + backup. */
class ServerSakuWidget : AppWidgetProvider() {
    companion object {
        fun update(context: Context, data: Map<String, Any?>) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().apply {
                putString("name", data["name"] as? String ?: "MyServer")
                putString("host", data["host"] as? String ?: "—")
                putBoolean("online", data["online"] as? Boolean ?: false)
                putInt("cpu", (data["cpu"] as? Number)?.toInt() ?: 0)
                putInt("mem", (data["mem"] as? Number)?.toInt() ?: 0)
                putInt("disk", (data["disk"] as? Number)?.toInt() ?: 0)
                putString("uptime", data["uptime"] as? String ?: "—")
                putString("updatedAt", data["updatedAt"] as? String ?: "")
                putLong(
                    "updatedEpoch",
                    (data["updatedAtEpoch"] as? Number)?.toLong()
                        ?: System.currentTimeMillis(),
                )
                putLong("nextBackup", (data["nextBackup"] as? Number)?.toLong() ?: 0L)
            }.apply()
            refreshAll(context)
            ServerSakuTileService.refresh(context)
        }

        fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val d = WidgetData.load(context)
            val views = RemoteViews(context.packageName, R.layout.serversaku_widget)
            views.setTextViewText(R.id.widget_name, d.name)
            views.setTextViewText(R.id.widget_host, d.host)
            views.setTextViewText(R.id.widget_status, d.onlineText)
            views.setTextColor(R.id.widget_status, d.onlineColor)
            views.setInt(R.id.widget_status, "setBackgroundResource", d.statusBackground())
            views.setTextViewText(R.id.widget_cpu, "${d.cpu}%")
            views.setTextViewText(R.id.widget_mem, "${d.mem}%")
            views.setTextViewText(R.id.widget_disk, "${d.disk}%")
            views.setTextViewText(
                R.id.widget_updated,
                when {
                    d.updated.isEmpty() -> "Belum ada data • ${d.uptime}"
                    d.stale -> "Data lama • ${d.updated}"
                    else -> "Diperbarui ${d.updated}"
                },
            )
            val remaining = d.nextBackup - System.currentTimeMillis()
            if (remaining > 0L) {
                val minutes = (remaining / 60_000L).toInt()
                val hours = minutes / 60
                views.setTextViewText(
                    R.id.widget_backup,
                    if (hours > 0) "Backup ${hours}j ${minutes % 60}m"
                    else "Backup ${minutes}m",
                )
            } else {
                views.setTextViewText(R.id.widget_backup, "Backup 02:30")
            }
            views.setOnClickPendingIntent(R.id.widget_root, navigate(context, id, "home"))
            manager.updateAppWidget(id, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) render(context, appWidgetManager, id)
    }
}

/** Widget aksi cepat: empat pintasan ke halaman utama aplikasi. */
class ServerSakuQuickWidget : AppWidgetProvider() {
    companion object {
        fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val d = WidgetData.load(context)
            val views = RemoteViews(context.packageName, R.layout.serversaku_widget_quick)
            views.setTextViewText(R.id.quick_status, "${d.onlineText} • ${d.host}")
            views.setTextColor(R.id.quick_status, d.onlineColor)
            views.setOnClickPendingIntent(R.id.quick_root, navigate(context, id, "home"))
            views.setOnClickPendingIntent(R.id.quick_server, navigate(context, id + 100, "home"))
            views.setOnClickPendingIntent(R.id.quick_ai, navigate(context, id + 200, "ai"))
            views.setOnClickPendingIntent(R.id.quick_files, navigate(context, id + 300, "files"))
            views.setOnClickPendingIntent(
                R.id.quick_terminal,
                navigate(context, id + 400, "terminal"),
            )
            manager.updateAppWidget(id, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) render(context, appWidgetManager, id)
    }
}

/** Widget kecil "teman kucing": gambar berganti mengikuti status server. */
class ServerSakuMoodWidget : AppWidgetProvider() {
    companion object {
        fun render(context: Context, manager: AppWidgetManager, id: Int) {
            val d = WidgetData.load(context)
            val views = RemoteViews(context.packageName, R.layout.serversaku_widget_mood)
            val cat = when {
                d.stale -> R.drawable.widget_cat_mood
                d.online -> R.drawable.widget_cat_status
                else -> R.drawable.widget_cat_quick
            }
            views.setImageViewResource(R.id.mood_cat, cat)
            views.setTextViewText(R.id.mood_name, d.name)
            views.setTextViewText(
                R.id.mood_status,
                if (d.onlineText == "● Data lama") "● Data lama" else d.onlineText,
            )
            views.setTextColor(R.id.mood_status, d.onlineColor)
            views.setInt(R.id.mood_status, "setBackgroundResource", d.statusBackground())
            views.setOnClickPendingIntent(R.id.mood_root, navigate(context, id, "home"))
            manager.updateAppWidget(id, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) render(context, appWidgetManager, id)
    }
}
