package websocket

import "core:strings"
import "core:crypto/hash"
import "core:encoding/base64"
import "core:fmt"

WEBSOCKET_GUID :: "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

perform_handshake :: proc(request: string) -> (response: string, ok: bool) {    
    lines := strings.split_lines(request, context.temp_allocator)
    
    key_found := false

    client_key : string
    
    for line in lines {
        lower := strings.to_lower(line, context.temp_allocator)
        
        if strings.has_prefix(lower, "sec-websocket-key:") {
            parts := strings.split(line, ":", context.temp_allocator)
            
            if len(parts) >= 2 {
                client_key = strings.trim_space(parts[1])
                key_found = true
                break
            }
        }

    }
    
    if !key_found do return "No handshakes", false
    

    combined := fmt.tprintf("%s%s", client_key, WEBSOCKET_GUID)
    
    hash_output: [20]byte
    hash.hash(hash.Algorithm.Insecure_SHA1, transmute([]byte)combined, hash_output[:])
    
    accept_key := base64.encode(hash_output[:], allocator = context.temp_allocator)
    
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