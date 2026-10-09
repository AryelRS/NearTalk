// SPDX-License-Identifier: GPL-3.0-or-later

package org.neartalk.neartalk

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.ProviderException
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
                            result.success(plain) // encoded here, so the array can be wiped
                            plain.fill(0)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: GeneralSecurityException) {
                    result.error("keystore", null, null) // no message: it may carry details
                } catch (e: ProviderException) {
                    result.error("keystore", null, null)
                }
            }
    }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as SecretKey?)?.let { return it }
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
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD(context.toByteArray())
        val sealed = cipher.doFinal(plain)
        plain.fill(0)
        return cipher.iv + sealed
    }

    private fun unwrap(blob: ByteArray, context: String): ByteArray {
        if (blob.size < IV_BYTES + TAG_BITS / 8) throw GeneralSecurityException()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(TAG_BITS, blob, 0, IV_BYTES))
        cipher.updateAAD(context.toByteArray())
        return cipher.doFinal(blob, IV_BYTES, blob.size - IV_BYTES)
    }
}
