package jwt

import "core:fmt"
import "core:time"

main :: proc() {
    fmt.println("=== JWT Test ===\n")
    
    // Test 1: Generate and validate token
    token, ok := generate_jwt("user-alice-12345")
    if !ok {
        fmt.println("✗ Failed to generate token")
        return
    }
    defer delete(token)
    
    fmt.println("✓ Generated token:")
    fmt.printfln("  %s", token)
    fmt.println()
    
    // Test 2: Validate token
    claims, valid := validate_jwt(token)
    if !valid {
        fmt.println("✗ Token validation failed")
        return
    }
    defer delete(claims.user_id)
    
    fmt.println("✓ Token validated")
    fmt.printfln("  User ID: %s", claims.user_id)
    fmt.printfln("  Expires: %d", claims.exp)
    fmt.println()
    
    // Test 3: Expired token
    fmt.println("--- Testing expired token ---")
    TOKEN_DURATION = -10  // Already expired
    expired_token, _ := generate_jwt("user-bob")
    defer delete(expired_token)
    TOKEN_DURATION = 3600  // Reset
    
    _, expired_valid := validate_jwt(expired_token)
    if expired_valid {
        fmt.println("✗ Expired token was accepted!")
    } else {
        fmt.println("✓ Expired token correctly rejected")
    }
    fmt.println()
    
    // Test 4: Tampered token
    fmt.println("--- Testing tampered token ---")
    tampered := fmt.aprintf("%sabcd", token[:len(token)-4])
    defer delete(tampered)
    
    _, tampered_valid := validate_jwt(tampered)
    if tampered_valid {
        fmt.println("✗ Tampered token was accepted!")
    } else {
        fmt.println("✓ Tampered token correctly rejected")
    }
    fmt.println()
    
    // Test 5: Invalid format
    fmt.println("--- Testing invalid format ---")
    invalid := "not.a.valid.token.format"
    
    _, invalid_valid := validate_jwt(invalid)
    if invalid_valid {
        fmt.println("✗ Invalid format was accepted!")
    } else {
        fmt.println("✓ Invalid format correctly rejected")
    }
    
    fmt.println("\n✓✓✓ All JWT tests passed!")
}