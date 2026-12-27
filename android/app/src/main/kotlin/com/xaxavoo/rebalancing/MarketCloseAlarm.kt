package com.xaxavoo.rebalancing

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import androidx.lifecycle.Observer
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequest
import androidx.work.Operation
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import dev.fluttercommunity.workmanager.BackgroundWorker
import dev.fluttercommunity.workmanager.buildTaskInputData

/**
 * 장 마감 알림을 **절전 모드에서도** 깨우는 안드로이드 알람 (2026-12-27).
 *
 * 깨우기는 작업 관리 부품(WorkManager)이 맡는다. 그런데 절전 모드에서는 안드로이드가 닫힌 앱의
 * 보통 작업을 모두 세워 둔다. 화면을 켜도 안 풀리고, 절전 모드를 끄거나 앱을 열어야 돈다
 * (에뮬레이터 API 36에서 확인). 그때도 도는 것은 「대기 중에도 허용」 알람(`setAndAllowWhileIdle`,
 * 권한이 필요 없다)과 급한 작업뿐이다. 그래서 깨우기와 같은 때에 알람을 하나 더 걸어 두고, 알람이
 * 울리면 깨우기를 **급한 작업으로** 돌린다. 깊이 잠든 폰(Doze)에서도 같은 까닭으로 제때 온다.
 *
 * **언제 울릴지는 다트가 정한다.** `BackgroundCheck`가 시장마다 `mc_alarm_kr` = 「시각(ms)|장 날짜」를
 * 저장소에 적으면 여기서 보고 알람을 맞추고, 지우면 알람도 지운다. MainActivity의 통로를 쓰지 않는
 * 까닭: 다음 장을 잡는 다트는 앱이 닫힌 채 뒤에서 돌 때가 많고, 그때는 그 통로가 없다. 값이
 * 저장소에 남으므로 폰을 껐다 켠 뒤에도 같은 값으로 다시 건다(안드로이드는 재부팅하면 알람을 지운다).
 *
 * 다트와 맞춰야 하는 이름(파일 · 열쇠 · 시장 · 할 일)은 `test/market_close_alarm_test.dart`가 지킨다.
 */
internal object MarketCloseAlarm {
    private const val TAG = "MarketCloseAlarm"

    const val ACTION = "com.xaxavoo.rebalancing.MARKET_CLOSE_ALARM"
    const val EXTRA_MARKET = "market"
    const val EXTRA_SESSION = "session"

    /** 다트 `shared_preferences`가 쓰는 파일과 열쇠 앞머리(`flutter.`). */
    private const val PREFS = "FlutterSharedPreferences"
    private const val KEY = "flutter.mc_alarm_"

    /** 다트 `Market`의 이름. */
    private val MARKETS = listOf("kr", "us")

    /** 다트 `BackgroundCheck.wakeTask`. */
    private const val WAKE_TASK = "market_close"

    /** 이미 지난 시각이면(폰이 꺼져 있었다) 이만큼 뒤에 울린다. */
    private const val LATE_MS = 60_000L

    private const val DAY_MS = 24 * 60 * 60_000L

    private lateinit var app: Context

    /**
     * 저장소는 듣는 쪽을 **약하게** 붙잡는다 — 여기 두지 않으면 곧 사라져 알람이 다트를 안 따라간다.
     * R8이 이 자리를 지우지 못하게 `proguard-rules.pro`에도 적어 뒀다.
     */
    private val listener = SharedPreferences.OnSharedPreferenceChangeListener { prefs, key ->
        // key가 null이면 저장소를 통째로 비운 것이다
        MARKETS.filter { key == null || key == KEY + it }.forEach { follow(prefs, it) }
    }

    /** 앱 프로세스가 뜰 때 한 번 — 적힌 값대로 알람을 걸고, 값이 바뀌면 따라간다. */
    fun watch(context: Context) {
        app = context
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.registerOnSharedPreferenceChangeListener(listener)
        // 저장소를 다 읽을 때까지 기다리게 되므로 화면을 그리는 줄에서 하지 않는다
        Thread { MARKETS.forEach { follow(prefs, it) } }.start()
    }

