package openssl

foreign import libssl "system:ssl"

SSL_CTX :: struct {}
SSL :: struct {}
SSL_METHOD :: struct {}

SSL_FILETYPE_PEM :: 1
SSL_ERROR_NONE :: 0
SSL_ERROR_WANT_READ :: 2
SSL_ERROR_WANT_WRITE :: 3
SSL_ERROR_SYSCALL :: 5
SSL_ERROR_SSL :: 1

foreign libssl {
    TLS_server_method :: proc() -> ^SSL_METHOD ---
    SSL_CTX_new :: proc(method: ^SSL_METHOD) -> ^SSL_CTX ---
    SSL_CTX_use_certificate_file :: proc(ctx: ^SSL_CTX, file: cstring, type: i32) -> i32 ---
    SSL_CTX_use_PrivateKey_file :: proc(ctx: ^SSL_CTX, file: cstring, type: i32) -> i32 ---
    SSL_CTX_check_private_key :: proc(ctx: ^SSL_CTX) -> i32 ---
    SSL_CTX_free :: proc(ctx: ^SSL_CTX) ---
    
    SSL_new :: proc(ctx: ^SSL_CTX) -> ^SSL ---
    SSL_set_fd :: proc(ssl: ^SSL, fd: i32) -> i32 ---
    SSL_accept :: proc(ssl: ^SSL) -> i32 ---
    SSL_read :: proc(ssl: ^SSL, buf: rawptr, num: i32) -> i32 ---
    SSL_write :: proc(ssl: ^SSL, buf: rawptr, num: i32) -> i32 ---
    SSL_get_error :: proc(ssl: ^SSL, ret: i32) -> i32 ---
    SSL_shutdown :: proc(ssl: ^SSL) -> i32 ---
    SSL_free :: proc(ssl: ^SSL) ---
}