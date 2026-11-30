package be.thomasmore.ar_garage

import android.content.ComponentName
import android.content.pm.PackageManager
import com.xraph.plugin.flutter_unity_widget.FlutterUnityActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterUnityActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // volumeknoppen regelen altijd het mediavolume (lobbymuziek, zie lib/theme/music.dart)
        volumeControlStream = android.media.AudioManager.STREAM_MUSIC
        // App-icoon per seizoen (lib/theme/app_icon.dart): activity-aliassen .IconDefault, .IconChristmas, ...
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "streetforge/icon").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "current" -> result.success(currentIcon())
                    "set" -> result.success(setIcon(call.argument<String>("name") ?: "default"))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("icon", e.message, null)
            }
        }
    }

    private fun aliases(): List<String> {
        @Suppress("DEPRECATION")
        val info = packageManager.getPackageInfo(packageName, PackageManager.GET_ACTIVITIES or PackageManager.MATCH_DISABLED_COMPONENTS)
        return info.activities?.filter { it.targetActivity != null && it.name.contains(".Icon") }?.map { it.name } ?: emptyList()
    }

    private fun isOn(alias: String): Boolean =
        when (packageManager.getComponentEnabledSetting(ComponentName(packageName, alias))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> false
            else -> alias.endsWith(".IconDefault")   // zoals in de manifest
        }

    private fun currentIcon(): String {
        val on = aliases().firstOrNull { isOn(it) } ?: return "default"
        return on.substringAfterLast(".Icon").replaceFirstChar { it.lowercase() }
    }

    private fun setIcon(name: String): Boolean {
        val all = aliases()
        val target = all.firstOrNull { it.endsWith(".Icon" + name.replaceFirstChar { c -> c.uppercase() }) } ?: return false
        // eerst het nieuwe aanzetten, dan de rest uit (er staat dus nooit geen icoon)
        packageManager.setComponentEnabledSetting(ComponentName(packageName, target),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
        for (a in all) if (a != target) packageManager.setComponentEnabledSetting(ComponentName(packageName, a),
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        return true
    }
}