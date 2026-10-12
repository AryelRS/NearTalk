// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.security.GeneralSecurityException
import java.security.KeyStore
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Wraps local store documents with a non-exportable AES-256-GCM key from the
 * Android Keystore (ADR-0016, AS-005). Dart writes only the wrapped bytes;
 * the document name is authenticated, so blobs cannot be swapped. The key needs
 * neither user authentication nor an unlocked screen: NearTalk receives with
 * the screen locked.
 */
object KeystoreChannel {
    private const val CHANNEL = "org.neartalk/keystore"
    private const val ALIAS = "neartalk_store_v1"
    private const val IV_BYTES = 12
    private const val TAG_BITS = 128

    fun register(messenger: BinaryMessenger, context: Context) {
        val storageDir = context.noBackupFilesDir.absolutePath
        MethodChannel(messenger, CHANNEL, StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue())
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "storageDir" -> result.success(storageDir)
                        "wrap" -> result.success(wrap(call.argument("data")!!, call.argument("context")!!))
                        "unwrap" -> {
                            val plain = unwrap(call.argument("data")!!, call.argument("context")!!)
                            try {
                                result.success(plain) // encoded here, so the array can be wiped
                            } finally {
                                plain.fill(0)
                            }
                        }
                        "reset" -> {
                            reset()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    // Codes only, no message or stack trace: they may carry details.
                    // key_lost and tampered are permanent; the rest may pass (T-34).
                    val code = when (e) {
                        is KeyMissing, is KeyPermanentlyInvalidatedException -> "key_lost"
                        is AEADBadTagException -> "tampered"
                        else -> "unavailable"
                    }
                    result.error(code, null, null)
                }
            }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private class KeyMissing : GeneralSecurityException()

    /** Reads never create the key: a missing key must surface as a failure, not be replaced. */
    private fun existingKey(): SecretKey =
        keyStore().getKey(ALIAS, null) as SecretKey? ?: throw KeyMissing()

    /** Starting over (T-34): the documents it wrapped become unreadable for good. */
    @Synchronized
    private fun reset() {
        keyStore().deleteEntry(ALIAS)
    }

    @Synchronized
    private fun keyForWriting(): SecretKey {
        val store = keyStore()
        if (store.containsAlias(ALIAS)) return store.getKey(ALIAS, null) as SecretKey
        val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(spec)
            generateKey()
        }
    }

    /** `iv || ciphertext || tag`; the Keystore picks a random IV. Wipes [plain]. */
    private fun wrap(plain: ByteArray, context: String): ByteArray {
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, keyForWriting())
            cipher.updateAAD(context.toByteArray())
            val sealed = cipher.doFinal(plain)
            return cipher.iv + sealed
        } finally {
            plain.fill(0)
        }
    }

    private fun unwrap(blob: ByteArray, context: String): ByteArray {
        if (blob.size < IV_BYTES + TAG_BITS / 8) throw AEADBadTagException()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, existingKey(), GCMParameterSpec(TAG_BITS, blob, 0, IV_BYTES))
        cipher.updateAAD(context.toByteArray())
        return cipher.doFinal(blob, IV_BYTES, blob.size - IV_BYTES)
    }
}
