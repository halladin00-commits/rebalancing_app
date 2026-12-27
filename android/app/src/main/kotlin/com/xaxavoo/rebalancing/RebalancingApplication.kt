package com.xaxavoo.rebalancing

import android.app.Application
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.util.Log
import java.io.File

/**
 * 앱 프로세스가 뜰 때 가장 먼저 도는 곳.
 *
 * - [WorkDbHygiene]: 작업 관리 부품(WorkManager)이 켜지기 **전에** 돌아야 해서 [onCreate]가
 *   아니라 [attachBaseContext]에 둔다. 부품은 ContentProvider 단계에서 켜지는데, 그 단계는
 *   [attachBaseContext] 다음이고 [onCreate]보다 앞이다.
 * - [MarketCloseAlarm]: 절전 모드에서도 울리는 알람을 다트가 적어 둔 시각대로 다시 건다. 폰을
 *   껐다 켜면 안드로이드가 알람을 지우므로 프로세스가 뜰 때마다 한다.
 */
class RebalancingApplication : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        WorkDbHygiene.run(base)
    }

    override fun onCreate() {
        super.onCreate()
        MarketCloseAlarm.watch(this)
    }
}

/**
 * 장 마감 알림 작업이 **시작하자마자 부품에게 취소되는 일**을 막는다 (2026-12-12 사용자 폰).
 *
 * WorkManager(2.11.2 — 최신 2.12.0도 같은 코드)는 프로세스가 뜰 때마다 자기 기록과 안드로이드
 * 예약표를 맞춰 본다(`ForceStopRunnable`). 아래 둘 중 하나가 보이면 예약을 **전부 다시 건다.**
 * 그 프로세스를 띄운 작업도 같은 번호로 다시 걸리면서 실행 중이던 것이 취소되고, 기록에는
 * 「실행 중」으로 남아 앱을 열 때까지 아무도 돌리지 않는다 — 「앱을 열면 그제야 알림」.
 *
 * 1. **끝난 작업의 예약 번호 줄**(`SystemIdInfo`). 부품은 작업이 끝나면 이 줄을 지우는데,
 *    안드로이드가 예약을 먼저 지웠으면 빠뜨린다(`SystemJobScheduler.cancel`). 다음 시작 때
 *    「기록에는 있는데 예약표에 없다」로 읽고 전부 다시 건다(`reconcileJobs`). → 지운다.
 *    끝난 작업에는 예약 번호가 필요 없다 — 부품이 원래 지우려던 줄이다.
 * 2. **최근 앱에서 밀어 닫은 기록**(종료 사유 USER_REQUESTED). 부품은 이것을 강제 종료로 읽고
 *    예약을 전부 취소한 뒤 다시 건다(`isForceStopped`). 밀어 닫기는 예약을 지우지 않는다.
 *    → 읽은 것으로 표시한다. 진짜 강제 종료는 안드로이드가 예약을 지우므로 1번 맞춰 보기가
 *    남은 작업을 찾아 다시 건다. 강제 종료된 앱은 사용자가 열어야만 다시 뜨므로 그때 끊길
 *    작업도 없다.
 *
 * 부품의 내부 기록을 직접 만진다. 모양이 다르면(부품을 올렸다) 실패하고 아무것도 안 바꾼 채
 * 넘어간다 — 지금까지와 같아질 뿐이다. 부품 버전이 바뀌면 `test/work_db_hygiene_test.dart`가
 * 멈춰 세운다.
 */
internal object WorkDbHygiene {
    private const val TAG = "WorkDbHygiene"

    /** `WorkDatabasePathHelper` — 안드로이드 6+는 no_backup 폴더, 그 전에는 databases. */
    private const val DB_NAME = "androidx.work.workdb"

    /** 끝난 상태: SUCCEEDED 2 · FAILED 3 · CANCELLED 5 (`WorkTypeConverters`). */
    private const val DROP_FINISHED_IDS =
        "DELETE FROM SystemIdInfo WHERE work_spec_id IN " +
            "(SELECT id FROM WorkSpec WHERE state IN (2, 3, 5))"

    /** 이 시각 전의 종료 기록은 강제 종료로 보지 않는다 (`PreferenceUtils`). */
    private const val MARK_EXITS_SEEN =
        "INSERT OR REPLACE INTO Preference (`key`, long_value) VALUES ('last_force_stop_ms', ?)"

    fun run(context: Context) {
        val file = listOf(File(context.noBackupFilesDir, DB_NAME), context.getDatabasePath(DB_NAME))
            .firstOrNull { it.exists() } ?: return // 작업을 잡은 적이 없다
        try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                db.beginTransaction()
                try {
                    val dropped = db.compileStatement(DROP_FINISHED_IDS).use { it.executeUpdateDelete() }
                    // 종료 사유로 강제 종료를 가리는 건 안드로이드 11(API 30)부터다
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        db.execSQL(MARK_EXITS_SEEN, arrayOf<Any>(System.currentTimeMillis()))
                    }
                    db.setTransactionSuccessful()
                    Log.i(TAG, "dropped $dropped finished job ids")
                } finally {
                    db.endTransaction()
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "skipped", e)
        }
    }
}
