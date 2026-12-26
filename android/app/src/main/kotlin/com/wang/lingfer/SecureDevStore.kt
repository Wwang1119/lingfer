package com.wang.lingfer

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * AndroidKeyStore-backed storage for developer proxy settings only.
 */
internal object SecureDevStore {
    private const val KEY_ALIAS = "lingfer_dev_aes_v2"
    private const val PREF_FILE = "lingfer_dev_secure_prefs"

    private fun getOrCreateKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey

        val keyGen = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore",
        )
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGen.init(spec)
        return keyGen.generateKey()
    }

    private const val SNAPSHOT = "dev_proxy_snapshot_v2"
    private val readable = setOf(
        SNAPSHOT, "dev_custom_gateway", "dev_proxy_app_secret", "dev_deepseek_model", "dev_gateway_protocol",
    )

    fun write(context: Context, key: String, value: String) {
        require(key == SNAPSHOT && value.isNotEmpty() && value.toByteArray(Charsets.UTF_8).size <= 8192)
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val ct = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val ivStr = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
        val ctStr = Base64.encodeToString(ct, Base64.NO_WRAP)
        check(prefs.edit().putString(key, "$ivStr:$ctStr").commit())
    }

    fun read(context: Context, key: String): String {
        require(key in readable)
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        val raw = prefs.getString(key, null) ?: return ""
        val sep = raw.indexOf(':')
        check(sep > 0)
        val iv = Base64.decode(raw.substring(0, sep), Base64.NO_WRAP)
        val ct = Base64.decode(raw.substring(sep + 1), Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(ct), Charsets.UTF_8)
    }

    fun clearAll(context: Context) {
        check(context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE).edit().clear().commit())
    }
}
