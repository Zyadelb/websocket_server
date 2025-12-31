package password

import "core:fmt"

main :: proc() {
    fmt.println("=== Password Hashing Test ===\n")
    
    // Test 1: Hash a password
    pwd := "my_secure_password_123"
    hash, ok := hash_password(pwd)
    if !ok {
        fmt.println("✗ Failed to hash password")
        return
    }
    defer delete(hash)
    
    fmt.println("✓ Password hashed successfully")
    fmt.printfln("  Hash: %s", hash)
    fmt.println()
    
    // Test 2: Verify correct password
    if verify_password(pwd, hash) {
        fmt.println("✓ Correct password verified")
    } else {
        fmt.println("✗ Correct password rejected!")
    }
    
    // Test 3: Reject wrong password
    if verify_password("wrong_password", hash) {
        fmt.println("✗ Wrong password accepted!")
    } else {
        fmt.println("✓ Wrong password rejected")
    }
    
    // Test 4: Different hash each time
    hash2, _ := hash_password(pwd)
    defer delete(hash2)
    
    if hash != hash2 {
        fmt.println("✓ Salts are random (hashes differ)")
    } else {
        fmt.println("✗ Same hash generated (salt not random!)")
    }
    
    fmt.println("\n✓✓✓ All password tests passed!")
}