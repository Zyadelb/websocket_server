package websocket

Opcode :: enum u8 {
    Continuation = 0x0,
    Text         = 0x1,
    Binary       = 0x2,
    Close        = 0x8,
    Ping         = 0x9,
    Pong         = 0xA,
}

Frame :: struct {
    fin: bool,              // FIN bit (1 bit in wire format)
    opcode: Opcode,         // Opcode (4 bits in wire format)
    masked: bool,           // MASK bit (1 bit in wire format)
    mask_key: [4]u8,        // Masking key (4 bytes in wire format)
    payload_length: u64,    // Length (7, 16, or 64 bits in wire format)
    payload: []byte,        // The actual message data
}

parse_frame :: proc(data: []byte) -> (frame: Frame, consumed: int, ok: bool) {
    if len(data) < 2 {
            return {}, 0, false  // Need at least 2 bytes for header
    }

    // Byte 0: FIN and Opcode
    frame.fin = (data[0] & 0x80) != 0  // Bit 7
    frame.opcode = Opcode(data[0] & 0x0F)  // Bits 0-3
    
    // Byte 1: MASK and payload length
    frame.masked = (data[1] & 0x80) != 0  // Bit 7
    payload_len := u64(data[1] & 0x7F)  // Bits 0-6

    consumed = 2

    if payload_len == 126 {
        if len(data) < consumed + 2 do return {}, 0, false
        frame.payload_length = u64(data[consumed]) << 8 | u64(data[consumed + 1])
        consumed += 2
    } else if payload_len == 127 {
        if len(data) < consumed + 8 do return {}, 0, false
        frame.payload_length = (
            u64(data[consumed])   << 56 |
            u64(data[consumed+1]) << 48 |
            u64(data[consumed+2]) << 40 |
            u64(data[consumed+3]) << 32 |
            u64(data[consumed+4]) << 24 |
            u64(data[consumed+5]) << 16 |
            u64(data[consumed+6]) << 8  |
            u64(data[consumed+7])
        )
        consumed += 8
    } else if payload_len < 126 {
        frame.payload_length = cast(u64)payload_len
    } else {
        return {}, 0, false
    }

    if frame.masked {
        if len(data) < consumed + 4 + int(frame.payload_length) {
            return {}, 0, false
        }
        for value, i  in data[consumed : consumed + 4] {
            frame.mask_key[i] = u8(value)
        }
        consumed += 4

        frame.payload = data[consumed : consumed + int(frame.payload_length)]

        for i := 0; i < len(frame.payload); i += 1 {
            frame.payload[i] = frame.payload[i] ~ frame.mask_key[i % 4]
        }
    } else {
        if len(data) < consumed + int(frame.payload_length) {
            return {}, 0, false
        }
        frame.payload = data[consumed : consumed + int(frame.payload_length)]
    }

    consumed += int(frame.payload_length)
    ok = true
    return
}

encode_frame :: proc(payload: []byte, opcode: Opcode, allocator := context.allocator) -> []byte {
    // TODO: Build frame header + payload
    frame : []byte

    if len(payload) < 126 {
        frame = make([]byte, 2 + len(payload), allocator)
        frame[1] = u8(len(payload))
        copy(frame[2:], payload)
    } else if len(payload) < 65536  {
        frame = make([]byte, 4 + len(payload), allocator)
        frame[1] = 126
        frame[2] = u8(len(payload) >> 8)
        frame[3] = u8(len(payload) & 0xFF)
        copy(frame[4:], payload)
    } else {
        frame = make([]byte, 10 + len(payload), allocator)
        frame[1] = 127
        frame[2] = u8(len(payload) >> 56)
        frame[3] = u8(len(payload) >> 48 & 0xFF)
        frame[4] = u8(len(payload) >> 40 & 0xFF)
        frame[5] = u8(len(payload) >> 32 & 0xFF)
        frame[6] = u8(len(payload) >> 24 & 0xFF)
        frame[7] = u8(len(payload) >> 16 & 0xFF)
        frame[8] = u8(len(payload) >> 8 & 0xFF)
        frame[9] = u8(len(payload) & 0xFF)
        copy(frame[10:], payload)
    }

    frame[0] = 0x80 | u8(opcode)

    return frame
}