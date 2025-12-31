// routing.odin
package main

import "core:fmt"
import "core:encoding/json"
import "core:net"
import "core:strings"
import "database"
import "openssl"

// HTTP request parser (simplified)
HTTP_Request :: struct {
    method: string,
    path: string,
    body: string,
}

// Parse simple HTTP request
parse_http_request :: proc(data: string) -> (req: HTTP_Request, ok: bool) {
    lines := strings.split_lines(data, context.temp_allocator)
    if len(lines) == 0 {
        return {}, false
    }
    
    // Parse request line: POST /login HTTP/1.1
    parts := strings.split(lines[0], " ", context.temp_allocator)
    if len(parts) < 3 {
        return {}, false
    }
    
    req.method = parts[0]
    req.path = parts[1]
    
    // Find body (after empty line)
    body_start := -1
    for line, i in lines {
        trimmed := strings.trim_space(line)
        if len(trimmed) == 0 {
            body_start = i + 1
            break
        }
    }
    
    // Extract body
    if body_start > 0 && body_start < len(lines) {
        req.body = strings.trim_space(strings.join(lines[body_start:], "", context.temp_allocator))
    }
    
    return req, true
}

// Placeholder for register endpoint
handle_register_endpoint :: proc(socket: net.TCP_Socket, ssl: ^openssl.SSL, db: ^database.DB_Connection, body: string) {    
    response := "HTTP/1.1 501 Not Implemented\r\n\r\n"
    openssl.SSL_write(ssl, raw_data(response), i32(len(response)))

    openssl.SSL_shutdown(ssl)
    openssl.SSL_free(ssl)
    net.close(socket)
}

// Handle HTTP login endpoint
handle_login_endpoint :: proc(socket: net.TCP_Socket, ssl: ^openssl.SSL, db: ^database.DB_Connection, body: string) {
    login_resp := handle_login(db, body)
    
    json_body, _ := json.marshal(login_resp, {pretty = true}, context.temp_allocator)
    
    response := fmt.tprintf(
        "HTTP/1.1 200 OK\r\n" +
        "Content-Type: application/json\r\n" +
        "Content-Length: %d\r\n" +
        "Access-Control-Allow-Origin: *\r\n" +
        "\r\n" +
        "%s",
        len(json_body),
        json_body,
    )
    
    openssl.SSL_write(ssl, raw_data(response), i32(len(response)))

    openssl.SSL_shutdown(ssl)
    openssl.SSL_free(ssl)
    net.close(socket)

    // Only delete token on success (token allocated by jwt.generate_jwt, user_id allocted by handle_login)
    if login_resp.success {
        delete(login_resp.token)
        delete(login_resp.user_id)
    }
}