package main

import "core:crypto/hash"
import "core:encoding/hex"
import "core:crypto/hmac"
import "core:crypto"
import "core:time"
import "core:strings"
import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:sys/linux"
import "websocket"
import "signaling"
import "protocol"

user_info :: struct {
    TCP_socket: net.TCP_Socket,
    sdps : [dynamic]string,
    ICE_candidates : [dynamic]string,
    UDP_addr : net.Endpoint,
    UDP_secret: [32]u8,
    authenticated: bool,
    udp_last_seen: time.Time,
}

SESSION_TIMEOUT :: 30 * time.Second
ACCEPTABLE_UDP_GAP :: 100

UDP_secret_msg :: struct {
        type:   string,
        secret: string,
}

room_users :: map[string] ^user_info

rooms: map[string] room_users

// online_users: map[string]net.TCP_Socket

TCP_socket_info :: struct {
    TCP_addr: net.Endpoint,
    user_id: string,
    room_id: string
}

TCP_sockets : map[net.TCP_Socket] ^TCP_socket_info

UDP_endpoint_info :: struct {
    user_id: string,
    room_id: string,
    last_seq_num: u32,
}

UDP_endpoints : map[net.Endpoint] ^UDP_endpoint_info

UDP_rate_limits : map[net.Endpoint] int

MAX_TCP_PAYLOAD_SIZE :: 2048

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
            if time.diff(time_tracker, time.now()) >  time.Second {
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
    buffer: [MAX_TCP_PAYLOAD_SIZE]byte
    slice := buffer[:]

    n, err := net.recv_tcp(socket, buffer[:])
    if err != nil || n == 0 {
        fmt.println("Client disconnected")
        connection_cleanup(epoll_fd, socket)
        return
    } else if err == net.TCP_Recv_Error.Insufficient_Resources {
        fmt.println("Bad request")
        connection_cleanup(epoll_fd, socket)
        return
    }

    tracker : int

    for tracker < n {
        frame, consumed, ok := websocket.parse_frame(buffer[tracker:n])
        if !ok {
            fmt.println("Failed to parse frame")
            return
        }
        tracker += consumed

        handle_message(epoll_fd, socket, frame)
    }
}
    

