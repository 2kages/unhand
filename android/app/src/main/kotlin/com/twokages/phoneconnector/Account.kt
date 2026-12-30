package com.twokages.phoneconnector

import java.security.MessageDigest
import java.security.SecureRandom

/** Who this phone is to the relay: random values made on the phone. See `docs/protocol.md`. */
data class Account(
    /** Such as `https://relay.example.com`. */
    val relay: String,
    val id: String = random(20),
    /** Proves that this is the phone with that id. */
    val secret: String = random(40),
    /** The part of the address that only the owner and their AI know. */
    val key: String = random(32),
) {
    /** What the owner gives to an AI. Whoever has it can use the phone. */
    val address get() = "$relay/mcp/$id$key"

    /** The address without most of the key, for where it is only shown. */
    val shown get() = "$relay/mcp/…${key.takeLast(8)}"

    /** The address before it ends to work. */
    fun withNewAddress() = copy(key = random(32))

    /** Nothing of this may end up in a log. */
    override fun toString() = "Account"
}

private const val SIGNS = "abcdefghijklmnopqrstuvwxyz0123456789"

private fun random(length: Int): String {
    val source = SecureRandom()
    return String(CharArray(length) { SIGNS[source.nextInt(SIGNS.length)] })
}

fun sha256(text: String) = MessageDigest.getInstance("SHA-256").digest(text.toByteArray()).joinToString("") { "%02x".format(it) }
