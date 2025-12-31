package signaling

import "core:fmt"
import "core:strings"
import "core:encoding/json"
import "core:net"

Join_Message :: struct {
    room_id: string,
    user_id: string,
}

Offer_Message :: struct {
    to: string,
    is_room: bool,
    sdp: string,
}

ICE_Candidate_Message :: struct {
    to: string,
    is_room: bool,
    candidate: string,
}

Auth_Message :: struct {
    token: string,
}

Message_Union :: union {
    Join_Message,
    Offer_Message,
    ICE_Candidate_Message,
    Auth_Message,
}

Answer_Message :: struct {
    type: string,
    from: string,
    sdp: string,
}

Forwarded_ICE_Candidate :: struct {
    type : string,
    from : string,
    candidate: string,
}

UUID_LENGTH :: 36
MAX_SDP_LENGTH :: 1024
MAX_CANDIDATE_LENGTH :: 256

parse_message :: proc(payload: []byte, message: ^Message_Union) -> (is_valid: bool) {

    value, error := json.parse(payload, allocator = context.temp_allocator)
    
    if error == json.Error.None {
        object, is_object := value.(json.Object)

        if is_object {
            type, is_type := object["type"].(json.String)
            if is_type {
              switch type {
                case "Auth":
                    token, token_success := object["token"].(json.String)
                    
                    if !token_success {
                        fmt.println("token parsing failure")
                        return false
                    }
                    
                    message^ = Auth_Message {
                        token = strings.clone(token),
                    }
                
                case "Join":
                    room_id, room_id_success := object["room_id"].(json.String)
                    user_id, user_id_success := object["user_id"].(json.String)

                    if !room_id_success {
                        fmt.println("room_id parsing failure")
                    }

                    if !user_id_success {
                        fmt.println("user_id parsing failure")
                    }

                    room_id_success &&= len(room_id) == UUID_LENGTH
                    user_id_success &&= len(user_id) == UUID_LENGTH

                    if room_id_success && user_id_success {
                        message^ = Join_Message {
                            room_id = strings.clone(room_id),
                            user_id = user_id,
                        }
                    } else if !room_id_success {
                        fmt.println("Bad join room id")
                        return false
                    } else {
                        fmt.println("Bad join user id")
                        return false
                    }
                    
                case "Offer":
                    to, to_success := object["to"].(json.String)
                    is_room, is_room_success := object["is_room"].(json.Boolean)
                    sdp, sdp_success := object["sdp"].(json.String)

                    if !to_success {
                        fmt.println("to parsing failure")
                    }
                    if !is_room_success {
                        fmt.println("is_room parsing failure")
                    }
                    if !sdp_success {
                        fmt.println("sdp parsing failure")
                    }

                    to_success &&= len(to) == UUID_LENGTH
                    sdp_success &&= len(sdp) <= MAX_SDP_LENGTH

                    if to_success && is_room_success && sdp_success {
                        message^ = Offer_Message {
                            to = strings.clone(to),
                            is_room = is_room,
                            sdp = strings.clone(sdp),
                        }
                    } else {
                        return false
                    }

                case "ICE_Candidate":
                    to, to_success := object["to"].(json.String)
                    is_room, is_room_success := object["is_room"].(json.Boolean)
                    candidate, candidate_success := object["candidate"].(json.String)

                    if candidate == "" {
                        fmt.println("Empty candidate")
                    }

                    if !to_success {
                        fmt.println("to parsing failure")
                    }
                    if !is_room_success {
                        fmt.println("is_room parsing failure")
                    }
                    if !candidate_success {
                        fmt.println("candidate parsing failure")
                    }

                    to_success &&= len(to) == UUID_LENGTH
                    candidate_success &&= len(candidate) <= MAX_CANDIDATE_LENGTH

                    if to_success && is_room_success && candidate_success {    
                        message^ = ICE_Candidate_Message {
                            to = strings.clone(to),
                            is_room = is_room,
                            candidate = strings.clone(candidate),
                        }
                    } else {
                        return false
                    }
              }
              return true
            } else {
                fmt.println("No type field")
                return false
            }
        } else {
            fmt.println("Not an object")
            return false
        }
    } else {
        fmt.println("Error when parsing JSON:", error)
        return false
    }
}