package libsodium

foreign import sodium "system:sodium"

// Constants from libsodium
CRYPTO_AEAD_CHACHA20POLY1305_IETF_KEYBYTES :: 32
CRYPTO_AEAD_CHACHA20POLY1305_IETF_NPUBBYTES :: 12
CRYPTO_AEAD_CHACHA20POLY1305_IETF_ABYTES :: 16  // Auth tag size

foreign sodium {
    // Generate random bytes
    randombytes_buf :: proc(buf: rawptr, size: u64) ---
    
    // Encryption
    crypto_aead_chacha20poly1305_ietf_encrypt :: proc(
        c: [^]u8,
        clen: ^u64,
        m: [^]u8,
        mlen: u64,
        ad: [^]u8,
        adlen: u64,
        nsec: [^]u8,
        npub: [^]u8,
        k: [^]u8,
    ) -> i32 ---
    
    // Decryption
    crypto_aead_chacha20poly1305_ietf_decrypt :: proc(
        m: [^]u8,
        mlen: ^u64,
        nsec: [^]u8,
        c: [^]u8,
        clen: u64,
        ad: [^]u8,
        adlen: u64,
        npub: [^]u8,
        k: [^]u8,
    ) -> i32 ---
}