handle_message :: proc(epoll_fd: linux.Fd, socket: net.TCP_Socket, frame: websocket.Frame) {

    #partial switch frame.opcode {
    case .Text:
        current_socket := TCP_sockets[socket]

        if current_socket == nil {
            return
        }

        message_union : signaling.Message_Union

        is_valid := signaling.parse_message(frame.payload, &message_union)
        if is_valid {
            switch message in message_union {
                case signaling.Join_Message:            
                    if current_socket^.room_id != "" || current_socket^.user_id != "" {
                        connection_cleanup(epoll_fd, socket)
                        return
                    }

                    current_socket^.room_id = message.room_id
                    current_socket^.user_id = message.user_id

                    user_pointer := new(user_info)
                    user_pointer^.TCP_socket = socket
                    user_pointer^.sdps = make([dynamic]string)
                    user_pointer^.ICE_candidates = make([dynamic]string)
                    user_pointer.udp_last_seen = time.now()
                    crypto.rand_bytes(user_pointer.UDP_secret)

                    udp_secret_msg := UDP_secret_msg {
                        type = "udp_secret",
                        secret = hex.encode(user_pointer.UDP_secret, context.temp_allocator),
                    }

                    json_payload, err := json.marshal(udp_secret_msg, {pretty = true}, context.temp_allocator)
                    if err == nil {
                        frame := websocket.encode_frame(json_payload, websocket.Opcode.Text, context.temp_allocator)
                        net.send_tcp(socket, frame)
                    }

                    room := rooms[message.room_id]
                    previous_session := room[message.user_id]

                    if previous_session != nil {
                        connection_cleanup(epoll_fd, previous_session^.TCP_socket)
                        fmt.println("Old session cleaned up.")
                    }


                    for user, user_info in room {
                        // fmt.println("\n\nCached data of:", user, "\nsdp:", user_info.sdps[:], "\nICE:", user_info.ICE_candidates[:], "\n\n")

                        for sdp in user_info.sdps {
                            answer : signaling.Answer_Message = {
                                type = "Answer",
                                from = user,
                                sdp = sdp,
                            }

                            // fmt.println ("\n\nPrepared cache:\n", answer, "\n\n")

                            json_payload, error := json.marshal(
                                answer,
                                {
                                    // Adds indentation etc
                                    pretty = true,
                                    // Output enum member names instead of numeric value.
                                    use_enum_names = true,
                                },
                                context.temp_allocator
                            )
                            if error != nil {
                                fmt.println("Cached sdp", error)
                            }
                            encoded_frame := websocket.encode_frame(json_payload, websocket.Opcode.Text, context.temp_allocator)
                            net.send_tcp(socket, encoded_frame)
                            fmt.printfln("Sent cached %v to %v", answer, message.user_id)
                            // time.sleep(10 * time.Second)
                        }

                        for ICE_candidate in user_info.ICE_candidates {
                            answer : signaling.Forwarded_ICE_Candidate = {
                                type = "ICE_Candidate",
                                from = user,
                                candidate = ICE_candidate,
                            }

                            // fmt.println ("\n\nPrepared cache:\n", answer, "\n\n")

                            json_payload, error := json.marshal(
                                answer,
                                {
                                    // Adds indentation etc
                                    pretty = true,
                                    // Output enum member names instead of numeric value.
                                    use_enum_names = true,
                                },
                                context.temp_allocator
                            )

                            if error != nil {
                                fmt.println("Cached ICE_Candidate", error)
                            }
                            encoded_frame := websocket.encode_frame(json_payload, websocket.Opcode.Text, context.temp_allocator)
                            net.send_tcp(socket, encoded_frame)
                            fmt.printfln("Sent cached %v to %v", answer, message.user_id)
                            // time.sleep(10 * time.Second)
                        }

                    }

                    room[message.user_id] = user_pointer
                    rooms[message.room_id] = room
                    
                    // fmt.println("Message:", message)
                    // fmt.println("Rooms:", rooms)
                    // fmt.println("Room:", room)
                    // fmt.println("Room:", rooms[message.room_id])
                    // fmt.println("User:", room[message.user_id]^)
                    // fmt.println("Sockets:", TCP_sockets)

                case signaling.Offer_Message:
                    if message.is_room {
                        room := rooms[message.to]
                        current_user := current_socket^.user_id
                        current_user_info := room[current_user]

                        answer : signaling.Answer_Message = {
                            type = "Answer",
                            from = current_user,
                            sdp = message.sdp,
                        }

                        // fmt.println ("\n\nPrepared:\n", answer, "\n\n")

                        for user, user_info in room {
                            if user != current_user {
                                json_payload, error := json.marshal(
                                    answer,
                                    {
                                        // Adds indentation etc
                                        pretty = true,
                                        // Output enum member names instead of numeric value.
                                        use_enum_names = true,
                                    },
                                    context.temp_allocator,
                                )
                                if error != nil {
                                    fmt.println("Answer:", error)
                                }
                                encoded_frame := websocket.encode_frame(json_payload, websocket.Opcode.Text, context.temp_allocator)
                                net.send_tcp(user_info^.TCP_socket, encoded_frame)
                                fmt.printfln("Forwarded %v to %v", answer, user)
                                // time.sleep(10 * time.Second)
                            }
                        }

                        append(&current_user_info^.sdps, message.sdp)
                    }

                case signaling.ICE_Candidate_Message:
                    if message.is_room {
                        room := rooms[message.to]
                        current_user := current_socket^.user_id
                        current_user_info := room[current_user]

                        answer : signaling.Forwarded_ICE_Candidate = {
                            type = "ICE_Candidate",
                            from = current_user,
                            candidate = message.candidate,
                        }

                        // fmt.println ("\n\nPrepared:\n", answer, "\n\n")

                        for user, user_info in room {
                            if user != current_user {
                                json_payload, error := json.marshal(
                                    answer,
                                    {
                                        // Adds indentation etc
                                        pretty = true,
                                        // Output enum member names instead of numeric value.
                                        use_enum_names = true,
                                    },
                                    context.temp_allocator
                                )
                                if error != nil {
                                    fmt.println("ICE_Candidate:", error)
                                }
                                encoded_frame := websocket.encode_frame(json_payload, websocket.Opcode.Text, context.temp_allocator)
                                net.send_tcp(user_info^.TCP_socket, encoded_frame)
                                fmt.printfln("Forwarded %v to %v", answer, user)
                                // time.sleep(10 * time.Second)
                            }
                        }
                        append(&current_user_info^.ICE_candidates, message.candidate)
                    }
            }
            
        } else {
            connection_cleanup(epoll_fd, socket)
            fmt.println("Bad TCP Message")
        }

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

        if user_pointer != nil {
            UDP_addr := user_pointer^.UDP_addr

            for sdp in user_pointer^.sdps{
                delete(sdp)
            }

            delete(user_pointer^.sdps)

            for ICE_candidate in user_pointer^.ICE_candidates{
                delete(ICE_candidate)
            }

            delete(user_pointer^.ICE_candidates)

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
    }

    linux.epoll_ctl(epoll_fd, linux.EPoll_Ctl_Opcode.DEL, cast(linux.Fd)(socket), nil)
    fmt.println("All cleaned up!")
}

