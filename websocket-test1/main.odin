package main

import "core:strings"
import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:sys/linux"
import "websocket"

Message :: struct {
    type : string,
    room_id : string,
    user_id : string,
}

UDP_endpoint : net.Endpoint

main :: proc() {
    if len(os.args) < 2 {
        fmt.println("Usage: client <user_id>")
        os.exit(1)
    }
    user_id := os.args[1]
    room_id := "test-room-guid-12345678901234567890"  // Same for both

    endpoint := net.Endpoint{
    address = net.IP4_Loopback,
    port = 8000,
    }

    socket, err := net.dial_tcp(endpoint)
    if err != nil {
        fmt.eprintln("Failed to connect:", err)
        os.exit(1)
    }
    defer net.close(socket)

    fmt.println("Connected to server!")

    websocket.send_handshake(socket)
    websocket.receive_handshake(socket)

    // Build JSON message
    join_msg : Message = {"Join", room_id, user_id}

    json_data, err_2 := json.marshal(
        join_msg, 
        {
            // Adds indentation etc
            pretty         = true,
            // Output enum member names instead of numeric value.
            use_enum_names = true,
        }
	)

    if err_2 == nil {
		frame := websocket.encode_frame(json_data, .Text)
        defer delete(frame)
        // Send it
        net.send_tcp(socket, frame)
        fmt.println("Sent Join message")
	}

    epoll_fd, _ := linux.epoll_create1({linux.EPoll_Flags_Bits.FDCLOEXEC})

    event : linux.EPoll_Event = {
        events = {linux.EPoll_Event_Kind.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)socket}
    }
    
    // TODO: Add listener socket to epoll
    // (We want to know when new clients connect)
    error_TCP := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)socket, &event)
    if error_TCP == linux.Errno.NONE {
        for {
            // TODO: Wait for events
            event : linux.EPoll_Event
            num_events, _ := linux.epoll_wait(epoll_fd, &event, 1, -1)
            
            buffer: [4096]byte
            n, err := net.recv_tcp(socket, buffer[:])
            if err != nil || n == 0 {
                fmt.println("Errored frame")
            } else {
                frame, consumed, ok := websocket.parse_frame(buffer[:n])
                if !ok {
                    fmt.println("Failed to parse frame")
                } else {
                    accept_message : struct {type : string, UDP_endpoint : net.Endpoint}
                    err_3 := json.unmarshal(frame.payload, &accept_message, allocator = context.temp_allocator)
                    if err_3 == nil && accept_message.type == "udp_connected" && accept_message.UDP_endpoint != {} {
                        UDP_endpoint = accept_message.UDP_endpoint
                        free_all(context.temp_allocator)
                        break
                    }
                }
            }
            
            
        }
    } else {
        fmt.println("Failed to listen to TCP socket")
    }
}
