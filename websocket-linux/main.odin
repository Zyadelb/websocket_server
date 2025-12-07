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
    
    // TODO: Create epoll instance
    epoll_fd, _ := linux.epoll_create1({linux.EPoll_Flags_Bits.FDCLOEXEC})

    event : linux.EPoll_Event = {
        events = {linux.EPoll_Event_Kind.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)listener}
    }
    
    // TODO: Add listener socket to epoll
    // (We want to know when new clients connect)
    error := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)listener, &event)
    
    fmt.printfln("WebSocket server listening on port %d", endpoint.port)

    if error == linux.Errno.NONE {
        for {
            // TODO: Wait for events
            events := make([]linux.EPoll_Event, len(sockets), context.temp_allocator)
            num_events, _ := linux.epoll_wait(epoll_fd, &events[0], cast(i32)len(sockets), -1)
            
            // TODO: Loop through ready events
            for i in 0..<num_events {

                // TODO: Check if it's the listener (new client)
                if cast(net.TCP_Socket)events[i].data.fd == listener {
                    accept_client(epoll_fd, listener)
                } else {
                    // Existing client has data
                    // Read and process
                    handle_client(epoll_fd, cast(net.TCP_Socket)events[i].data.fd)
                }
            }
        }
    }
}

accept_client :: proc(epoll_fd: linux.Fd, listener: net.TCP_Socket) {

    // Accept new client
    client_socket, client_addr, accept_err := net.accept_tcp(listener)
    if accept_err != nil {
        fmt.eprintln("Accept error:", accept_err)
        return
    }
    
    fmt.println("New connection from:", client_addr)
    // Read handshake
    buffer: [4096]byte
    n, err := net.recv_tcp(client_socket, buffer[:])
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
    bytes_sent, send_err := net.send_tcp(client_socket, transmute([]byte)response)
    if send_err != net.TCP_Send_Error.None {
        fmt.println("Failed to send:", send_err)
        return
    }

    if bytes_sent == 0 {
        fmt.println("Nothing sent!")
        return
    }

    // Add new client to epoll
    event : linux.EPoll_Event = {
        events = {.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)client_socket}
    }
    error := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)client_socket, &event)
    if error != linux.Errno.NONE {
        fmt.eprintfln("Couldn't add %v to epoll list", client_addr)
        return
    }

    sockets[client_socket] = {}

    fmt.println("✓ WebSocket connected!")
}

handle_client :: proc(epoll_fd: linux.Fd, socket: net.TCP_Socket) {
    
    // Read handshake
    buffer: [4096]byte
    n, err := net.recv_tcp(socket, buffer[:])
    if err != nil || n == 0 {
        fmt.println("Client disconnected")
        net.close(socket)
        delete_key(&sockets, socket)
        linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.DEL, cast(linux.Fd)(socket), nil)
        return
    }
    
    frame, consumed, ok := websocket.parse_frame(buffer[:n])
    if !ok {
        fmt.println("Failed to parse frame")
        return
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