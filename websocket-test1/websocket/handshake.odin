package websocket

import "core:math/rand"
import "core:net"
import "core:encoding/base64"
import "core:fmt"

WEBSOCKET_GUID :: "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

send_handshake :: proc(socket: net.TCP_Socket) {
    buffer: [16]byte
    random_bytes := buffer[:]
    n := rand.read(random_bytes)
    key := base64.encode(random_bytes)
    
    request := fmt.tprintf(
        "GET / HTTP/1.1\r\n" +
        "Host: localhost:8000\r\n" +
        "Upgrade: websocket\r\n" +
        "Connection: Upgrade\r\n" +
        "Sec-WebSocket-Key: %s\r\n" +
        "Sec-WebSocket-Version: 13\r\n" +
        "\r\n",
        key
    )
    
    net.send_tcp(socket, transmute([]byte)request)
}

receive_handshake :: proc(socket: net.TCP_Socket) {
    buffer: [1024]byte
    n, err := net.recv_tcp(socket, buffer[:])
    response := string(buffer[:n])
    fmt.println("Server response:", response)
}