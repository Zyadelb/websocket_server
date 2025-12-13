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

server_UDP_endpoint := net.Endpoint{
        address = net.IP4_Loopback,
        port = 9000,
}

main :: proc() {
    fmt.printfln("UDP server is on address %v", server_UDP_endpoint)

    if len(os.args) < 2 {
        fmt.println("Usage: client <user_id>")
        os.exit(1)
    }
    user_id := os.args[1]
    room_id := "test-room-guid-123456789012345678901"  // Same for both

    server_TCP_endpoint := net.Endpoint{
    address = net.IP4_Loopback,
    port = 8000,
    }

    socket, err := net.dial_tcp(server_TCP_endpoint)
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


    UDP_socket, error_UDP := net.make_unbound_udp_socket(.IP4)
    epoll_fd, _ := linux.epoll_create1({linux.EPoll_Flags_Bits.FDCLOEXEC})

    event : linux.EPoll_Event = {
        events = {linux.EPoll_Event_Kind.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)socket}
    }
    
    // TODO: Add listener socket to epoll
    // (We want to know when new clients connect)
    error_TCP := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)socket, &event)
    if error_TCP == linux.Errno.NONE && error_UDP == net.Create_Socket_Error.None {
        i := 0
        for {
            buffer: [4096]byte
            buffer[0] = 1  // connection flag
            copy(buffer[1:37], user_id)
            copy(buffer[37:73], room_id)

            // Send it a few times (UDP is unreliable, remember?)
            i += 1
            net.send_udp(UDP_socket, buffer[:73], server_UDP_endpoint)
            //fmt.println("Sent UDP connection packet", i)

            // TODO: Wait for events
            connection_event : linux.EPoll_Event
            num_events, err_3 := linux.epoll_wait(epoll_fd, &connection_event, 1, 100)

            fmt.printfln("epoll returned: num_events=%d, errno=%v", num_events, err_3)
            
            if num_events > 0 && err_3 == linux.Errno.NONE {
                n, err := net.recv_tcp(socket, buffer[:])

                if err != nil || n == 0 {
                    fmt.println("Errored frame")
                } else {
                    frame, consumed, ok := websocket.parse_frame(buffer[:n])
                    if !ok {
                        fmt.println("Failed to parse frame")
                    } else {
                        accept_message : struct {type : string, UDP_endpoint : net.Endpoint}
                        err_4 := json.unmarshal(frame.payload, &accept_message, allocator = context.temp_allocator)
                        if err_4 == nil && accept_message.type == "udp_connected" && accept_message.UDP_endpoint != {} {
                            UDP_endpoint = accept_message.UDP_endpoint
                            free_all(context.temp_allocator)
                            fmt.println("Horaay!")
                            break
                        }
                    }
                }
            }
        }
        buffer : [2048]byte
        for {
                buffer[0] = 0
                message := fmt.bprint(buffer[1:], "Hello all other clients!")
                _, err_5 := net.send_udp(UDP_socket, buffer[:len(message)+1], server_UDP_endpoint)
                n, other_client, err_6 := net.recv_udp(UDP_socket, buffer[:])
                if err_6 == net.UDP_Recv_Error.None && n > 0 {
                    fmt.printfln("%v sent %v", other_client, string(buffer[:n]))
                    buffer[0] = 0
                    message = fmt.bprint(buffer[1:], "I have received your hello!")
                    _, err_6 := net.send_udp(UDP_socket, buffer[:len(message)+1], server_UDP_endpoint)
                    break
                }
        }
    } else {
        fmt.println("Failed to listen to TCP socket")
    }
}
