package com.budget.tracker_app

import java.nio.ByteBuffer
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

// Password-encrypted backups, the same layout lib/struct/backupCrypto.dart
// reads: "CWBK" | version 1 | PBKDF2 iterations (4 bytes, big-endian) |
// salt (16) | nonce (12) | AES-256-GCM ciphertext | tag (16). The header is
// authenticated too. The key (from the password, derived in Dart) is given.
// Plain JVM code, no Android classes.
object BackupCrypto {
    const val EXTENSION = ".cwbak"
    private val MAGIC = byteArrayOf(0x43, 0x57, 0x42, 0x4B)
    private const val VERSION: Byte = 1

    fun encrypt(
        plain: ByteArray,
        key: ByteArray,
        salt: ByteArray,
        iterations: Int,
        nonce: ByteArray = ByteArray(12).also { SecureRandom().nextBytes(it) },
    ): ByteArray {
        require(key.size == 32) { "Backup key must be 32 bytes" }
        require(salt.size == 16 && nonce.size == 12)
        val header = ByteBuffer.allocate(37)
            .put(MAGIC)
            .put(VERSION)
            .putInt(iterations)
            .put(salt)
            .put(nonce)
            .array()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
        cipher.updateAAD(header)
        return header + cipher.doFinal(plain)
    }
}
