package main

import "core:time"
import "core:strings"
import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:sys/linux"
import "websocket"

Message :: struct {
    type: string,
    room_id: string,
    user_id: string,
}

user_info :: struct {
    TCP_socket: net.TCP_Socket,
    UDP_addr : net.Endpoint
}

room_users :: map[string] ^user_info

rooms: map[string] room_users

TCP_socket_info :: struct {
    TCP_addr: net.Endpoint,
    user_id: string,
    room_id: string
}

TCP_sockets : map[net.TCP_Socket] ^TCP_socket_info

UDP_endpoint_info :: struct {
    user_id: string,
    room_id: string
}

UDP_endpoints : map[net.Endpoint] ^UDP_endpoint_info

UDP_rate_limits : map[net.Endpoint] int

main :: proc() {
    TCP_endpoint := net.Endpoint{
        address = net.IP4_Loopback,
        port = 8000,
    }
   
    listener, err_TCP := net.listen_tcp(TCP_endpoint)
    if err_TCP != nil {
        fmt.eprintln("Failed to listen to TCP:", err_TCP)
        os.exit(1)
    }
    defer net.close(listener)

    listener_pointer := new(TCP_socket_info)
    listener_pointer^.TCP_addr = TCP_endpoint
    listener_pointer^.user_id = fmt.aprint("listener")

    TCP_sockets[listener] = listener_pointer
    
    UDP_endpoint := net.Endpoint{
        address = net.IP4_Loopback,
        port = 9000,
    }
    
    UDP_socket, err_UDP := net.make_bound_udp_socket(UDP_endpoint.address, UDP_endpoint.port)
    if err_UDP != nil {
        fmt.eprintln("Failed to listen to UDP:", err_UDP)
        os.exit(2)
    }

    fmt.printfln("UDP server listening on address %v", UDP_endpoint)
    
    // TODO: Create epoll instance
    epoll_fd, _ := linux.epoll_create1({linux.EPoll_Flags_Bits.FDCLOEXEC})

    tcp_event : linux.EPoll_Event = {
        events = {linux.EPoll_Event_Kind.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)listener}
    }

    udp_event : linux.EPoll_Event = {
        events = {linux.EPoll_Event_Kind.IN},
        data = linux.EPoll_Data{fd = cast(linux.Fd)UDP_socket}
    }

    
    // TODO: Add listener socket to epoll
    // (We want to know when new clients connect)
    error_TCP := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)listener, &tcp_event)
    error_UDP := linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.ADD, cast(linux.Fd)UDP_socket, &udp_event)    
    
    fmt.printfln("WebSocket server listening on port %d", TCP_endpoint.port)

    time_tracker := time.now()

    if error_TCP == linux.Errno.NONE && error_UDP == linux.Errno.NONE {
        for {
            // TODO: Wait for events
            events := make([]linux.EPoll_Event, len(TCP_sockets), context.temp_allocator)
            num_events, _ := linux.epoll_wait(epoll_fd, &events[0], cast(i32)len(TCP_sockets), -1)
            
            // TODO: Loop through ready events
            for i in 0..<num_events {

                // TODO: Check if it's the listener (new client)
                if cast(net.UDP_Socket)events[i].data.fd == UDP_socket {
                    handle_udp_packet(epoll_fd, UDP_socket)
                } else if cast(net.TCP_Socket)events[i].data.fd == listener {
                    accept_client(epoll_fd, listener)
                } else {
                    // Existing client has data
                    // Read and process
                    handle_client(epoll_fd, cast(net.TCP_Socket)events[i].data.fd)
                }
            }
            if time.diff(time_tracker, time.now()) > time.Second {
                free_all(context.temp_allocator)
                clear(&UDP_rate_limits)
                time_tracker = time.now()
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

    client_pointer := new(TCP_socket_info)
    client_pointer^.TCP_addr = client_addr
    TCP_sockets[client_socket] = client_pointer

    fmt.println("✓ WebSocket connected!")
}

handle_client :: proc(epoll_fd: linux.Fd, socket: net.TCP_Socket) {
    
    // Read handshake
    buffer: [4096]byte
    n, err := net.recv_tcp(socket, buffer[:])
    if err != nil || n == 0 {
        fmt.println("Client disconnected")
        connection_cleanup(epoll_fd, socket)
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
        message : Message
        is_valid := parse_JSON(frame.payload, &message)
        if is_valid && message.type == "Join" {

            current_socket := TCP_sockets[socket]
            
            if current_socket != nil {
                if current_socket^.room_id != "" || current_socket^.user_id != "" {
                    connection_cleanup(epoll_fd, socket)
                }

                current_socket^.room_id = message.room_id
                current_socket^.user_id = message.user_id

                user_pointer := new(user_info)
                user_pointer^.TCP_socket = socket

                room := rooms[message.room_id]
                room[message.user_id] = user_pointer
                rooms[message.room_id] = room

                fmt.println("Message:", message)
                fmt.println("Rooms:", rooms)
                fmt.println("Room:", room)
                fmt.println("Room:", rooms[message.room_id])
                fmt.println("User:", room[message.user_id]^)
                fmt.println("Sockets:", TCP_sockets)
            }
        } else {
            connection_cleanup(epoll_fd, socket)
            fmt.println("Bad TCP Message")
        }
        delete(message.type)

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

connection_cleanup :: proc(epoll_fd: linux.Fd, socket: net.TCP_Socket) {
    net.close(socket)
    TCP_pointer := TCP_sockets[socket]
    room_id := TCP_pointer^.room_id
    user_id := TCP_pointer^.user_id

    free(TCP_pointer)
    delete_key(&TCP_sockets, socket)

    if room_id != "" {
        room_users_map := rooms[room_id]
        user_pointer := room_users_map[user_id]

        UDP_addr := user_pointer^.UDP_addr

        free(user_pointer)
        delete_key(&room_users_map, user_id)

        if len(room_users_map) == 0 {
            delete(room_users_map)
            delete_key(&rooms, room_id)
        }
        

        UDP_info := UDP_endpoints[UDP_addr]

        if UDP_info != nil {
            delete_key(&UDP_endpoints, UDP_addr)
            delete(UDP_info.room_id)
            delete(UDP_info.user_id)
            free(UDP_info)
        }
    }

    linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.DEL, cast(linux.Fd)(socket), nil)
    fmt.println("All cleaned up!")
}

parse_JSON :: proc(payload: []byte, message: ^Message) -> (is_valid: bool) {    
    value, error := json.parse(payload, allocator = context.temp_allocator)
    
    if error == json.Error.None {
        object, is_object := value.(json.Object)

        if is_object && len(object) == 3 { 
            type, is_type := object["type"].(json.String)
            room_id, is_room_id := object["room_id"].(json.String)
            user_id, is_user_id := object["user_id"].(json.String)
            is_not_empty := type != "" && room_id != "" && user_id != ""

            if is_type && is_room_id && is_user_id && is_not_empty {
                message^ = {
                    type = strings.clone(type),
                    room_id = strings.clone(room_id),
                    user_id = strings.clone(user_id),
                }
                return true
            } else {
                fmt.println("Is invalid.")
            }
        } else {
            fmt.println("Is incomplete.")
        }
    } else {
        fmt.println(error)
    }

    return false
}

handle_udp_packet :: proc(epoll_fd: linux.Fd, UDP_socket: net.UDP_Socket) {
    buffer: [2048]byte
    string_buffer := buffer[:]

    n, UDP_endpoint, error := net.recv_udp(UDP_socket, string_buffer)
    UDP_endpoint_pointer := UDP_endpoints[UDP_endpoint]

    UDP_rate_limit := UDP_rate_limits[UDP_endpoint]
    UDP_rate_limit += 1
    UDP_rate_limits[UDP_endpoint] = UDP_rate_limit

    // Max 60 packets per second
    if UDP_rate_limit > 60 {
        fmt.printfln("Rate limit exceeded for %v", UDP_endpoint)
        return
    }

    fmt.printfln("Received UDP packet: %d bytes from %v", n, UDP_endpoint)

    if error == net.UDP_Recv_Error.None && n > 0 {
        if buffer[0] == 0 {
            if UDP_endpoint_pointer != nil {
                room := rooms[UDP_endpoint_pointer^.room_id]

                for user, user_info in room {
                    if user != UDP_endpoint_pointer^.user_id {
                        net.send_udp(UDP_socket, buffer[1:n], user_info.UDP_addr)
                    }
                }
            }
        } else if n == 73 {
            if UDP_endpoint_pointer == nil {
                UDP_endpoint_pointer = new(UDP_endpoint_info)
                UDP_endpoints[UDP_endpoint] = UDP_endpoint_pointer
            } else {
                delete(UDP_endpoint_pointer^.room_id)
                delete(UDP_endpoint_pointer^.user_id)
            }
            
            user_id := strings.clone(string(buffer[1:37]))
            room_id := strings.clone(string(buffer[37:73]))

            user_pointer := rooms[room_id][user_id]
            if user_pointer != nil {
                UDP_endpoint_pointer^ = {
                    user_id = user_id,
                    room_id = room_id,
                }

                // Add these debug prints:
                fmt.println("Rooms:", rooms)
                fmt.printfln("UDP user_id: '%s' (len=%d)", UDP_endpoint_pointer^.user_id, len(UDP_endpoint_pointer^.user_id))
                fmt.printfln("UDP room_id: '%s' (len=%d)", UDP_endpoint_pointer^.room_id, len(UDP_endpoint_pointer^.room_id))
                fmt.printfln("Looking in room: %v", rooms[UDP_endpoint_pointer^.room_id])
                fmt.printfln("Looking for user: %v", rooms[UDP_endpoint_pointer^.room_id][UDP_endpoint_pointer^.user_id])
                fmt.printfln("User info: %v", rooms[UDP_endpoint_pointer^.room_id][UDP_endpoint_pointer^.user_id]^)
                                
                user_pointer^.UDP_addr = UDP_endpoint

                builder := strings.builder_from_slice(string_buffer)
                reply : struct {type : string, UDP_endpoint : net.Endpoint} = {"udp_connected", UDP_endpoint}
                json.marshal_to_builder(
                    &builder,
                    reply,
                    &{
                        // Adds indentation etc
                        pretty = true,
                        // Output enum member names instead of numeric value.
                        use_enum_names = true,
                    }
                )
                fmt.println(reply)
                frame := websocket.encode_frame(builder.buf[:], .Text)
                defer delete(frame)
                fmt.println(user_pointer^.TCP_socket)
                net.send_tcp(user_pointer^.TCP_socket, frame)
                fmt.println(frame)
                return
            } else {
                delete(user_id)
                delete(room_id)
                fmt.println("Bad UDP connection request")
            }
        } else {
            fmt.println("Bad UDP connection request")
        }
    }
}