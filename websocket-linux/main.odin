package main

import "core:fmt"
import "core:net"
import "core:os"
import "core:sys/linux"
import "websocket"

Client_Data :: struct {
    socket: net.TCP_Socket,
    addr: net.Endpoint,
}

sockets : map[net.TCP_Socket]struct{}

main :: proc() {
    endpoint := net.Endpoint{
        address = net.IP4_Loopback,
        port = 8000,
    }
    
    listener, err := net.listen_tcp(endpoint)
    if err != nil {
        fmt.eprintln("Failed to listen:", err)
        os.exit(1)
    }
    sockets[listener] = {}
    defer net.close(listener)
    linux.syscall()
    fmt.printfln("WebSocket server listening on port %d", endpoint.port)

    for {
        client_socket, client_addr, accept_err := net.accept_tcp(listener)
        if accept_err != nil {
            fmt.eprintln("Accept error:", accept_err)
            continue
        }
        sockets[client_socket] = {}
        
        fmt.println("New connection from:", client_addr)
    }
}

handle_client :: proc(socket: net.TCP_Socket) {
    defer net.close(socket)
    
    // Read handshake
    buffer: [4096]byte
    n, err := net.recv_tcp(socket, buffer[:])
    if err != nil || n == 0 {
        fmt.println("Failed to read:", err)
        return
    }
    
    // Perform handshake
    response, ok := websocket.perform_handshake(string(buffer[:n]))
    if !ok {
        fmt.println("✗ Handshake failed")
        return
    }
    defer delete(response)
    
    // Send response
    bytes_sent, send_err := net.send_tcp(socket, transmute([]byte)response)
    if send_err != net.TCP_Send_Error.None {
        fmt.println("Failed to send:", send_err)
        return
    }

    if bytes_sent == 0 {
        fmt.println("Nothing sent!")
        return
    }
    
    fmt.println("✓ WebSocket connected!")
    
    for {
        n, err := net.recv_tcp(socket, buffer[:])
        if err != nil || n == 0 {
            fmt.println("Client disconnected")
            delete_key(&sockets, socket)
            break
        }
        
        frame, consumed, ok := websocket.parse_frame(buffer[:n])
        if !ok {
            fmt.println("Failed to parse frame")
            break
        }
        
        // No delete needed! payload points into buffer
        
        #partial switch frame.opcode {
        case .Text:
            message := string(frame.payload)
            fmt.println("Received text:", message)
            
            // Echo it back
            echo_frame := websocket.encode_frame(frame.payload, .Text)
            defer delete(echo_frame)
            net.send_tcp(socket, echo_frame)
    
        case .Ping:
            fmt.println("Ping received, sending pong")
            
            // Respond with pong (same payload)
            pong_frame := websocket.encode_frame(frame.payload, .Pong)
            defer delete(pong_frame)
            net.send_tcp(socket, pong_frame)
            
        case .Close:
            fmt.println("Client closing, acknowledging")
            
            // Send close response
            close_frame := websocket.encode_frame([]byte{}, .Close)
            defer delete(close_frame)
            net.send_tcp(socket, close_frame)
            break
            
        case .Binary:
            fmt.printf("Binary: %d bytes\n", len(frame.payload))
        }
    }
}