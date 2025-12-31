package jwt

import "core:encoding/base64"
import "core:encoding/json"
import "core:crypto/hash"
import "core:crypto/hmac"
import "core:strings"
import "core:time"
import "core:fmt"

// JWT Claims (payload data)
JWT_Claims :: struct {
    user_id: string,
    exp: i64,
}

// JWT Header (algorithm info)
JWT_Header :: struct {
    alg: string,        // "HS256"
    typ: string,        // "JWT"
}

TOKEN_DURATION := i64(3600)

// Secret key for signing (in production, load from env/config)
SECRET_KEY := "your-secret-key-change-this-in-production"

// Generate a JWT token
generate_jwt :: proc(user_id: string) -> (token: string, ok: bool) {
    
    // Create header
    header := JWT_Header {
        alg = "HS256",
        typ = "JWT",
    }
    
    // Create claims
    now := time.now()
    claims := JWT_Claims {
        user_id = user_id,
        exp = time.to_unix_seconds(now) + TOKEN_DURATION,
    }
    
    // Encode header
    header_json, header_err := json.marshal(header, allocator = context.temp_allocator)
    if header_err != nil {
        return "", false
    }
    
    header_b64 := base64_url_encode(header_json)
    
    // Encode claims
    claims_json, claims_err := json.marshal(claims, allocator = context.temp_allocator)
    if claims_err != nil {
        return "", false
    }
    
    claims_b64 := base64_url_encode(claims_json)
    
    // Create signature: HMAC-SHA256(header.claims, secret)
    message := fmt.tprintf("%s.%s", header_b64, claims_b64)
    
    signature: [32]u8
    hmac.sum(
        hash.Algorithm.SHA256,
        key = transmute([]u8)SECRET_KEY,
        msg = transmute([]u8)message,
        dst = signature[:],
    )
    
    signature_b64 := base64_url_encode(signature[:])
    
    // Combine: header.claims.signature
    token = fmt.aprintf("%s.%s.%s", header_b64, claims_b64, signature_b64)

    return token, true
}

// Base64 URL encoding (JWT uses URL-safe base64)
base64_url_encode :: proc(data: []byte) -> string {
    encoded := base64.encode(data, allocator = context.temp_allocator)
    
    // URL-safe: replace + with -, / with _, remove padding =
    result, _ := strings.replace_all(encoded, "+", "-", context.temp_allocator)
    result, _ = strings.replace_all(result, "/", "_", context.temp_allocator)
    result = strings.trim_right(result, "=")
    return result
}

// Validate a JWT token and extract claims
validate_jwt :: proc(token: string) -> (claims: JWT_Claims, ok: bool) {
    
    // Split token into parts
    parts := strings.split(token, ".", context.temp_allocator)
    if len(parts) != 3 {
        fmt.println("Invalid token format")
        return {}, false
    }
    
    header_b64 := parts[0]
    claims_b64 := parts[1]
    signature_b64 := parts[2]
    
    // Verify signature
    message := fmt.tprintf("%s.%s", header_b64, claims_b64)
    
    expected_signature: [32]u8
    hmac.sum(
        hash.Algorithm.SHA256,
        key = transmute([]u8)SECRET_KEY,
        msg = transmute([]u8)message,
        dst = expected_signature[:],
    )
    
    expected_signature_b64 := base64_url_encode(expected_signature[:])
    
    if signature_b64 != expected_signature_b64 {
        fmt.println("Invalid signature")
        return {}, false
    }
    
    // Decode claims
    claims_json, claims_err := base64_url_decode(claims_b64)
    if claims_err {
        fmt.println("Failed to decode claims")
        return {}, false
    }
    
    // Parse claims
    parse_err := json.unmarshal(claims_json, &claims)
    if parse_err != nil {
        fmt.println("Failed to parse claims JSON", parse_err)
        return {}, false
    }
    
    if claims.user_id == "" {
        fmt.println("Missing user_id")
        return {}, false
    }
    
    // Check expiration
    now := time.now()
    if i64(claims.exp) < time.to_unix_seconds(now) {
        fmt.println("Token expired")
        delete(claims.user_id)
        return {}, false
    }
    
    return claims, true
}

// Base64 URL decoding
base64_url_decode :: proc(encoded: string) -> (data: []byte, error: bool) {
    // Add padding back
    padded := encoded
    padding := (4 - len(encoded) % 4) % 4
    for _ in 0..<padding {
        padded = fmt.tprintf("%s=", padded)
    }
    
    // Replace URL-safe chars
    padded, _ = strings.replace_all(padded, "-", "+", context.temp_allocator)
    padded, _ = strings.replace_all(padded, "_", "/", context.temp_allocator)
    
    // Decode
    decoded, decode_err := base64.decode(padded, allocator = context.temp_allocator)
    if decode_err != nil {
        return nil, true
    }
    
    return decoded, false
}