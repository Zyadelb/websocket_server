package openssl

import "core:fmt"

// Only importing libssl, NOT libcrypto
// This should still work because libssl depends on libcrypto

main :: proc() {
    fmt.println("Testing OpenSSL 3.0.13...")
    
    // Get TLS method
    method := TLS_server_method()
    if method == nil {
        fmt.println("✗ Failed to get TLS method")
        return
    }
    fmt.println("✓ TLS method obtained")
    
    // Create SSL context
    ctx := SSL_CTX_new(method)
    if ctx == nil {
        fmt.println("✗ Failed to create SSL context")
        return
    }
    defer SSL_CTX_free(ctx)
    fmt.println("✓ SSL context created")
    
    // Try to load certificate (this will fail if file doesn't exist, but that's ok)
    result := SSL_CTX_use_certificate_file(ctx, "server.crt", SSL_FILETYPE_PEM)
    if result <= 0 {
        fmt.println("⚠ Certificate load failed (expected if file doesn't exist)")
    } else {
        fmt.println("✓ Certificate loaded")
    }
    
    fmt.println("\n✓✓✓ All functions accessible without explicit libcrypto import!")
}