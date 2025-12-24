package protocol

import "core:strings"

UDP_Message_Type :: enum u8 {
    Register  = 1,
    Media     = 2,
    Keepalive = 3,
}

UDP_Register_Packet :: struct {
    type:    u8,       // 1 = Register
    user_id: [16]u8,   // UUID
    room_id: [16]u8,   // UUID
    secret:  [16]u8,   // Shared secret from WebSocket
}

// Constants
UUID_SIZE :: 16
HMAC_SIZE :: 32
HEADER_SIZE_REGISTER :: 65
HEADER_SIZE_MEDIA :: 5
HEADER_SIZE_KEEPALIVE :: 5

parse_message_type :: proc(packet: []byte) -> (type: UDP_Message_Type, ok: bool) {
    if len(packet) < 1 { return nil, false }
    
    type = UDP_Message_Type(packet[0])
    
    // Validate it's a known type
    switch type {
    case .Register, .Media, .Keepalive:
        return type, true
    case:
        return .Register, false
    }
}

parse_register :: proc(packet: []byte) -> (user_id: string, room_id: string, hmac: []byte, ok: bool) {
    if len(packet) < HEADER_SIZE_REGISTER {
        return "", "", nil, false
    }
    
    // Clone the UUIDs (they're slices into the packet buffer)
    user_id_bytes := packet[1:17]
    room_id_bytes := packet[17:33]
    
    user_id = strings.clone(string(packet[1:17]))
    room_id = strings.clone(string(packet[17:33]))
    hmac = packet[33:65]
    
    return user_id, room_id, hmac, true
}

parse_media :: proc(packet: []byte) -> (seq_num: u32, payload: []byte, ok: bool) {
    if len(packet) < HEADER_SIZE_MEDIA {
        return 0, nil, false
    }
    
    seq_num = (u32(packet[1]) << 24) | (u32(packet[2]) << 16) |
              (u32(packet[3]) << 8) | u32(packet[4])
    
    payload = packet[5:]  // Points into original buffer
    
    return seq_num, payload, true
}

parse_keepalive :: proc(packet: []byte) -> (seq_num: u32, ok: bool) {
    if len(packet) < HEADER_SIZE_KEEPALIVE {
        return 0, false
    }
    
    seq_num = (u32(packet[1]) << 24) | (u32(packet[2]) << 16) |
              (u32(packet[3]) << 8) | u32(packet[4])
    
    return seq_num, true
}