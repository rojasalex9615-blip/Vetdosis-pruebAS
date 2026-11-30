package io.github.alexcore123r.vetdosis

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal object ClinicalDraftChannel {
    private const val alias = "vetdosis.clinical.drafts.v1"
    private const val transformation = "AES/GCM/NoPadding"

    @Synchronized
    private fun key(create: Boolean): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getKey(alias, null)
        if (existing is SecretKey) return existing
        check(create && existing == null) { "Clinical key unavailable" }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build())
        }.generateKey()
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "vetdosis/clinical_drafts").setMethodCallHandler { call, result ->
            if (call.method != "seal" && call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val data = requireNotNull(call.argument<ByteArray>("data"))
                val aad = requireNotNull(call.argument<ByteArray>("aad"))
                require(data.size <= 1048576 && aad.isNotEmpty() && aad.size <= 8192)
                val cipher = Cipher.getInstance(transformation)
                if (call.method == "seal") {
                    cipher.init(Cipher.ENCRYPT_MODE, key(true))
                    cipher.updateAAD(aad)
                    result.success(mapOf("nonce" to cipher.iv, "data" to cipher.doFinal(data)))
                } else {
                    val nonce = requireNotNull(call.argument<ByteArray>("nonce"))
                    require(nonce.size == 12)
                    cipher.init(Cipher.DECRYPT_MODE, key(false), GCMParameterSpec(128, nonce))
                    cipher.updateAAD(aad)
                    result.success(cipher.doFinal(data))
                }
            } catch (_: Exception) {
                result.error("clinical_crypto_failed", "No se pudo proteger o recuperar el borrador.", null)
            }
        }
    }
}
