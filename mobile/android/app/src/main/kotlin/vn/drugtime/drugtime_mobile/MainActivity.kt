package vn.drugtime.drugtime_mobile

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth cần FragmentActivity để hiện BiometricPrompt.
class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val KEYGUARD_CHANNEL = "vn.drugtime.drugtime_mobile/keyguard"
        private const val REMINDER_ENTRYPOINT = "reminderMain"

        // Thông báo nhắc liều của flutter_local_notifications: action SELECT_NOTIFICATION,
        // payload JSON có "scheduled_at" (thông báo người thân/lời nhắc gửi tới thì không).
        fun reminderScheduledAt(intent: Intent?): String? {
            if (intent == null || intent.action != "SELECT_NOTIFICATION") return null
            if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
            val payload = intent.getStringExtra("payload") ?: return null
            return try {
                org.json.JSONObject(payload).optString("scheduled_at").ifEmpty { null }
            } catch (_: org.json.JSONException) {
                null
            }
        }
    }

    // Khởi động lạnh từ thông báo nhắc: chạy engine chỉ dựng màn nhắc, không nạp cả app.
    private val reminderAt: String? by lazy { reminderScheduledAt(intent) }
    private val reminderOnly: Boolean get() = reminderAt != null

    override fun getDartEntrypointFunctionName(): String =
        if (reminderOnly) REMINDER_ENTRYPOINT else super.getDartEntrypointFunctionName()

    override fun onNewIntent(intent: Intent) {
        // Engine màn nhắc chỉ giữ một nhóm liều và không có app: intent mới (launcher, thông báo
        // khác, nhắc giờ khác) dựng lại activity để chọn đúng entrypoint.
        if (reminderOnly) {
            // Cùng cữ (thông báo lặp, chạm thông báo đang hiện): giữ màn đang mở.
            if (reminderScheduledAt(intent) == reminderAt) return
            finish()
            startActivity(intent)
            return
        }
        super.onNewIntent(intent)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Chỉ màn nhắc liều (mở từ thông báo) được hiện trên màn khóa; mở app thường phải qua keyguard.
        if (!reminderOnly) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
    }

    private var reminderSound: ReminderSoundChannel? = null

    // "Khóa ứng dụng": chỉ khóa khi người dùng tự rời app (Home/Recents) hoặc tắt màn
    // hình, không khóa khi app tự mở activity khác (chọn ảnh, xin quyền, nhạc chuông).
    private var userLeftApp = false

    override fun onUserLeaveHint() {
        userLeftApp = true
        super.onUserLeaveHint()
    }

    override fun onPause() {
        markIfScreenOff()
        super.onPause()
    }

    override fun onStop() {
        markIfScreenOff()
        super.onStop()
    }

    private fun markIfScreenOff() {
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (!power.isInteractive) userLeftApp = true
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (reminderSound?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        reminderSound?.stop()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val soundChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ReminderSoundChannel.NAME)
        reminderSound = ReminderSoundChannel(this, soundChannel).also(soundChannel::setMethodCallHandler)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KEYGUARD_CHANNEL).setMethodCallHandler { call, result ->
            val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            when (call.method) {
                "isKeyguardLocked" -> {
                    result.success(keyguardManager.isKeyguardLocked)
                }
                "requestDismissKeyguard" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        keyguardManager.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                            override fun onDismissSucceeded() {
                                result.success(true)
                            }
                            override fun onDismissCancelled() {
                                result.success(false)
                            }
                            override fun onDismissError() {
                                result.success(false)
                            }
                        })
                    } else {
                        result.success(true)
                    }
                }
                "moveTaskToBack" -> {
                    // Xác nhận liều trên màn khóa xong: quay lại màn khóa, không lộ Trang chủ.
                    moveTaskToBack(true)
                    result.success(null)
                }
                "finishReminder" -> {
                    // Màn nhắc riêng xong việc: đóng hẳn task, về màn khóa/màn trước đó.
                    result.success(null)
                    finishAndRemoveTask()
                }
                "consumeUserLeftApp" -> {
                    result.success(userLeftApp)
                    userLeftApp = false
                }
                "setRecentsPrivacy" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        setRecentsScreenshotEnabled(call.arguments != true)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
