package ru.aniparser.aniparser_mobile

import android.os.Bundle
import android.system.Os
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import java.io.File
import java.security.KeyStore

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        Os.setenv("ANIPARSER_DATA_DIR", filesDir.absolutePath, true)
        // Native OpenSSL consumes PEM trust anchors. Use Android's system CAs.
        val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
        val temp = File.createTempFile("trust-", ".pem", cacheDir)
        temp.bufferedWriter().use { out ->
            store.aliases().asSequence().filter { it.startsWith("system:") }.forEach { alias ->
                out.appendLine("-----BEGIN CERTIFICATE-----")
                out.append(Base64.encodeToString(store.getCertificate(alias).encoded, Base64.DEFAULT))
                out.appendLine("-----END CERTIFICATE-----")
            }
        }
        val bundle = File(cacheDir, "aniparser-system-ca.pem")
        Os.rename(temp.absolutePath, bundle.absolutePath)
        Os.setenv("SSL_CERT_FILE", bundle.absolutePath, true)
        super.onCreate(savedInstanceState)
    }
}