handle_udp_packet :: proc(epoll_fd: linux.Fd, UDP_socket: net.UDP_Socket) {
    buffer: [2048]byte

    n, UDP_endpoint, error := net.recv_udp(UDP_socket, buffer[:])
    UDP_endpoint_pointer := UDP_endpoints[UDP_endpoint]

    if error != .None || n == 0 {
        fmt.println(error)
        return
    }

    string_buffer := buffer[:n]

    UDP_rate_limit := UDP_rate_limits[UDP_endpoint]
    UDP_rate_limit += 1
    UDP_rate_limits[UDP_endpoint] = UDP_rate_limit

    // Max 60 packets per second
    if UDP_rate_limit > 60 {
        fmt.printfln("Rate limit exceeded for %v", UDP_endpoint)
        return
    }

    fmt.printfln("Received UDP packet: %d bytes from %v", n, UDP_endpoint)

    msg_type, type_ok := protocol.parse_message_type(string_buffer)
    if !type_ok {
        fmt.printfln("Invalid message type from %v", UDP_endpoint)
        return
    }

    switch msg_type {
        case .Register:
            user_id, room_id, received_hmac, is_valid := protocol.parse_register(buffer[:n])

            if !is_valid {
                fmt.println("✗ Failed to parse register packet")
                return
            }

            // fmt.println(room_id, user_id)
            room := rooms[room_id]
            user_pointer := room[user_id]

            fmt.printfln("Register from %v: user=%s, room=%s", UDP_endpoint, user_id, room_id)

            if user_pointer == nil || !user_pointer^.authenticated {
                fmt.printfln("✗ User %s not authenticated", user_id)
                delete(room_id)
                delete(user_id)
                return
            }

            if time.diff(user_pointer^.udp_last_seen, time.now()) > SESSION_TIMEOUT {
                fmt.println("Session timed out")
                connection_cleanup(epoll_fd, user_pointer^.TCP_socket)
                return
            }

            // Compute expected HMAC
            expected_hmac: [32]u8
            hmac.sum(hash.Algorithm.SHA256,
                key = user_pointer^.UDP_secret[:],
                msg = buffer[1:33],
                dst = expected_hmac[:],
            )

            if !constant_time_compare(received_hmac, expected_hmac[:]) {
                fmt.printfln("✗ Invalid HMAC from %v", UDP_endpoint)
                return
            }

            fmt.println("✓ HMAC validated")
            
            if UDP_endpoint_pointer == nil {
                // fmt.println("failed in UDP_endpoint_pointer")
                UDP_endpoint_pointer = new(UDP_endpoint_info)
                UDP_endpoints[UDP_endpoint] = UDP_endpoint_pointer
            } else {
                if room_id == "" {
                    fmt.println("room_id was the culprit")
                }
                if user_id == "" {
                    fmt.println("user_id was the culprit")
                }
                delete(UDP_endpoint_pointer^.room_id)
                delete(UDP_endpoint_pointer^.user_id)
            }
            UDP_endpoint_pointer^ = {
                user_id = user_id,
                room_id = room_id,
            }

            user_pointer^.UDP_addr = UDP_endpoint
            user_pointer.udp_last_seen = time.now()

            // IMPORTANT: Invalidate secret to prevent replay attacks
            crypto.rand_bytes(user_pointer^.UDP_secret[:])
            
            // Send ACK (echo the register packet)
            net.send_udp(UDP_socket, string_buffer, UDP_endpoint)
            
            fmt.printfln("✓ UDP registered for user %s from %v", user_id, UDP_endpoint)

            // Add these debug prints:
            // fmt.println("Rooms:", rooms)
            // fmt.printfln("UDP user_id: '%s' (len=%d)", UDP_endpoint_pointer^.user_id, len(UDP_endpoint_pointer^.user_id))
            // fmt.printfln("UDP room_id: '%s' (len=%d)", UDP_endpoint_pointer^.room_id, len(UDP_endpoint_pointer^.room_id))
            // fmt.printfln("Looking in room: %v", rooms[UDP_endpoint_pointer^.room_id])
            // fmt.printfln("Looking for user: %v", rooms[UDP_endpoint_pointer^.room_id][UDP_endpoint_pointer^.user_id])
            // fmt.printfln("User info: %v", rooms[UDP_endpoint_pointer^.room_id][UDP_endpoint_pointer^.user_id]^)

            // builder := strings.builder_from_slice(string_buffer)
            // reply : struct {type : string, UDP_endpoint : net.Endpoint} = {"udp_connected", UDP_endpoint}
            // json.marshal_to_builder(
            //     &builder,
            //     reply,
            //     &{
            //         // Adds indentation etc
            //         pretty = true,
            //         // Output enum member names instead of numeric value.
            //         use_enum_names = true,
            //     }
            // )
            // fmt.println(reply)
            // frame := websocket.encode_frame(builder.buf[:], .Text)
            // defer delete(frame)
            // fmt.println(user_pointer^.TCP_socket)
            // net.send_tcp(user_pointer^.TCP_socket, frame)
            // fmt.println(frame)
        

        case .Media:
            if UDP_endpoint_pointer == nil {
                fmt.printfln("Media from unregistered endpoint: %v", UDP_endpoint)
                return
            }

            room := rooms[UDP_endpoint_pointer^.room_id]
            current_user_session := room[UDP_endpoint_pointer^.user_id]

            if current_user_session == nil || !current_user_session^.authenticated {
                fmt.printfln("Media from unauthenticated user")
                return
            }

            if time.diff(current_user_session^.udp_last_seen, time.now()) > SESSION_TIMEOUT {
                fmt.println("Session timed out")
                connection_cleanup(epoll_fd, current_user_session^.TCP_socket)
                return
            }

            seq_num, payload, ok := protocol.parse_media(string_buffer)
            if !ok {
                fmt.println("Failed to parse media packet")
                return
            }

            if UDP_endpoint_pointer^.last_seq_num > 0 {  // Not first packet
                gap := i64(seq_num) - i64(UDP_endpoint_pointer^.last_seq_num)
                
                if gap < 0 && -gap < ACCEPTABLE_UDP_GAP {
                    // Way too old - likely replay attack
                    fmt.printfln("Rejecting old packet: seq=%d (expected around %d)", seq_num, UDP_endpoint_pointer^.last_seq_num)
                    return
                }
                
                if gap > ACCEPTABLE_UDP_GAP || -gap > ACCEPTABLE_UDP_GAP {
                    // Suspiciously far ahead or far back - possible attack
                    fmt.printfln("Rejecting suspicious packet: seq=%d (expected around %d)", seq_num, UDP_endpoint_pointer^.last_seq_num)
                    return
                }
                
                // Within acceptable range - update last_seq to highest seen
                if seq_num > UDP_endpoint_pointer^.last_seq_num {
                   UDP_endpoint_pointer^.last_seq_num = seq_num
                }
            } else {
                // First packet from this endpoint
                UDP_endpoint_pointer^.last_seq_num = seq_num
            }
            
            current_user_session^.udp_last_seen = time.now()

            forwarded := 0
            for user, user_info in room {
                if user != UDP_endpoint_pointer^.user_id && user_info^.UDP_addr != {} {
                    net.send_udp(UDP_socket, string_buffer, user_info.UDP_addr)
                    forwarded += 1
                }
            }

            if forwarded > 0 {
                fmt.printfln("Forwarded media from %s to %d peers (%d bytes)", UDP_endpoint_pointer^.user_id, forwarded, len(payload))
            }
            

        case .Keepalive:
            if UDP_endpoint_pointer == nil {
                fmt.printfln("Media from unregistered endpoint: %v", UDP_endpoint)
                return
            }

            room := rooms[UDP_endpoint_pointer^.room_id]
            current_user_session := room[UDP_endpoint_pointer^.user_id]

            if current_user_session == nil || !current_user_session^.authenticated {
                fmt.printfln("Media from unauthenticated user")
                return
            }

            if time.diff(current_user_session^.udp_last_seen, time.now()) > SESSION_TIMEOUT {
                fmt.println("Session timed out")
                connection_cleanup(epoll_fd, current_user_session^.TCP_socket)
                return
            }

            seq_num, payload, ok := protocol.parse_media(string_buffer)
            if !ok {
                fmt.println("Failed to parse keep alive packet")
                return
            }

            if UDP_endpoint_pointer^.last_seq_num > 0 {  // Not first packet
                gap := i64(seq_num) - i64(UDP_endpoint_pointer^.last_seq_num)
                
                if gap < 0 && -gap < ACCEPTABLE_UDP_GAP {
                    // Way too old - likely replay attack
                    fmt.printfln("Rejecting old packet: seq=%d (expected around %d)", seq_num, UDP_endpoint_pointer^.last_seq_num)
                    return
                }
                
                if gap > ACCEPTABLE_UDP_GAP || -gap > ACCEPTABLE_UDP_GAP {
                    // Suspiciously far ahead or far back - possible attack
                    fmt.printfln("Rejecting suspicious packet: seq=%d (expected around %d)", seq_num, UDP_endpoint_pointer^.last_seq_num)
                    return
                }
                
                // Within acceptable range - update last_seq to highest seen
                if seq_num > UDP_endpoint_pointer^.last_seq_num {
                   UDP_endpoint_pointer^.last_seq_num = seq_num
                }
            } else {
                // First packet from this endpoint
                UDP_endpoint_pointer^.last_seq_num = seq_num
            }
            
            current_user_session^.udp_last_seen = time.now()

            fmt.printfln("Keepalive from %s (seq=%d)", UDP_endpoint_pointer^.user_id, seq_num)
            
            net.send_udp(UDP_socket, string_buffer, UDP_endpoint)
    }
}

// Constant-time comparison (CRITICAL for security)
constant_time_compare :: proc(a, b: []byte) -> bool {
    if len(a) != len(b) {
        return false
    }
    
    result : u8
    for i in 0..<len(a) {
        result |= a[i] ~ b[i]
    }
    
    return result == 0
}
