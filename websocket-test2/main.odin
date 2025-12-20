package main

import "core:strings"
import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:os"
import "core:sys/linux"
import "websocket"

Join_Message :: struct {
    type: string,
    room_id: string,
    user_id: string,
}

Offer_Message :: struct {
    type: string,
    to: string,
    is_room: bool,
    sdp: string,
}

ICE_Candidate_Message :: struct {
    type: string,
    to: string,
    is_room: bool,
    candidate: string,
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

    buffer: [4096]byte
    builder:= strings.builder_from_slice(buffer[:])
    join_msg : Join_Message = {
        type = "Join",
        room_id = room_id,
        user_id = user_id,
    }
    
    err_1 := json.marshal_to_builder(
        &builder,
        join_msg, 
        &{
            // Adds indentation etc
            pretty         = true,
            // Output enum member names instead of numeric value.
            use_enum_names = true,
        }
	)
    

    if err_1 == nil {
		frame_1 := websocket.encode_frame(transmute([]byte)strings.to_string(builder), .Text)
        defer delete(frame_1)
        // Send it
        net.send_tcp(socket, frame_1)
        fmt.println("Sent Join message")
	}

    strings.builder_reset(&builder)
    
    offer_msg := Offer_Message {
        type = "Offer",
        to = room_id,
        is_room = true,
        sdp = "<generated-sdp>",
    }

        err_2 := json.marshal_to_builder(
        &builder,
        offer_msg, 
        &{
            // Adds indentation etc
            pretty         = true,
            // Output enum member names instead of numeric value.
            use_enum_names = true,
        }
	)
    

    if err_2 == nil {
		frame_2 := websocket.encode_frame(transmute([]byte)strings.to_string(builder), .Text)
        defer delete(frame_2)
        // Send it
        net.send_tcp(socket, frame_2)
        fmt.println("Sent offer message")
	}

    strings.builder_reset(&builder)
    
    ICE_msg := ICE_Candidate_Message {
        type = "ICE_Candidate",
        to = room_id,
        is_room = true,
        candidate = "<generated-candidate>"
    }

    err_3 := json.marshal_to_builder(
        &builder,
        ICE_msg, 
        &{
            // Adds indentation etc
            pretty         = true,
            // Output enum member names instead of numeric value.
            use_enum_names = true,
        }
	)

    if err_3 == nil {
		frame_3 := websocket.encode_frame(transmute([]byte)strings.to_string(builder), .Text)
        defer delete(frame_3)
        // Send it
        net.send_tcp(socket, frame_3)
        fmt.println("Sent ICE message")
	}

    for {
        raw_msg, err_4 := net.recv_tcp(socket, buffer[:])
        if err_4 == net.TCP_Recv_Error.None{
            frame, ok := websocket.parse_frame(buffer[:raw_msg])
            if ok {
                fmt.println("Received:", frame.payload)
            }
        }
    }
}