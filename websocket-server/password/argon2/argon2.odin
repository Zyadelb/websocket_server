package argon2

// Import libargon2
foreign import argon2 "system:argon2"

// Argon2 variant
Argon2_type :: enum i32 {
    Argon2_d  = 0,
    Argon2_i  = 1,
    Argon2_id = 2,  // Recommended (hybrid)
}

// Error codes
Argon2_ErrorCodes :: enum i32 {
    ARGON2_OK = 0,
    ARGON2_OUTPUT_PTR_NULL = -1,
    ARGON2_OUTPUT_TOO_SHORT = -2,
    // ... more error codes exist but we don't need them
}

foreign argon2 {
    // Hash password
    argon2id_hash_encoded :: proc(
        t_cost: u32,        // Time cost (iterations)
        m_cost: u32,        // Memory cost (KB)
        parallelism: u32,   // Threads
        pwd: rawptr,        // Password
        pwdlen: uint,       // Password length
        salt: rawptr,       // Salt
        saltlen: uint,      // Salt length
        hashlen: uint,      // Hash output length
        encoded: [^]u8,     // Output buffer
        encodedlen: uint,   // Output buffer size
    ) -> i32 ---
    
    // Verify password
    argon2id_verify :: proc(
        encoded: cstring,   // Stored hash
        pwd: rawptr,        // Password to verify
        pwdlen: uint,       // Password length
    ) -> i32 ---
    
    // Error messages
    argon2_error_message :: proc(error_code: i32) -> cstring ---
}

// Recommended parameters (OWASP 2023)
ARGON2_TIME_COST :: 2      // Iterations
ARGON2_MEMORY_COST :: 19456 // 19 MB
ARGON2_PARALLELISM :: 1    // Single thread
ARGON2_HASH_LENGTH :: 32   // 32 bytes
ARGON2_SALT_LENGTH :: 16   // 16 bytes
ARGON2_ENCODED_LENGTH :: 108 // Max encoded string length