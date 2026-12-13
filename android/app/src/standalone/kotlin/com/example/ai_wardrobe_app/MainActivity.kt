package com.example.ai_wardrobe_app

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection
import kotlin.concurrent.thread

class UpdateFileProvider : FileProvider()

@Suppress("DEPRECATION")
class MainActivity : FlutterActivity() {
    private val flags = if (Build.VERSION.SDK_INT >= 28) {
        PackageManager.GET_SIGNING_CERTIFICATES
    } else {
        PackageManager.GET_SIGNATURES
    }
    private val installed by lazy { packageManager.getPackageInfo(packageName, flags) }
    private var downloading = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vest/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "build" -> result.success(PackageInfoCompat.getLongVersionCode(installed))
                    "install" -> {
                        if (downloading) {
                            result.error("busy", null, null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                android.net.Uri.parse("package:$packageName")))
                            result.success("permission")
                            return@setMethodCallHandler
                        }
                        downloading = true
                        thread {
                            val apk = runCatching {
                                download(call.argument<String>("url")!!,
                                    call.argument<String>("digest")!!,
                                    call.argument<Number>("size")!!.toLong(),
                                    call.argument<Number>("build")!!.toLong())
                            }
                            runOnUiThread {
                                downloading = false
                                try {
                                    check(!isFinishing && !isDestroyed)
                                    val uri = FileProvider.getUriForFile(
                                        this, "$packageName.updates", apk.getOrThrow())
                                    startActivity(Intent(Intent.ACTION_VIEW)
                                        .setDataAndType(uri, "application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                    result.success("opened")
                                } catch (_: Exception) {
                                    result.error("install", null, null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun signers(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) {
        info.signingInfo!!.apkContentsSigners.toSet()
    } else {
        info.signatures!!.toSet()
    }

    private fun download(url: String, digest: String, size: Long, build: Long): File {
        require(build > PackageInfoCompat.getLongVersionCode(installed))
        require(size in 1..300_000_000L)
        val dir = File(cacheDir, "updates").apply { mkdirs() }
        val file = File.createTempFile("incoming", ".apk", dir)
        val sha = MessageDigest.getInstance("SHA-256")
        val connection = URL(url).openConnection() as HttpsURLConnection
        try {
            connection.connectTimeout = 15000
            connection.readTimeout = 30000
            check(connection.responseCode == 200)
            connection.inputStream.use { input ->
                file.outputStream().buffered().use { output ->
                    val buffer = ByteArray(65536)
                    var total = 0L
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        check(total <= size)
                        sha.update(buffer, 0, count)
                        output.write(buffer, 0, count)
                    }
                    check(total == size)
                }
            }
            check(sha.digest().joinToString("") { "%02x".format(it) } == digest)
            val archive = checkNotNull(packageManager.getPackageArchiveInfo(file.path, flags))
            check(archive.packageName == packageName)
            check(PackageInfoCompat.getLongVersionCode(archive) == build)
            check(signers(installed).isNotEmpty() && signers(archive) == signers(installed))
            val target = File(dir, "vest-$build.apk")
            check(file.renameTo(target))
            return target
        } finally {
            connection.disconnect()
            file.delete()
        }
    }
}
