package com.jaiswal.jarx

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.util.Calendar

// The birthday wish (owner, 14 Dec 2026): at 00:00 on the person's birthday
// the phone itself shows "Happy birthday" (no server, no internet). Dart sets
// the day, month and words (birthday.dart); they are kept here so the alarm
// survives restarts, a reboot and an app update, and each wish books the next
// year's. 29 Feb is wished on 28 Feb in other years.
object BirthdayAlarm {
    private const val PREFS = "jarx_birthday"
    private const val CHANNEL = "jarx_birthday"
    private const val ACCENT = 0xFFFE385E.toInt()
    private const val NOTE_ID = 6401
    const val ACTION = "com.jaiswal.jarx.BIRTHDAY"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** [month] 1-12, [day] 1-31; month 0 = no birthday (cancel). */
    fun set(ctx: Context, month: Int, day: Int, title: String, text: String) {
        prefs(ctx).edit().putInt("month", month).putInt("day", day)
            .putString("title", title).putString("text", text).apply()
        book(ctx)
    }

    /** The next 00:00 of that birthday after [now] (ms). */
    fun next(month: Int, day: Int, now: Long): Long {
        val c = Calendar.getInstance()
        c.timeInMillis = now
        var year = c.get(Calendar.YEAR)
        while (true) {
            val at = Calendar.getInstance()
            at.clear()
            val leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            val d = if (month == 2 && day == 29 && !leap) 28 else day
            at.set(year, month - 1, d, 0, 0, 0)
            if (at.timeInMillis > now) return at.timeInMillis
            year++
        }
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, NOTE_ID, Intent(ctx, BirthdayReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** Books (or cancels) the alarm from what is saved. */
    fun book(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val p = prefs(ctx)
        val month = p.getInt("month", 0)
        val day = p.getInt("day", 0)
        am.cancel(pending(ctx))
        if (month !in 1..12 || day !in 1..31) return
        val at = next(month, day, System.currentTimeMillis())
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || am.canScheduleExactAlarms()
        try {
            if (exact) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx))
            else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx))
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx))
        }
    }

    /** Whether [now] is the birthday (the receiver is exported for the
     *  reboot broadcast, so a stray intent on another day shows nothing). */
    fun isToday(ctx: Context, now: Long = System.currentTimeMillis()): Boolean {
        val p = prefs(ctx)
        val month = p.getInt("month", 0)
        val day = p.getInt("day", 0)
        if (month !in 1..12) return false
        // The day's 00:00 is the "next" birthday as seen from one ms before it.
        val c = Calendar.getInstance()
        c.timeInMillis = now
        c.set(Calendar.HOUR_OF_DAY, 0); c.set(Calendar.MINUTE, 0)
        c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0)
        return next(month, day, c.timeInMillis - 1) == c.timeInMillis
    }

    /** Developer page: the real wish in [seconds], whatever the date. */
    fun test(ctx: Context, seconds: Int) {
        prefs(ctx).edit().putBoolean("test", true).apply()
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = System.currentTimeMillis() + seconds * 1000L
        try {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx))
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(ctx))
        }
    }

    fun show(ctx: Context) {
        val p = prefs(ctx)
        val test = p.getBoolean("test", false)
        if (test) p.edit().putBoolean("test", false).apply()
        if (!test && !isToday(ctx)) return
        val title = p.getString("title", null) ?: return
        val text = p.getString("text", "") ?: ""
        val m = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && m.getNotificationChannel(CHANNEL) == null) {
            m.createNotificationChannel(
                NotificationChannel(CHANNEL, "Birthday wish", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "JARX wishes you on your birthday"
                })
        }
        val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            ?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val tap = open?.let {
            PendingIntent.getActivity(ctx, NOTE_ID, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            Notification.Builder(ctx, CHANNEL)
        else
            @Suppress("DEPRECATION") Notification.Builder(ctx)
        b.setSmallIcon(R.drawable.ic_stat_jarx)
            .setColor(ACCENT)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
        if (tap != null) b.setContentIntent(tap)
        try {
            m.notify(NOTE_ID, b.build())
        } catch (_: SecurityException) { /* notifications not allowed */ }
    }
}

/** The alarm itself, and re-booking after a reboot, an update or a clock change. */
class BirthdayReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action == BirthdayAlarm.ACTION) BirthdayAlarm.show(ctx)
        BirthdayAlarm.book(ctx)
    }
}