    /**
     * 알람이 울렸다 — 깨우기를 급한 작업으로 돌린다. 무엇을 알릴지, 이미 알렸는지는 다트가 다시 본다.
     *
     * 하루 뒤로 먼저 걸어 둔다. 다트가 다음 장을 적으면 바로 그 시각으로 바뀌고, 다트가 끝까지 못
     * 돌았으면 내일 다시 울린다 — 사슬이 끊기지 않는다. [done]은 작업을 맡긴 뒤에 불린다.
     */
    fun fire(market: String, session: String, done: () -> Unit) {
        set(market, session, System.currentTimeMillis() + DAY_MS)
        val name = "mc_${market}_${session}_alarm"
        val request = OneTimeWorkRequest.Builder(BackgroundWorker::class.java)
            .setInputData(
                buildTaskInputData(
                    WAKE_TASK,
                    mapOf("market" to market, "session" to session, "alarm" to true),
                    uniqueName = name,
                ),
            )
            // 스위치를 끄면 다트가 이 꼬리표로 한꺼번에 거둔다
            .addTag("mc_$market")
            .apply {
                // 안드로이드 11 이하는 급한 작업에 알림 줄이 따로 필요하다(플러그인이 안 만든다).
                // 보통 작업으로 둔다 — 알람이 울린 직후 10초쯤은 절전 모드에서도 돈다
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                }
            }
            .build()
        val state = WorkManager.getInstance(app)
            .enqueueUniqueWork(name, ExistingWorkPolicy.KEEP, request)
            .state
        state.observeForever(object : Observer<Operation.State> {
            override fun onChanged(value: Operation.State) {
                if (value is Operation.State.IN_PROGRESS) return
                state.removeObserver(this)
                done()
            }
        })
    }

    /** 다트가 적은 값대로 [market]의 알람을 맞춘다. 값이 없으면 지운다. */
    private fun follow(prefs: SharedPreferences, market: String) {
        try {
            val value = prefs.getString(KEY + market, null)
            val at = value?.substringBefore('|')?.toLongOrNull()
            if (at == null) {
                alarms().cancel(pending(market, ""))
            } else {
                val soon = System.currentTimeMillis() + LATE_MS
                set(market, value.substringAfter('|', ""), maxOf(at, soon))
            }
        } catch (e: Exception) {
            Log.w(TAG, "skipped $market", e)
        }
    }

    private fun set(market: String, session: String, at: Long) =
        alarms().setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(market, session))

    private fun alarms() = app.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    /** 시장마다 하나 — 다시 걸면 앞의 것을 갈아 끼운다. */
    private fun pending(market: String, session: String): PendingIntent =
        PendingIntent.getBroadcast(
            app,
            MARKETS.indexOf(market),
            Intent(app, MarketCloseAlarmReceiver::class.java)
                .setAction(ACTION)
                .putExtra(EXTRA_MARKET, market)
                .putExtra(EXTRA_SESSION, session),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}

/**
 * 알람이 울리면 [MarketCloseAlarm.fire]를 부른다.
 *
 * 폰을 켰을 때 · 앱을 업데이트했을 때의 신호도 받지만 할 일은 없다 — 신호를 받느라 프로세스가 뜨는
 * 것만으로 [RebalancingApplication]이 알람을 다시 건다.
 */
class MarketCloseAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != MarketCloseAlarm.ACTION) return
        val market = intent.getStringExtra(MarketCloseAlarm.EXTRA_MARKET) ?: return
        val session = intent.getStringExtra(MarketCloseAlarm.EXTRA_SESSION) ?: return
        val waiting = goAsync() // 작업을 맡길 때까지 프로세스를 붙잡아 둔다
        try {
            MarketCloseAlarm.fire(market, session) { waiting.finish() }
        } catch (e: Exception) {
            Log.w("MarketCloseAlarm", "fire failed", e)
            waiting.finish()
        }
    }
}
