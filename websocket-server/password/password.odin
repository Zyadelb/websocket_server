package password

import "argon2"
import "core:crypto"
import "core:fmt"
import "core:strings"

// Hash a password
hash_password :: proc(password: string) -> (hash: string, ok: bool) {
    if len(password) == 0 {
        return "", false
    }
    
    // Generate random salt
    salt: [argon2.ARGON2_SALT_LENGTH]u8
    crypto.rand_bytes(salt[:])
    
    // Allocate buffer for encoded hash
    encoded: [argon2.ARGON2_ENCODED_LENGTH]u8
    
    // Hash password
    result := argon2.argon2id_hash_encoded(
        argon2.ARGON2_TIME_COST,
        argon2.ARGON2_MEMORY_COST,
        argon2.ARGON2_PARALLELISM,
        raw_data(password),
        uint(len(password)),
        raw_data(salt[:]),
        argon2.ARGON2_SALT_LENGTH,
        argon2.ARGON2_HASH_LENGTH,
        raw_data(encoded[:]),
        argon2.ARGON2_ENCODED_LENGTH,
    )
    
    if result != i32(argon2.Argon2_ErrorCodes.ARGON2_OK) {
        error_msg := argon2.argon2_error_message(result)
        fmt.eprintfln("Password hashing failed: %s", error_msg)
        return "", false
    }
    
    // Find null terminator
    hash_len := 0
    for hash_len < len(encoded) && encoded[hash_len] != 0 {
        hash_len += 1
    }
    
    // Clone the hash string
    hash = strings.clone(string(encoded[:hash_len]))
    
    return hash, true
}

// Verify a password against a hash
verify_password :: proc(password: string, hash: string) -> bool {
    if len(password) == 0 || len(hash) == 0 {
        return false
    }
    
    // Convert hash to cstring
    hash_cstr := fmt.tprintf("%s\x00", hash)
    
    result := argon2.argon2id_verify(
        cstring(raw_data(hash_cstr)),
        raw_data(password),
        uint(len(password)),
    )
    
    return result == i32(argon2.Argon2_ErrorCodes.ARGON2_OK)
}