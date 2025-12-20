package signaling

import "core:strings"

SDP_Info :: struct {
    session_id: u64,       // rand.uint64()
    audio_port: uint,       // Client's audio port (e.g., 50000)
    video_port: uint,       // Client's video port (e.g., 50002)
}

generate_offer_sdp :: proc(buffer: []byte, info: SDP_Info) -> string {
    sdp := strings.builder_from_slice(buffer)
    strings.write_string(&sdp, "v=0\r\no=- ")
    strings.write_u64(&sdp, info.session_id)
    strings.write_string(&sdp, " 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio ")
    strings.write_uint(&sdp, info.audio_port)
    strings.write_string(&sdp, " UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\na=rtpmap:111 opus/48000/2\r\nm=video ")
    strings.write_uint(&sdp, info.video_port)
    strings.write_string(&sdp, " UDP/TLS/RTP/SAVPF 96\r\nc=IN IP4 0.0.0.0\r\na=rtpmap:96 VP8/90000\r\n")
    return strings.to_string(sdp)
}