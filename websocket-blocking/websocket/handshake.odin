package websocket

import "core:strings"
import "core:crypto/hash"
import "core:encoding/base64"
import "core:fmt"

WEBSOCKET_GUID :: "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

// Optimized monolithic handshake
// Uses temp_allocator for everything except the final response
perform_handshake :: proc(request: string) -> (response: string, ok: bool) {
    // Step 1: Parse lines and find Sec-WebSocket-Key
    // TODO: Use temp_allocator for lines
    lines := strings.split_lines(request, context.temp_allocator)
    
    key_found := false

    client_key : string
    
    for line in lines {
        // TODO: Check for sec-websocket-key header
        // Use temp_allocator for lowercase and split
        lower := strings.to_lower(line, context.temp_allocator)
        
        if strings.has_prefix(lower, "sec-websocket-key:") {
            parts := strings.split(line, ":", context.temp_allocator)
            
            // TODO: Extract the key value
            // Don't clone - just keep reference to original string
            if len(parts) >= 2 {
                client_key = strings.trim_space(parts[1])
                key_found = true
                break
            }
        }

    }
    
    if !key_found do return "No handshakes", false
    
    // Step 2: Generate accept key (all temp)
    // TODO: Concatenate client_key + GUID (temp)
    combined := fmt.tprintf("%s%s", client_key, WEBSOCKET_GUID)
    
    // TODO: SHA-1 hash
    hash_output: [20]byte
    hash.hash(hash.Algorithm.Insecure_SHA1, transmute([]byte)combined, hash_output[:])
    
    // TODO: Base64 encode (use temp_allocator!)
    accept_key := base64.encode(hash_output[:], allocator = context.temp_allocator)
    
    // Step 3: Build response (only this allocation survives)
    // TODO: Use fmt.aprintf to return with default allocator
    response = fmt.aprintf(
    "HTTP/1.1 101 Switching Protocols\r\n" +
    "Upgrade: websocket\r\n" +
    "Connection: Upgrade\r\n" +
    "Sec-WebSocket-Accept: %s\r\n" +
    "\r\n",
    accept_key
    )
    
    return response, true
}