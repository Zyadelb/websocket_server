package libsodium

import "core:fmt"

main :: proc() {
    fmt.println("=== libsodium Encryption Test ===\n")
    
    // Step 1: Generate key (in real app, from key exchange)
    key: [32]u8
    randombytes_buf(&key, 32)
    fmt.println("✓ Generated encryption key")
    
    // Step 2: Prepare message
    message := "Hello, encrypted world!"
    message_bytes := transmute([]u8)message
    fmt.printfln("  Message: %s (%d bytes)", message, len(message_bytes))
    
    // Step 3: Generate nonce (must be unique per message!)
    nonce: [12]u8
    randombytes_buf(&nonce, 12)
    fmt.println("✓ Generated nonce")
    
    // Step 4: Encrypt
    // Output needs space for message + auth tag (16 bytes)
    ciphertext_buffer: [1024]u8
    ciphertext_len: u64
    
    result := crypto_aead_chacha20poly1305_ietf_encrypt(
        raw_data(ciphertext_buffer[:]),  // Output buffer
        &ciphertext_len,                  // Output length
        raw_data(message_bytes),          // Input message
        u64(len(message_bytes)),          // Input length
        nil,                              // No additional data
        0,                                // Additional data length
        nil,                              // nsec (not used)
        raw_data(nonce[:]),               // Nonce
        raw_data(key[:]),                 // Key
    )
    
    if result != 0 {
        fmt.println("✗ Encryption failed!")
        return
    }
    
    fmt.printfln("✓ Encrypted: %d bytes → %d bytes", len(message_bytes), ciphertext_len)
    
    // Step 5: Decrypt
    plaintext_buffer: [1024]u8
    plaintext_len: u64
    
    result = crypto_aead_chacha20poly1305_ietf_decrypt(
        raw_data(plaintext_buffer[:]),    // Output buffer
        &plaintext_len,                   // Output length
        nil,                              // nsec (not used)
        raw_data(ciphertext_buffer[:]),   // Input ciphertext
        ciphertext_len,                   // Input length
        nil,                              // No additional data
        0,                                // Additional data length
        raw_data(nonce[:]),               // Same nonce
        raw_data(key[:]),                 // Same key
    )
    
    if result != 0 {
        fmt.println("✗ Decryption failed!")
        return
    }
    
    plaintext := string(plaintext_buffer[:plaintext_len])
    fmt.printfln("✓ Decrypted: %s", plaintext)
    
    // Verify
    if plaintext == message {
        fmt.println("\n✓✓✓ SUCCESS: Round-trip encryption works!")
    } else {
        fmt.println("\n✗✗✗ FAILURE: Decrypted message doesn't match!")
    }
}